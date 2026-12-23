import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Polkit
import ".."
import "../services"
import "../components"

Scope {
    id: root
    readonly property bool registered: agent.isRegistered
    // The focused monitor when the request came, kept while it is open: the last panel may have been elsewhere.
    property var promptScreen: null
    // A polkit identity: Quickshell gives the account or group name (string), the full name when the account has one
    // (displayName), and isGroup.
    function identityLabel(identity) {
        if (!identity)
            return "";
        const name = identity.string;
        return identity.displayName && identity.displayName !== name ? identity.displayName + " (" + name + ")" : name;
    }
    // The identities as a plain array: Quickshell hands over a QList, which has no map or find.
    readonly property var identities: {
        const list = agent.flow?.identities;
        const result = [];
        for (let i = 0; i < (list?.length ?? 0); i++)
            result.push(list[i]);
        return result;
    }
    // /etc/pam.d/polkit-1 as the installer writes it (scripts/privileged/polkit-1.*) tries the fingerprint first
    // (desktop-fingerprint, which prints nothing) and asks for the password after it. The reader keeps waiting under the
    // password field too, so going from one to the other only changes what is drawn, and a finger works either way. A
    // password entered while it waits creates the file desktop-fingerprint looks for, which stops the reader, and goes
    // to PAM as soon as it asks. A wrong one starts the request over, reader included. Only for the account of this
    // session, whose runtime folder holds that file, and not in tablet mode, where the stack skips the reader the
    // screen covers.
    property bool enrolled: false
    // Whether the enrolled fingers were read at least once; later requests start from the last answer.
    property bool known: false
    property bool passwordChosen: false
    property bool checking: false
    // The password entered while the reader still waits.
    property string pending: ""
    readonly property string identityUser: agent.flow?.selectedIdentity && !agent.flow.selectedIdentity.isGroup ? agent.flow.selectedIdentity.string : ""
    readonly property bool ownIdentity: identityUser !== "" && identityUser === Quickshell.env("USER")
    readonly property bool fingerprint: enrolled && ownIdentity && !Tablet.active
    readonly property bool responseRequired: agent.flow?.isResponseRequired ?? false
    readonly property bool readerWaiting: agent.isActive && fingerprint && !checking && !responseRequired
    // A finger on the reader, until fprintd says whether it matches (fingerprint.py watch).
    property bool scanning: false
    function readerEvent(event) {
        if (!readerWaiting)
            return;
        liftTimer.stop();
        if (event === "touch") {
            scanning = true;
            view.rejected = false;
        } else if (event === "lift")
            liftTimer.restart();
        else if (event === "no-match") {
            scanning = false;
            view.refuseFinger();
        }
    }
    onReaderWaitingChanged: if (!readerWaiting)
        scanning = false
    // The finger can leave before the answer, or too early for one.
    Timer {
        id: liftTimer
        interval: 700
        onTriggered: root.scanning = false
    }
    Process {
        running: agent.isActive && root.fingerprint
        command: ["python3", Quickshell.env("HOME") + "/.local/libexec/desktop/fingerprint.py", "watch"]
        stdout: SplitParser {
            onRead: line => {
                try {
                    root.readerEvent(JSON.parse(line).event);
                } catch (e) {}
            }
        }
    }
    // Accepted: the request is over and its app goes on, but the prompt stays a moment to say so.
    property bool granted: false
    property var request: null
    // What the prompt shows, kept from the last request while it says it was accepted.
    readonly property var live: ({
            message: agent.flow?.message ?? "",
            ready: known || responseRequired || identityUser !== "" && !ownIdentity,
            askPassword: passwordChosen || !fingerprint
        })
    property var shown: live
    onLiveChanged: if (agent.flow)
        shown = live
    function close() {
        granted = false;
        startOver();
        view.reset();
    }
    Timer {
        id: grantedTimer
        interval: 500
        onTriggered: root.close()
    }
    readonly property string skipFile: Quickshell.env("XDG_RUNTIME_DIR") + "/desktop-shell/polkit-password"
    // The command is set here, not bound: a binding on identityUser may not have caught up yet when this handler runs,
    // and the check then asked fprintd-list about an empty name.
    onIdentityUserChanged: {
        if (identityUser === "" || identityUser !== Quickshell.env("USER"))
            return;
        prints.command = ["sh", "-c", "grep -Eqs 'desktop-fingerprint($|[[:space:]])' /etc/pam.d/polkit-1 && fprintd-list \"$1\" 2>/dev/null", "sh", identityUser];
        prints.running = true;
    }
    function submit(text) {
        if (checking || !agent.flow || text === "" && !responseRequired)
            return;
        checking = true;
        if (responseRequired) {
            agent.flow.submit(text);
            return;
        }
        pending = text;
        if (fingerprint)
            Quickshell.execDetached(["sh", "-c", "mkdir -p \"${1%/*}\" && : > \"$1\"", "sh", skipFile]);
    }
    function forgetSkip() {
        Quickshell.execDetached(["rm", "-f", "--", skipFile]);
    }
    // PAM asks: for the password entered already, or because the reader gave up.
    onResponseRequiredChanged: {
        if (!responseRequired)
            return;
        if (fingerprint)
            forgetSkip();
        const entered = pending;
        pending = "";
        if (entered !== "" && !agent.flow.responseVisible) {
            // Not from here: submitting changes responseRequired, whose change this is.
            const flow = agent.flow;
            Qt.callLater(() => {
                if (agent.flow === flow && flow.isResponseRequired)
                    flow.submit(entered);
            });
            return;
        }
        // Another question after an answer; what is being typed when the reader gives up stays.
        if (checking)
            view.clear();
        checking = false;
        passwordChosen = true;
    }
    function startOver() {
        pending = "";
        checking = false;
        passwordChosen = false;
    }
    Process {
        id: prints
        stdout: StdioCollector {
            onStreamFinished: {
                root.enrolled = /^ - #[0-9]+:/m.test(text);
                root.known = true;
            }
        }
    }
    PolkitAgent {
        id: agent
        onAuthenticationRequestStarted: {
            grantedTimer.stop();
            root.granted = false;
            root.request = agent.flow;
            root.startOver();
            root.forgetSkip();
            view.reset();
            root.promptScreen = ShellState.screenNamed(Hyprland.focusedMonitor?.name);
            ShellState.close();
        }
        onIsActiveChanged: if (!isActive) {
            root.forgetSkip();
            root.granted = root.request?.isSuccessful ?? false;
            root.request = null;
            if (root.granted)
                grantedTimer.restart();
            else
                root.close();
        }
    }
    Connections {
        target: agent.flow
        // pam_unix says nothing about a wrong password: polkit only starts the prompt again.
        function onAuthenticationFailed() {
            root.checking = false;
            root.pending = "";
            view.reject();
        }
    }
    PanelWindow {
        id: prompt
        // Showing the window creates it, and Quickshell announces its screen again while visible is being set:
        // read directly, that re-entered the visible binding (a binding loop). A string notifies only on a change.
        readonly property string screenName: screen?.name ?? ""
        visible: (agent.isActive || root.granted) && !Tablet.remaps(screenName)
        screen: root.promptScreen || Quickshell.screens[0]
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        exclusionMode: ExclusionMode.Ignore
        color: Theme.scrimStrong
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "desktop-authentication"
        // On demand in tablet mode, so touches reach the on-screen keyboard (see Overlay.qml).
        WlrLayershell.keyboardFocus: root.granted ? WlrKeyboardFocus.None : Tablet.active ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
        // Over a keyboard that is already shown, the keyboard comes back on top and keeps its touches.
        mask: Keyboard.areaVisible && Keyboard.screenName === screen?.name ? aroundKeyboard : null
        KeyboardHole {
            id: aroundKeyboard
            content: prompt.contentItem
        }
        onVisibleChanged: if (visible) {
            view.reset();
            Keyboard.raise();
        }
        contentItem.Keys.onEscapePressed: agent.flow?.cancelAuthenticationRequest()
        AuthenticationView {
            id: view
            anchors.fill: parent
            ready: root.shown.ready
            askPassword: root.shown.askPassword
            granted: root.granted
            readerWaiting: root.readerWaiting
            checking: root.checking && !root.granted
            scanning: root.scanning
            responseVisible: agent.flow?.responseVisible ?? false
            message: root.shown.message
            // PAM's question when it is not about the password, and whose password when it is not this account's.
            placeholder: {
                const asked = (agent.flow?.inputPrompt ?? "").trim().replace(/:$/, "");
                if (asked !== "" && !/^password$/i.test(asked))
                    return asked;
                const identity = agent.flow?.selectedIdentity;
                return identity && !root.ownIdentity ? I18n.tr("authentication.passwordOf", [root.identityLabel(identity)]) : I18n.tr("authentication.password");
            }
            note: agent.flow?.supplementaryMessage ?? ""
            noteIsError: agent.flow?.supplementaryIsError ?? false
            // With several administrators, whose password (polkit offers the first).
            identities: root.identities.map(identity => ({
                        name: identity.string,
                        label: root.identityLabel(identity)
                    }))
            identity: agent.flow?.selectedIdentity?.string ?? ""
            bottomInset: Keyboard.areaVisible && Keyboard.screenName === prompt.screenName ? Math.max(0, height - Keyboard.area.y) : 0
            onSubmitted: text => root.submit(text)
            onPasswordAsked: root.passwordChosen = true
            onFingerprintAsked: root.passwordChosen = false
            onCancelled: agent.flow?.cancelAuthenticationRequest()
            onIdentityChosen: name => {
                const identity = root.identities.find(candidate => candidate.string === name);
                if (!identity || identity === agent.flow.selectedIdentity)
                    return;
                root.startOver();
                view.clear();
                agent.flow.selectedIdentity = identity;
            }
        }
    }
}

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import ".."

// The overview (overview/OverviewWindow.qml): the desktops along the top and the windows of the current one side by
// side, on every monitor. What it draws follows `progress` alone, from the desktop as it is (0) to the overview (1),
// so it can be animated, or held by a gesture that follows the fingers:
//   open, close, toggle       animated
//   track VALUE               held at VALUE (0 to 1) by the fingers
//   commit, cancel            released: on to the overview, or back
// They come from desktop-shell overview, and without a process in between from the custom events of Hyprland
// ("desktop-overview ACTION [VALUE]"), as fast as a gesture needs.
Singleton {
    id: root
    // From the request to the end of the way back: the windows are on screen, and take the input.
    property bool shown: false
    // Where it is going, or was let go.
    property bool open: false
    property bool tracking: false
    property real progress: 0
    // The monitor whose window has the keyboard.
    property string screenName: ""
    // The window focused once the overview is gone.
    property string focusAddress: ""
    // The windows of the monitors still waiting for their first pictures: nothing moves until they have them, or
    // the time is up.
    property var waiting: ({})
    property bool ready: false
    property real tracked: 0
    // Closed from the corner, where the pointer still is: the corner of the bar under it waits until it has left.
    property bool cornerHeld: false

    function request(action, value) {
        if (action === "toggle")
            action = open ? "close" : "open";
        if (action === "open" || action === "commit") {
            tracking = false;
            begin();
            open = true;
            settle();
        } else if (action === "close" || action === "cancel") {
            tracking = false;
            open = false;
            if (shown)
                settle();
        } else if (action === "track") {
            const wanted = Number(value);
            if (value === "" || !isFinite(wanted))
                return false;
            begin();
            motion.stop();
            tracking = true;
            tracked = Math.max(0, Math.min(1, wanted));
            if (ready)
                progress = tracked;
        } else
            return false;
        return true;
    }
    function begin() {
        if (shown)
            return;
        ShellState.close();
        focusAddress = "";
        screenName = Hyprland.focusedMonitor?.name ?? "";
        // Where the windows are now: Quickshell reads it again only when asked.
        Hyprland.refreshMonitors();
        Hyprland.refreshWorkspaces();
        Hyprland.refreshToplevels();
        progress = 0;
        ready = false;
        waiting = {};
        limit.restart();
        shown = true;
    }
    // A window of the overview tells whether it has its pictures.
    function setWaiting(name, value) {
        const next = Object.assign({}, waiting);
        next[name] = value;
        waiting = next;
        if (shown && !ready && Quickshell.screens.every(screen => waiting[screen.name] === false))
            start();
    }
    function start() {
        limit.stop();
        ready = true;
        if (tracking)
            progress = tracked;
        else
            settle();
    }
    function settle() {
        if (!ready)
            return;
        motion.stop();
        const target = open ? 1 : 0;
        // Let go halfway, half the time.
        motion.duration = Theme.motionSlow * Math.max(0.35, Math.abs(target - progress));
        motion.to = target;
        if (progress === target || motion.duration === 0) {
            progress = target;
            finished();
        } else
            motion.start();
    }
    function finished() {
        if (open || tracking || !shown)
            return;
        shown = false;
        ready = false;
        if (focusAddress !== "")
            focusLater.restart();
    }
    // Leaves on a window: raised at once, under the overview, and focused after it is gone, since the compositor
    // focuses what is under the pointer when a surface goes away.
    function pick(address) {
        focusAddress = address;
        Hyprland.dispatch("hl.dsp.window.alter_zorder({ window = \"address:0x" + address.replace(/^0x/, "") + "\", mode = \"top\" })");
        request("close");
    }
    // Leaves on a desktop.
    function visit(name, id) {
        focusAddress = "";
        Hyprland.dispatch("hl.dsp.focus({ monitor = " + JSON.stringify(name) + " })");
        Hyprland.dispatch("hl.dsp.focus({ workspace = " + id + " })");
        request("close");
    }
    function moveWindow(address, id) {
        Hyprland.dispatch("hl.dsp.window.move({ workspace = " + id + ", follow = false, window = \"address:0x" + address.replace(/^0x/, "") + "\" })");
    }
    // Typing searches: the launcher opens with what was typed, and takes the rest.
    function type(text) {
        if (ShellState.panel !== "launcher") {
            const screen = ShellState.screenNamed(screenName);
            request("close");
            ShellState.remember("launcher/commands", "");
            ShellState.remember("launcher/text", text);
            ShellState.open("launcher", screen);
        } else
            ShellState.launcherTyped(text);
    }
    NumberAnimation {
        id: motion
        target: root
        property: "progress"
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Theme.easeOut
        onFinished: root.finished()
    }
    Timer {
        id: limit
        interval: 180
        onTriggered: root.start()
    }
    Timer {
        id: focusLater
        interval: 60
        onTriggered: Hyprland.dispatch("hl.dsp.focus({ window = \"address:0x" + root.focusAddress.replace(/^0x/, "") + "\" })")
    }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "custom" && event.data.startsWith("desktop-overview ")) {
                const words = event.data.split(" ");
                root.request(words[1], words[2] ?? "");
            } else if (root.shown && /^(openwindow|closewindow|movewindowv2|changefloatingmode|fullscreen)$/.test(event.name))
                Hyprland.refreshToplevels();
        }
    }
    // A panel opened over it (a shortcut) takes its place.
    Connections {
        target: ShellState
        function onPanelChanged() {
            if (ShellState.panel !== "" && root.open)
                root.request("close");
        }
    }
}

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import ".."
import "../components"
import "../services"

// Alt + Tab: the windows from the most recently used, as thumbnails on the focused monitor. Hyprland drives it
// (binds.lua: a submap holds Tab, Shift + Tab, Escape and the Alt release while it is open), so the app keeps
// the keyboard and the shell only draws; a click on a thumbnail picks it.
// The same window shows App Exposé (app: three fingers down, Super + Shift + F11): the windows of the active app, larger, until one
// is picked with a click or with the arrows and Enter. It has no key to release, so there it takes the keyboard.
PanelWindow {
    id: root
    property bool open: false
    property bool ofApp: false
    property int selected: 0
    property var windows: []
    // Window addresses, the focused one first: Hyprland reports no focus order to Quickshell.
    property var recent: []
    // Each bind runs its own desktop-shell process, so a quick Alt + Tab can deliver the Alt release before
    // the Tab that opens the switcher: an end that comes first is kept for a moment and applied on opening.
    property string early: ""
    property real earlyAt: 0
    // Showing the window creates it, and Quickshell announces its screen again while visible is being set:
    // read directly, that re-entered the visible binding (a binding loop). A string notifies only on a change.
    readonly property string screenName: screen?.name ?? ""

    function candidates() {
        // Minimized windows take part, as on other desktops: choosing one restores it.
        const all = Hyprland.toplevels.values.filter(t => !(t.workspace?.name ?? "").startsWith("special:") || Dock.isMinimized(t));
        const rank = t => {
            const index = recent.indexOf(t.address);
            return index === -1 ? recent.length : index;
        };
        return all.slice().sort((a, b) => rank(a) - rank(b));
    }
    function appKey(toplevel) {
        const appId = Dock.appIdOf(toplevel);
        return DesktopEntries.heuristicLookup(appId)?.id ?? appId;
    }
    function toggleApp() {
        if (open) {
            close();
            return true;
        }
        const all = candidates();
        const active = all.find(t => t.address === Hyprland.activeToplevel?.address) ?? all[0];
        if (!active)
            return false;
        const key = appKey(active);
        windows = [active].concat(all.filter(t => t !== active && appKey(t) === key));
        selected = 0;
        ofApp = true;
        screen = ShellState.screenNamed(Hyprland.focusedMonitor?.name);
        open = true;
        return true;
    }
    function request(action) {
        // Three fingers down: out of the overview (it hides the bars), else the windows of the app.
        if (action === "app") {
            if (BarVisibility.hiddenMonitors.length > 0) {
                Quickshell.execDetached(["hyprctl", "eval", "if hl.plugin.overview then hl.plugin.overview.close() end"]);
                return true;
            }
            return toggleApp();
        }
        if (ofApp && open)
            close();
        if (action === "next" || action === "previous") {
            if (!open) {
                if (Date.now() - earlyAt >= 1000)
                    early = "";
                windows = candidates();
                if (windows.length === 0) {
                    // Nothing to switch to: leave the submap rather than wait for the Alt release.
                    Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.submap(\"reset\")"]);
                    return false;
                }
                // The first press already moves off the focused window, as everywhere else.
                selected = windows.length === 1 ? 0 : action === "next" ? 1 : windows.length - 1;
                if (early !== "" && Date.now() - earlyAt < 1000) {
                    const end = early;
                    early = "";
                    return end === "commit" ? commit(selected) : true;
                }
                screen = ShellState.screenNamed(Hyprland.focusedMonitor?.name);
                open = true;
            } else if (windows.length > 0) {
                selected = (selected + (action === "next" ? 1 : -1) + windows.length) % windows.length;
            }
            idle.restart();
            return true;
        }
        if ((action === "commit" || action === "cancel") && !open) {
            early = action;
            earlyAt = Date.now();
            return true;
        }
        if (action === "commit")
            return commit(selected);
        if (action === "cancel") {
            close();
            return true;
        }
        return false;
    }
    // Focused through Hyprland once the switcher surface is gone: unmapping it makes Hyprland refocus the
    // window under the pointer (follow_mouse), which took the keyboard back from a window activated before.
    // The dispatcher also moves the pointer onto the window, so that refocus agrees with it.
    function commit(index) {
        const target = windows[index];
        close();
        if (!target?.address)
            return false;
        focusLater.address = target.address.startsWith("0x") ? target.address : "0x" + target.address;
        focusLater.minimized = Dock.isMinimized(target);
        focusLater.restart();
        return true;
    }
    function close() {
        open = false;
        ofApp = false;
        idle.stop();
        windows = [];
    }

    visible: open && !Tablet.remaps(screenName)
    screen: Quickshell.screens[0]
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "desktop-overlay"
    WlrLayershell.keyboardFocus: open && ofApp ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Connections {
        target: Hyprland
        function onActiveToplevelChanged() {
            const address = Hyprland.activeToplevel?.address;
            if (address)
                root.recent = [address].concat(root.recent.filter(a => a !== address)).slice(0, 64);
        }
    }
    Timer {
        id: focusLater
        property string address: ""
        property bool minimized: false
        interval: 60
        onTriggered: {
            if (minimized)
                Quickshell.execDetached(["hyprctl", "eval", "if desktop_window_restore then desktop_window_restore(" + JSON.stringify(address) + ") end"]);
            else
                Hyprland.dispatch("hl.dsp.focus({ window = \"address:" + address + "\" })");
        }
    }
    // A switcher left open (the Alt release lost to a lock screen, say) commits by itself instead of staying up.
    Timer {
        id: idle
        interval: 10000
        onTriggered: {
            Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.submap(\"reset\")"]);
            root.request("commit");
        }
    }
    MouseArea {
        anchors.fill: parent
        onPressed: {
            Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.submap(\"reset\")"]);
            root.close();
        }
    }
    Card {
        id: card
        anchors.centerIn: parent
        focus: true
        Keys.onPressed: event => {
            const step = ({
                    [Qt.Key_Left]: -1,
                    [Qt.Key_Backtab]: -1,
                    [Qt.Key_Right]: 1,
                    [Qt.Key_Tab]: 1,
                    [Qt.Key_Up]: -columns,
                    [Qt.Key_Down]: columns
                })[event.key];
            if (step !== undefined) {
                const next = root.selected + step;
                if (Math.abs(step) === 1)
                    root.selected = (next + root.windows.length) % root.windows.length;
                else if (next >= 0 && next < root.windows.length)
                    root.selected = next;
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                root.commit(root.selected);
            else if (event.key === Qt.Key_Escape)
                root.close();
            event.accepted = true;
        }
        readonly property int cellWidth: root.ofApp ? 440 : 224
        readonly property int cellHeight: root.ofApp ? 320 : 176
        // Thumbnails are 224×176 (440×320 for one app) with 12 between them; with more windows than fit on screen they shrink (down to a
        // third) instead of the grid growing past it, where Tab would select a window nobody can see.
        readonly property real cellScale: {
            const count = Math.max(1, root.windows.length);
            for (let scale = 1; scale > 0.34; scale -= 0.05) {
                const columns = Math.max(1, Math.min(count, Math.floor((root.width - 96) / (cellWidth * scale + 12))));
                if (Math.ceil(count / columns) * (cellHeight * scale + 12) - 12 <= root.height - 96)
                    return scale;
            }
            return 1 / 3;
        }
        readonly property int columns: Math.max(1, Math.min(root.windows.length, Math.floor((root.width - 96) / (cellWidth * cellScale + 12))))
        width: grid.implicitWidth + 2 * Theme.dialogPadding
        height: grid.implicitHeight + 2 * Theme.dialogPadding
        opacity: root.open ? 1 : 0
        Behavior on opacity {
            NumberAnimation {
                duration: Theme.motionFast
            }
        }
        GridLayout {
            id: grid
            anchors.centerIn: parent
            columns: card.columns
            rowSpacing: 12
            columnSpacing: 12
            Repeater {
                model: root.windows
                Rectangle {
                    id: item
                    required property var modelData
                    required property int index
                    readonly property bool current: index === root.selected
                    readonly property string appId: Dock.appIdOf(modelData)
                    implicitWidth: Math.round(card.cellWidth * card.cellScale)
                    implicitHeight: Math.round(card.cellHeight * card.cellScale)
                    radius: Theme.corner(12)
                    color: current ? Theme.raised : "transparent"
                    border.color: current ? Theme.accent : "transparent"
                    border.width: 2
                    Accessible.role: Accessible.Button
                    Accessible.name: modelData.title || appId
                    ColumnLayout {
                        anchors {
                            fill: parent
                            margins: 8
                        }
                        spacing: 6
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            ScreencopyView {
                                anchors.centerIn: parent
                                width: Math.min(parent.width, implicitWidth)
                                height: Math.min(parent.height, implicitHeight)
                                captureSource: root.open ? item.modelData.wayland : null
                                live: false
                                constraintSize: Qt.size(parent.width, parent.height)
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Image {
                                Layout.preferredWidth: 18
                                Layout.preferredHeight: 18
                                sourceSize: Qt.size(36, 36)
                                source: Quickshell.iconPath(DesktopEntries.heuristicLookup(item.appId)?.icon || item.appId, "application-x-executable")
                            }
                            Text {
                                Layout.fillWidth: true
                                text: item.modelData.title || item.appId
                                textFormat: Text.PlainText
                                color: Theme.text
                                font.pixelSize: Theme.textSize(12)
                                elide: Text.ElideRight
                            }
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.submap(\"reset\")"]);
                            root.commit(item.index);
                        }
                    }
                }
            }
        }
    }
}

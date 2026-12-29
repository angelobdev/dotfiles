pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import ".."
import "../overview/OverviewModel.js" as OverviewModel

// The overview (overview/OverviewWindow.qml): the desktops along the top and the windows of the current one side by
// side, on every monitor. What it draws follows `progress` alone, from the desktop as it is (0) to the overview (1),
// so it can be animated, or held by a gesture that follows the fingers:
//   open, close, toggle       animated
//   follow DELTA              held by the fingers, this far (1 is all the way) from where it was when they came
//   release SPEED             let go, this fast (all the way in a second is 1): on to the overview, or back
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
    // Where the fingers have it, from where they found it; and what is left to catch up with them, when they moved on
    // while the pictures were not ready.
    property real origin: 0
    property real tracked: 0
    property real behind: 0
    onBehindChanged: hold()
    // How it was let go: the way to the end, or null when it was not by the fingers.
    property var thrown: null
    // Closed from the corner, where the pointer still is: the corner of the bar under it waits until it has left.
    property bool cornerHeld: false

    function request(action, value) {
        if (action === "toggle")
            action = open ? "close" : "open";
        if (action === "open") {
            letGo(null);
            begin();
            open = true;
            settle();
        } else if (action === "close") {
            letGo(null);
            open = false;
            if (shown)
                settle();
        } else if (action === "follow" || action === "release") {
            const number = Number(value);
            if (value === "" || !isFinite(number))
                return false;
            if (action === "follow")
                follow(number);
            else if (tracking) {
                letGo(OverviewModel.letGo(tracked, number, Theme.motionSlow));
                open = thrown.open;
                settle();
            }
        } else
            return false;
        return true;
    }
    function follow(delta) {
        if (!tracking) {
            begin();
            motion.stop();
            letGo(null);
            origin = progress;
            tracking = true;
        }
        tracked = Math.max(0, Math.min(1, origin + delta));
        hold();
    }
    function hold() {
        if (tracking && ready)
            progress = Math.max(0, Math.min(1, tracked - behind));
    }
    function letGo(way) {
        catchUp.stop();
        tracking = false;
        behind = 0;
        thrown = way;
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
        if (tracking) {
            behind = tracked;
            catchUp.restart();
        } else
            settle();
    }
    function settle() {
        if (!ready)
            return;
        motion.stop();
        const target = open ? 1 : 0;
        // Let go halfway, half the time.
        motion.duration = thrown?.duration ?? Theme.motionSlow * Math.max(0.35, Math.abs(target - progress));
        motion.easing.bezierCurve = thrown?.curve.length ? thrown.curve : Theme.easeOut;
        thrown = null;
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
        onFinished: root.finished()
    }
    NumberAnimation {
        id: catchUp
        target: root
        property: "behind"
        to: 0
        duration: Theme.motionFast
        easing.type: Easing.OutCubic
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

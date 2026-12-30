pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import ".."
import "../overview/OverviewModel.js" as OverviewModel

// What one finger brings in from the edges of the touchscreen: the dock from the bottom, and further up the overview
// (services/Overview.qml, by its own events); from the top the notifications, or the Control Center at the right end.
// desktop-hypr (native/desktop-hypr/gestures.cpp) recognises the finger and tells where it is, with custom events of
// Hyprland, "desktop-edge WHAT MONITOR ACTION [PIXELS]":
//   start, follow PIXELS      this far from its edge
//   release PIXELS            let go, this fast inwards (pixels a second)
//   leave                     the overview takes over from the dock
//   announce                  (WHAT is top or bottom) over a fullscreen window: the next swipe there counts
Singleton {
    id: root
    // The panel the finger holds, until it is where it was going: components/Overlay.qml draws it by `progress`.
    property string panel: ""
    property real travel: 0
    // Where the lower end of the panel is when it is open: Overlay says it.
    property real distance: 0
    readonly property real progress: Math.max(0, Math.min(1, travel / Math.max(1, distance)))
    property bool open: false
    // The monitor whose dock the finger holds, how far up, and whether it still does.
    property string dockScreen: ""
    property real dockTravel: 0
    property bool dockHeld: false
    // The edge a swipe over a fullscreen window was announced at.
    property string announced: ""
    property string announcedScreen: ""

    function request(what, screenName, action, value) {
        const pixels = Number(value);
        if (action === "announce") {
            announced = what;
            announcedScreen = screenName;
            announcement.restart();
            return;
        }
        if (!isFinite(pixels))
            return;
        if (action === "start")
            announced = "";
        if (what === "dock")
            dock(screenName, action, pixels);
        else if (action === "start")
            hold(what, screenName, pixels);
        else if (panel === what && action === "follow")
            follow(pixels);
        else if (panel === what && action === "release")
            release(pixels);
    }
    function dock(screenName, action, pixels) {
        if (action === "start") {
            // A dock already up stays so, and one under a panel stays there.
            if (Dock.shown[screenName] || ShellState.panel !== "")
                return;
            dockHeld = true;
            dockTravel = pixels;
            dockScreen = screenName;
        } else if (dockHeld && dockScreen === screenName) {
            if (action === "follow") {
                dockTravel = pixels;
                return;
            }
            // First, so that it moves from where it is.
            dockHeld = false;
            if (action === "release" && (Math.abs(pixels) > 300 ? pixels > 0 : dockTravel > 50))
                Dock.raise(screenName);
            dockScreen = "";
        }
    }
    function hold(name, screenName, pixels) {
        if (ShellState.panel === name)
            return;
        settle.stop();
        travel = pixels;
        distance = 500;
        panel = name;
        ShellState.open(name, ShellState.screenNamed(screenName));
    }
    // An open panel, taken by a finger beside it.
    function take(name) {
        if (panel !== "" || ShellState.panel !== name)
            return false;
        settle.stop();
        travel = distance;
        panel = name;
        return true;
    }
    function follow(pixels) {
        if (!settle.running)
            travel = pixels;
    }
    function release(speed) {
        if (settle.running)
            return;
        const way = OverviewModel.letGo(progress, speed / Math.max(1, distance), Theme.motionSlow);
        open = way.open;
        settle.to = open ? distance : 0;
        settle.duration = way.duration;
        if (way.curve.length)
            settle.easing.bezierCurve = way.curve;
        if (way.duration > 0)
            settle.start();
        else
            settled();
    }
    function settled() {
        // Closed before it is let go, so that it does not fade out from its place.
        if (!open && ShellState.panel === panel)
            ShellState.close();
        panel = "";
    }
    NumberAnimation {
        id: settle
        target: root
        property: "travel"
        easing.type: Easing.BezierSpline
        onFinished: root.settled()
    }
    Timer {
        id: announcement
        interval: 3000
        onTriggered: root.announced = ""
    }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "custom" && event.data.startsWith("desktop-edge ")) {
                const words = event.data.split(" ");
                root.request(words[1], words[2] ?? "", words[3] ?? "", words[4] ?? "0");
            }
        }
    }
    // Another panel, or Esc, while the finger still has this one.
    Connections {
        target: ShellState
        function onPanelChanged() {
            if (root.panel !== "" && ShellState.panel !== root.panel) {
                settle.stop();
                root.panel = "";
            }
        }
    }
}

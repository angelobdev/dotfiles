pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import ".."

// Screenshots (capture/CaptureWindow.qml): the screen is frozen, then an area, a window or a monitor is chosen and
// drawn on. Enter or Ctrl + C saves it in Pictures/Screenshots and copies it (capture.py). Asked for as region, window
// or screen by desktop-shell capture, or by the custom events of Hyprland ("desktop-capture MODE").
Singleton {
    id: root
    readonly property var modes: ["region", "window", "screen"]
    property bool shown: false
    // Every monitor has its picture: until then nothing is drawn and no input is taken, so an open menu is still there.
    property bool ready: false
    property string mode: "region"
    // The monitor asked from, whose window has the keyboard; and the one with a selection, "" before there is one.
    property string screenName: ""
    property string owner: ""
    // Kept from one screenshot to the next.
    property string tool: "select"
    property string color: "#ff3b30"
    property int size: 1
    readonly property var colors: ["#ff3b30", "#ff9500", "#ffcc00", "#34c759", "#0a84ff", "#ffffff", "#000000"]
    readonly property var colorNames: ["capture.colors.red", "capture.colors.orange", "capture.colors.yellow", "capture.colors.green", "capture.colors.blue", "capture.colors.white", "capture.colors.black"]
    property var waiting: ({})
    readonly property string folder: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/desktop-capture"
    function request(action) {
        if (action === "cancel") {
            close();
            return true;
        }
        if (!modes.includes(action))
            return false;
        if (shown) {
            // The same key again leaves, unless something is being drawn.
            if (owner === "")
                close();
            return true;
        }
        Overview.request("close", "");
        mode = action;
        tool = "select";
        owner = "";
        screenName = Hyprland.focusedMonitor?.name ?? "";
        Hyprland.refreshToplevels();
        waiting = {};
        ready = false;
        limit.restart();
        shown = true;
        return true;
    }
    // Asked from the launcher or the assist menu, which leaves the screen first.
    function later(action) {
        menuGone.action = action;
        menuGone.restart();
    }
    Timer {
        id: menuGone
        property string action: ""
        interval: 250
        onTriggered: root.request(action)
    }
    function close() {
        shown = false;
        ready = false;
        owner = "";
        limit.stop();
    }
    function setWaiting(name, value) {
        waiting = Object.assign({}, waiting, {
            [name]: value
        });
        if (shown && !ready && Quickshell.screens.every(screen => waiting[screen.name] === false))
            start();
    }
    function start() {
        limit.stop();
        ready = shown;
    }
    // A picture (an ItemGrabResult), its size in pixels, and what to do with it: save, or text, qr, ask (desktop-area).
    function finish(picture, size, action) {
        close();
        pending.picture = picture;
        pending.size = size;
        pending.action = action;
        pending.restart();
    }
    // Once the windows are gone: writing a large PNG takes a moment.
    Timer {
        id: pending
        property var picture: null
        property string size: ""
        property string action: ""
        interval: 40
        onTriggered: {
            const path = root.folder + "/" + Date.now() + ".png";
            const saved = picture.saveToFile(path);
            picture = null;
            const helper = Quickshell.env("HOME") + "/.local/libexec/desktop/capture.py";
            Quickshell.execDetached(["python3", helper].concat(saved ? [action, path, size] : ["failed"]));
        }
    }
    Timer {
        id: limit
        interval: 400
        onTriggered: root.start()
    }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "custom" && event.data.startsWith("desktop-capture "))
                root.request(event.data.split(" ")[1]);
        }
    }
    Component.onCompleted: Quickshell.execDetached(["mkdir", "-p", "-m", "700", folder])
}

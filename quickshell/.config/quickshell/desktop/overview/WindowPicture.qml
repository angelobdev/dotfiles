import QtQuick
import Quickshell
import Quickshell.Wayland
import ".."
import "../services"

// The picture of a window, or its icon until there is one. Hyprland ends the recording of a window that changes size
// (one moved to another workspace resizes the others), and Quickshell does not always say so: without a picture it is
// asked for again.
Rectangle {
    id: root
    required property var toplevel
    property bool live: false
    readonly property alias painted: view.hasContent
    readonly property string appId: Dock.appIdOf(toplevel)
    property bool paused: false
    function again() {
        paused = true;
        paused = false;
    }
    color: painted || !Overview.ready ? "transparent" : Theme.panelBody
    // A still one is taken again once the window has drawn itself at its new size.
    onWidthChanged: if (!live && painted)
        settled.restart()
    onHeightChanged: if (!live && painted)
        settled.restart()
    Image {
        anchors.centerIn: parent
        visible: !root.painted && Overview.ready
        width: Math.min(64, parent.height / 2)
        height: width
        sourceSize: Qt.size(128, 128)
        source: visible ? Quickshell.iconPath(DesktopEntries.heuristicLookup(root.appId)?.icon || root.appId, "application-x-executable") : ""
    }
    ScreencopyView {
        id: view
        anchors.fill: parent
        captureSource: Overview.shown && !root.paused ? root.toplevel.wayland : null
        live: root.live
    }
    Timer {
        interval: 120
        repeat: true
        running: Overview.ready && !view.hasContent
        onTriggered: root.again()
    }
    Timer {
        id: settled
        interval: 300
        onTriggered: root.again()
    }
}

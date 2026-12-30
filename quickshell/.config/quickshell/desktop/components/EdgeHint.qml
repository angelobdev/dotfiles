import QtQuick
import Quickshell
import Quickshell.Wayland
import ".."
import "../services"

// The handle at the edge a finger came in from over a fullscreen window: a second swipe there counts
// (services/EdgeSwipes.qml).
PanelWindow {
    id: root
    readonly property bool top: EdgeSwipes.announced === "top"
    screen: ShellState.screenNamed(EdgeSwipes.announcedScreen)
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    anchors {
        top: root.top
        bottom: !root.top
    }
    implicitWidth: 160
    implicitHeight: 24
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "desktop-edge-hint"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {}
    // Both colours, as what is under it can be anything.
    Rectangle {
        anchors.centerIn: parent
        width: 128
        height: 8
        radius: 4
        color: "#ffffff"
        border.width: 1
        border.color: "#80000000"
    }
}

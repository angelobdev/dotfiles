import QtQuick
import QtQuick.Window
import ".."

// The lit edge of a surface of liquid glass and the shadow around it; it fills the surface and takes its corners. Other
// themes draw a border instead (Theme.liquid).
ShaderEffect {
    id: root
    // The radius of the surface it is on.
    property real corner: parent?.radius ?? 0
    property real margin: 34
    visible: Theme.liquid
    property real shadow: Theme.light ? 0.18 : 0.3
    readonly property real dpr: Screen.devicePixelRatio
    readonly property real bevel: Theme.light ? 0.75 : 0.42
    readonly property real hairline: Theme.light ? 0.4 : 0.16
    readonly property size extent: Qt.size(width, height)
    anchors {
        fill: parent
        margins: -margin
    }
    fragmentShader: "../assets/shaders/edge.frag.qsb"
}

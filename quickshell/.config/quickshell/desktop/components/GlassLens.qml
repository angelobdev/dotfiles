import QtQuick
import QtQuick.Window
import ".."
import "GlassLook.js" as GlassLook

// A piece of frosted glass over other items of the same window, which desktop-hypr cannot see: it only bends what is behind
// the whole surface. Other themes, and Reduce effects, draw a plain control instead (Theme.lens).
Item {
    id: root
    // The items under the glass, as a texture, and where this piece is over them.
    required property ShaderEffectSource under
    property point origin: Qt.point(x, y)
    property real corner: Theme.curve(height / 2)
    property real density: 0.5
    readonly property var look: GlassLook.look(Theme.light, density)
    property real blur: look.blur
    property real shadow: Theme.light ? 0.18 : 0.3
    Loader {
        anchors.fill: parent
        active: Theme.lens
        sourceComponent: ShaderEffect {
            readonly property var source: root.under
            readonly property size extent: Qt.size(width, height)
            readonly property point origin: root.origin
            readonly property size backdrop: Qt.size(root.under.sourceRect.width, root.under.sourceRect.height)
            readonly property real dpr: Screen.devicePixelRatio
            readonly property real corner: root.corner
            readonly property real blurRadius: root.blur
            readonly property real refraction: 0.8
            readonly property real rim: 40
            readonly property real clarity: 0.75
            readonly property real chroma: 0.3
            readonly property real glow: Theme.light ? 0.9 : 0.45
            readonly property real brightness: root.look.brightness
            readonly property real dim: root.look.adaptive_dim
            readonly property real boost: root.look.adaptive_boost
            readonly property real saturation: root.look.saturation
            readonly property color tint: Qt.alpha(Theme.glassColor, root.look.tint)
            fragmentShader: "../assets/shaders/lens.frag.qsb"
        }
    }
    GlassEdge {
        visible: Theme.lens
        corner: root.corner
        shadow: root.shadow
    }
    Rectangle {
        anchors.fill: parent
        visible: !Theme.lens
        radius: root.corner
        color: Theme.panelControl
        border.width: 1
        border.color: Theme.panelLine
    }
}

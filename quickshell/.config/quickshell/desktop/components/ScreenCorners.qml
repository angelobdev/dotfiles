import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import ".."
import "../services"

// Black corners over one screen, as if its panel were rounded (Config.screenCorners, the radius; 0 makes none).
// Four small layers above the bar, the windows and the lock screen (rules.lua) that take no input and reserve no
// room. A fullscreen window (a video, a game) keeps the whole screen; a maximized one does not.
Variants {
    id: root
    required property var screen
    readonly property int radius: Math.max(0, Config.screenCorners)
    readonly property bool covered: Hyprland.monitorFor(screen)?.activeWorkspace?.toplevels.values.some(window => window.wayland?.fullscreen ?? false) ?? false
    model: radius > 0 ? ["topLeft", "topRight", "bottomRight", "bottomLeft"] : []
    delegate: PanelWindow {
        id: corner
        required property string modelData
        readonly property bool atTop: modelData.startsWith("top")
        readonly property bool atLeft: modelData.endsWith("Left")
        // A string notifies only on a change (see DockWindow.qml).
        readonly property string screenName: root.screen?.name ?? ""
        screen: root.screen
        visible: !root.covered && !Tablet.remaps(screenName)
        anchors {
            top: atTop
            bottom: !atTop
            left: atLeft
            right: !atLeft
        }
        implicitWidth: root.radius
        implicitHeight: root.radius
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        mask: Region {}
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "desktop-screen-corner"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            // Drawn for the top left, mirrored for the others.
            transform: Scale {
                origin.x: corner.width / 2
                origin.y: corner.height / 2
                xScale: corner.atLeft ? 1 : -1
                yScale: corner.atTop ? 1 : -1
            }
            ShapePath {
                strokeWidth: -1
                fillColor: "black"
                PathLine {
                    x: root.radius
                    y: 0
                }
                PathArc {
                    x: 0
                    y: root.radius
                    radiusX: root.radius
                    radiusY: root.radius
                    direction: PathArc.Counterclockwise
                }
                PathLine {
                    x: 0
                    y: 0
                }
            }
        }
    }
}

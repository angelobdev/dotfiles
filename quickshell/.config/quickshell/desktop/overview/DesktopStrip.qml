import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Widgets
import ".."
import "../components"

// The desktops of a monitor along the top of the overview, in miniature, and the button for a new one. A click goes
// there; a window dropped on one moves to it.
Item {
    id: root
    required property ShaderEffectSource under
    property size screenSize: Qt.size(16, 9)
    // Where the monitor is among the others.
    property point origin: Qt.point(0, 0)
    property real maximumWidth: 1000
    // [{ id, count }], as the bar has them (bar/WorkspaceModel.js).
    property var desktops: []
    property int activeId: -1
    property int newId: 1
    property int dropId: 0
    property url wallpaper
    signal visited(int id)
    readonly property int spacing: 14
    readonly property int padding: 14
    readonly property real ratio: screenSize.width / Math.max(1, screenSize.height)
    // 112 high, or less when that many do not fit.
    readonly property real thumbHeight: Math.min(112, ((maximumWidth - 2 * padding - spacing) / (desktops.length + 0.5) - spacing) / ratio)
    readonly property real thumbWidth: Math.round(thumbHeight * ratio)
    width: row.width + 2 * padding
    height: thumbHeight + 24 + 2 * padding
    // The desktop under a point of the window, 0 for none.
    function desktopAt(at) {
        const inside = row.mapFromItem(null, at.x, at.y);
        const child = row.childAt(inside.x, inside.y);
        return child?.desktopId ?? 0;
    }
    GlassLens {
        anchors.fill: parent
        under: root.under
        origin: Qt.point(root.x, root.y)
        corner: Theme.corner(24)
    }
    // A press beside the miniatures is not one on the desktop behind.
    MouseArea {
        anchors.fill: parent
    }
    Row {
        id: row
        x: root.padding
        y: root.padding
        spacing: root.spacing
        Repeater {
            model: ScriptModel {
                values: root.desktops
                objectProp: "id"
            }
            Item {
                id: desktop
                required property var modelData
                readonly property int desktopId: modelData.id
                readonly property bool current: desktopId === root.activeId
                readonly property bool target: root.dropId === desktopId && !current
                readonly property var windows: Hyprland.toplevels.values.filter(t => t.workspace?.id === desktopId && t.wayland && t.lastIpcObject?.at && t.lastIpcObject.hidden !== true)
                width: root.thumbWidth
                height: root.thumbHeight + 24
                Accessible.role: Accessible.Button
                Accessible.name: I18n.tr("bindings.workspace", [desktopId])
                Accessible.onPressAction: root.visited(desktopId)
                ClippingRectangle {
                    id: thumb
                    width: parent.width
                    height: root.thumbHeight
                    radius: Theme.corner(10)
                    color: Theme.panelBody
                    Image {
                        anchors.fill: parent
                        source: root.wallpaper
                        sourceSize: Qt.size(480, 300)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }
                    Repeater {
                        model: ScriptModel {
                            values: desktop.windows
                        }
                        WindowPicture {
                            required property var modelData
                            readonly property var ipc: modelData.lastIpcObject
                            readonly property real factor: root.thumbWidth / Math.max(1, root.screenSize.width)
                            toplevel: modelData
                            x: (ipc.at[0] - root.origin.x) * factor
                            y: (ipc.at[1] - root.origin.y) * factor
                            z: (ipc.floating ? 1000 : 500) - (ipc.focusHistoryID ?? 0)
                            width: ipc.size[0] * factor
                            height: ipc.size[1] * factor
                        }
                    }
                }
                Rectangle {
                    anchors {
                        fill: thumb
                        margins: -4
                    }
                    radius: thumb.radius + 4
                    color: "transparent"
                    border.width: 3
                    border.color: desktop.current || desktop.target ? Theme.accent : Qt.alpha(Theme.text, 0.35)
                    visible: desktop.current || desktop.target || pointer.containsMouse
                }
                Text {
                    anchors {
                        horizontalCenter: parent.horizontalCenter
                        bottom: parent.bottom
                    }
                    text: I18n.tr("bindings.workspace", [desktop.desktopId])
                    color: Theme.text
                    font.pixelSize: Theme.textSize(12)
                    font.weight: desktop.current ? Font.DemiBold : Font.Normal
                }
                MouseArea {
                    id: pointer
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: root.visited(desktop.desktopId)
                }
            }
        }
        Item {
            id: add
            readonly property int desktopId: root.newId
            readonly property bool target: root.dropId === desktopId
            width: Math.round(root.thumbWidth / 2)
            height: root.thumbHeight + 24
            Accessible.role: Accessible.Button
            Accessible.name: I18n.tr("overview.newDesktop")
            Accessible.onPressAction: root.visited(desktopId)
            Rectangle {
                width: parent.width
                height: root.thumbHeight
                radius: Theme.corner(10)
                color: Qt.alpha(Theme.text, addPointer.containsMouse || add.target ? 0.2 : 0.1)
                border.width: add.target ? 3 : 1
                border.color: add.target ? Theme.accent : Qt.alpha(Theme.text, 0.2)
                Icon {
                    anchors.centerIn: parent
                    width: 24
                    height: 24
                    name: "plus"
                    color: Theme.text
                }
            }
            MouseArea {
                id: addPointer
                anchors.fill: parent
                hoverEnabled: true
                onClicked: root.visited(add.desktopId)
            }
        }
    }
}

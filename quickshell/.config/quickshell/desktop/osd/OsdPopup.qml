import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import ".."
import "../components"
import "../services"

PanelWindow {
    id: root
    // Showing the window creates it, and Quickshell announces its screen again while visible is being set:
    // read directly, that re-entered the visible binding (a binding loop). A string notifies only on a change.
    readonly property string screenName: screen?.name ?? ""
    screen: Osd.targetScreen || Quickshell.screens[0]
    anchors.bottom: true
    // Room around the card for its shadow, and at least 8 px below it for its rise; the card itself stays where the
    // margin puts it.
    readonly property int room: 34
    readonly property int roomBelow: Math.max(8, Math.min(room, Config.osdBottomMargin))
    margins.bottom: Math.max(0, Config.osdBottomMargin - roomBelow)
    implicitWidth: Math.min(Math.max(240, Config.osdWidth), (screen?.width ?? 800) - 24) + 2 * room
    implicitHeight: room + card.height + roomBelow
    color: "transparent"
    visible: (Osd.visible || card.opacity > 0) && !Tablet.remaps(screenName)
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "desktop-osd"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    // An empty input region lets pointer events reach the application underneath.
    mask: Region {}

    Rectangle {
        id: card
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            margins: root.room
        }
        height: 56
        // A capsule, square only where the theme has no rounding at all.
        radius: Theme.radius > 0 ? height / 2 : 0
        color: Theme.surface
        border.width: Theme.frameWidth
        border.color: Theme.frameInactive
        GlassEdge {}
        opacity: Osd.visible ? 1 : 0
        transform: Translate {
            y: 8 * (1 - card.opacity)
        }
        Behavior on opacity {
            NumberAnimation {
                duration: Osd.visible ? Theme.motionFast : Theme.motionNormal
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Osd.visible ? Theme.easeOut : Theme.easeIn
            }
        }
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 20
            anchors.rightMargin: 26
            spacing: 14
            Icon {
                name: Osd.iconName
                Layout.preferredWidth: 26
                Layout.preferredHeight: 26
                color: Osd.muted ? Theme.muted : Theme.text
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: Osd.kind === "progress" ? 6 : 1
                // Only toggles and messages have a text: a level is its icon and its bar.
                Text {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    visible: text !== ""
                    text: Osd.kind === "progress" && Osd.detail !== "" ? Osd.title + " · " + Osd.detail : Osd.title
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: Theme.textSize(13)
                    font.weight: Font.DemiBold
                }
                Text {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    visible: Osd.kind === "state" && text !== ""
                    text: Osd.detail
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: Theme.muted
                    font.family: Theme.font
                    font.pixelSize: Theme.textSize(11)
                }
                Item {
                    id: bar
                    readonly property int gap: 2
                    Layout.fillWidth: true
                    visible: Osd.kind !== "state"
                    implicitHeight: 6
                    // Whole pixels, so every gap looks the same.
                    function edge(index) {
                        return Math.round(index * (width + gap) / Osd.segments);
                    }
                    Repeater {
                        model: Osd.segments
                        Rectangle {
                            required property int index
                            readonly property real startRadius: index === 0 ? height / 2 : 1
                            readonly property real endRadius: index === Osd.segments - 1 ? height / 2 : 1
                            x: bar.edge(index)
                            width: Math.max(0, bar.edge(index + 1) - bar.gap - x)
                            height: bar.height
                            topLeftRadius: startRadius
                            bottomLeftRadius: startRadius
                            topRightRadius: endRadius
                            bottomRightRadius: endRadius
                            color: index < Osd.filled ? Theme.text : Qt.alpha(Theme.text, 0.25)
                            Behavior on color {
                                ColorAnimation {
                                    duration: Theme.motionFast
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

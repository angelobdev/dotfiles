import QtQuick
import "../.."
import "../../components"

// One of the round buttons beside the empty search field of the launcher: a category to open.
Card {
    id: pill
    required property string iconName
    property string label: ""
    // The keyboard is on it.
    property bool current: false
    readonly property alias hovered: hover.hovered
    signal chosen
    radius: Math.min(Theme.corner(28), width / 2)
    // The tint of a chosen or hovered pill, over the surface so its glass stays.
    Rectangle {
        anchors.fill: parent
        anchors.margins: pill.border.width
        radius: Math.max(0, pill.radius - pill.border.width)
        color: pill.current ? Theme.selection : Theme.raised
        opacity: pill.current || pill.hovered ? 1 : 0
        Behavior on opacity {
            NumberAnimation {
                duration: Theme.motionFast
            }
        }
    }
    Icon {
        anchors.centerIn: parent
        width: Theme.hit(22)
        height: width
        name: pill.iconName
        color: pill.current ? Theme.accent : Theme.text
    }
    Accessible.role: Accessible.Button
    Accessible.name: label
    Accessible.onPressAction: chosen()
    HoverHandler {
        id: hover
    }
    // An area, not a TapHandler: the one of Card takes the press before a handler of the pill sees it.
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: pill.chosen()
    }
}

import QtQuick
import "../.."
import "../../components"

// One row of a card of options: its label on the left, a drop-down on the right, a line above all but the first.
Item {
    id: root
    property string label: ""
    property string hint: ""
    property bool first: false
    property alias options: combo.options
    property alias current: combo.current
    signal chosen(string name)
    width: parent?.width ?? 0
    height: visible ? Theme.hit(52) + (first ? 0 : 1) : 0
    Rectangle {
        visible: !root.first
        x: 20
        width: parent.width - 40
        height: 1
        color: Theme.panelLine
    }
    Text {
        id: words
        anchors {
            left: parent.left
            leftMargin: 20
            right: combo.left
            rightMargin: 14
            verticalCenter: combo.verticalCenter
        }
        text: root.label
        elide: Text.ElideRight
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: Theme.textSize(14)
        font.weight: 500
        HoverHandler {
            id: hover
        }
    }
    Loader {
        active: root.hint !== "" && hover.hovered
        sourceComponent: HintTooltip {
            target: words
            text: root.hint
            hovered: hover.hovered
        }
    }
    ChoiceCombo {
        id: combo
        anchors {
            right: parent.right
            rightMargin: 20
            bottom: parent.bottom
            bottomMargin: Math.round((Theme.hit(52) - height) / 2)
        }
        implicitHeight: Theme.hit(32)
        Accessible.name: root.label
        Accessible.description: root.hint
        onChosen: name => root.chosen(name)
    }
}

import QtQuick
import ".."
import "../components"

// A round button of the bars of the screenshot editor: a glyph, or a colour.
Item {
    id: root
    property string icon: ""
    property color swatch: "transparent"
    property string label: ""
    // Its shortcut, shown after the label.
    property string keys: ""
    property bool checked: false
    // The one Enter presses.
    property bool primary: false
    signal clicked
    width: Theme.hit(34)
    height: width
    opacity: enabled ? 1 : 0.35
    Accessible.role: Accessible.Button
    Accessible.name: label
    Accessible.checked: checked
    Accessible.onPressAction: if (enabled)
        clicked()
    Rectangle {
        anchors.fill: parent
        radius: Theme.curve(width / 2)
        color: root.primary || root.checked && root.icon !== "" ? Theme.accent : pointer.containsMouse ? Qt.alpha(Theme.text, 0.16) : "transparent"
    }
    Icon {
        visible: root.icon !== ""
        anchors.centerIn: parent
        width: 18
        height: 18
        name: root.icon || "close"
        color: root.primary || root.checked ? Theme.accentText : Theme.text
    }
    Rectangle {
        visible: root.icon === "" && root.swatch.a > 0
        anchors.centerIn: parent
        width: root.checked ? 22 : 18
        height: width
        radius: width / 2
        color: root.swatch
        border.width: root.checked ? 3 : 1
        border.color: root.checked ? Theme.text : Qt.alpha(Theme.text, 0.4)
    }
    MouseArea {
        id: pointer
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
    HintTooltip {
        target: root
        text: root.keys === "" ? root.label : root.label + " (" + root.keys + ")"
        hovered: pointer.containsMouse
        above: true
    }
}

import QtQuick
import QtQuick.Controls
import ".."
import "Panel.js" as Panel

TextField {
    id: root
    implicitHeight: Theme.hit(42)
    leftPadding: 12
    rightPadding: 12
    color: Theme.text
    placeholderTextColor: Theme.muted
    selectionColor: Theme.accent
    selectedTextColor: Theme.accentText
    font.family: Theme.font
    font.pixelSize: Theme.textSize(14)
    background: Rectangle {
        readonly property bool solid: Panel.solid(root)
        radius: solid ? Theme.corner(11) : Theme.corner(8)
        color: solid ? Theme.panelCard : Theme.background
        border.color: root.activeFocus ? Theme.accent : solid ? Theme.panelEdge : Theme.raised
    }
}

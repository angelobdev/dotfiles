import QtQuick
import QtQuick.Controls
import ".."

// The search field that fills a piece of glass: the sidebar of Settings and the header of a panel (PanelHeader.qml).
TextField {
    id: root
    leftPadding: 43
    rightPadding: 15
    verticalAlignment: TextInput.AlignVCenter
    color: Theme.text
    placeholderTextColor: Theme.muted
    selectionColor: Theme.accent
    selectedTextColor: Theme.accentText
    font.family: Theme.font
    font.pixelSize: Theme.textSize(14)
    Accessible.name: placeholderText
    background: Rectangle {
        radius: Theme.curve(height / 2)
        color: "transparent"
        border.width: root.activeFocus ? 2 : 0
        border.color: Theme.accent
    }
    Icon {
        x: 15
        anchors.verticalCenter: parent.verticalCenter
        width: 18
        height: 18
        name: "search"
    }
}

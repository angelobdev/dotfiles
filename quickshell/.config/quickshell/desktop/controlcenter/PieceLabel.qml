import QtQuick
import ".."

// The two lines of a piece: its name and its state.
Column {
    id: root
    property string title: ""
    property string status: ""
    spacing: 2
    Text {
        width: parent.width
        height: Math.round(font.pixelSize * 1.3)
        verticalAlignment: Text.AlignVCenter
        text: root.title
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: Theme.textSize(13)
        font.weight: 650
    }
    Text {
        width: parent.width
        height: Math.round(font.pixelSize * 1.25)
        verticalAlignment: Text.AlignVCenter
        text: root.status
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: Theme.muted
        font.family: Theme.font
        font.pixelSize: Theme.textSize(12)
        font.weight: Font.Medium
    }
}

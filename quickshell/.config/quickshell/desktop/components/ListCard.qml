import QtQuick
import ".."

// The card a list scrolls in: its rows nearly fill it, so their highlight reads as a row (GroupCard.qml for a group
// that does not scroll by itself).
Rectangle {
    default property alias content: inner.data
    property int inset: 6
    radius: Theme.curve(16)
    color: Theme.panelCard
    Item {
        id: inner
        anchors {
            fill: parent
            margins: parent.inset
        }
    }
}

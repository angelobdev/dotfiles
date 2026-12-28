import QtQuick
import ".."

// A piece with a disc, a name and a state side by side.
Piece {
    id: root
    property string icon: ""
    property bool on: checked
    implicitHeight: Theme.hit(78)
    Disc {
        id: disc
        anchors {
            left: parent.left
            leftMargin: Theme.hit(14)
            verticalCenter: parent.verticalCenter
        }
        icon: root.icon
        on: root.on
    }
    PieceLabel {
        anchors {
            left: disc.right
            leftMargin: 9
            right: parent.right
            rightMargin: 10
            verticalCenter: parent.verticalCenter
            verticalCenterOffset: 0.4
        }
        title: root.title
        status: root.status
    }
}

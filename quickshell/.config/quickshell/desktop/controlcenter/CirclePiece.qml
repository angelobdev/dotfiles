import QtQuick
import ".."

// A switch that is only its disc: the name and the state are in its tooltip.
Piece {
    id: root
    property string icon: ""
    checkable: true
    tooltip: title + "\n" + status
    implicitHeight: Theme.hit(78)
    Disc {
        anchors.centerIn: parent
        implicitWidth: Theme.hit(50)
        iconSize: 25
        icon: root.icon
        on: root.checked
    }
}

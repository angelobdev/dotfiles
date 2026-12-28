import QtQuick
import ".."
import "../components"

// The glyph of a piece on its disc, filled with the accent while it is on.
Rectangle {
    id: root
    property string icon: ""
    property bool on: false
    property int iconSize: 21
    implicitWidth: Theme.hit(42)
    implicitHeight: implicitWidth
    radius: Theme.curve(height / 2)
    color: on ? Theme.accent : Theme.disc
    Behavior on color {
        ColorAnimation {
            duration: Theme.motionFast
        }
    }
    Icon {
        anchors.centerIn: parent
        width: Theme.hit(root.iconSize)
        height: width
        name: root.icon
        color: root.on ? Theme.accentText : Theme.text
    }
}

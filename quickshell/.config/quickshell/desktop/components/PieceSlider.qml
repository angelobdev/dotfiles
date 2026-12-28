import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import ".."

// The slider of the Control Center and of the density of the glass: a thin groove and a wide knob, whose middle is the value.
Slider {
    id: root
    // The colour before the knob, and of the groove.
    property color fill: Theme.light ? Theme.text : Theme.handlePressed
    property color groove: Theme.groove
    property int knobWidth: 26
    property int knobHeight: 18
    from: 0
    to: 1
    live: true
    implicitHeight: Theme.hit(30)
    // Half a knob past each end, so the knob is centred on the ends.
    leftPadding: -knob.width / 2
    rightPadding: -knob.width / 2
    topPadding: 0
    bottomPadding: 0
    opacity: enabled ? 1 : 0.4
    background: Item {
        Rectangle {
            y: (root.height - height) / 2
            width: root.width
            height: 6
            radius: 3
            color: root.groove
            Rectangle {
                width: root.visualPosition * parent.width
                height: parent.height
                radius: 3
                color: root.fill
            }
        }
    }
    handle: Item {
        id: knob
        x: root.leftPadding + root.visualPosition * (root.availableWidth - width)
        y: (root.height - height) / 2
        implicitWidth: Theme.hit(root.knobWidth)
        implicitHeight: Theme.hit(root.knobHeight)
        RectangularShadow {
            anchors.fill: parent
            radius: face.radius
            offset.y: 1
            blur: 4
            color: "#59000000"
            visible: !Theme.reduceEffects
        }
        Rectangle {
            id: face
            anchors.fill: parent
            radius: Theme.curve(height / 2)
            color: root.pressed ? "#f0f0f0" : "white"
            // The ring of the keyboard focus, around the knob.
            Rectangle {
                anchors.fill: parent
                anchors.margins: -4
                visible: root.activeFocus && root.focusReason !== Qt.MouseFocusReason
                color: "transparent"
                radius: face.radius + 4
                border.width: 2
                border.color: Theme.text
            }
        }
    }
}

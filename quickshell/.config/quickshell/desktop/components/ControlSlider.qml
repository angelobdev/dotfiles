import QtQuick
import QtQuick.Controls
import ".."

Slider {
    id: root
    from: 0
    to: 1
    live: true
    implicitHeight: Theme.hit(30)
    leftPadding: 8
    rightPadding: 8
    opacity: enabled ? 1 : 0.4
    background: Rectangle {
        x: root.leftPadding
        y: (root.height - height) / 2
        width: root.availableWidth
        height: 7
        radius: 4
        color: Theme.track
        Rectangle {
            width: root.visualPosition * parent.width
            height: parent.height
            radius: 4
            color: Theme.accent
        }
    }
    handle: Rectangle {
        x: root.leftPadding + root.visualPosition * (root.availableWidth - width)
        y: (root.height - height) / 2
        width: Theme.hit(18)
        height: Theme.hit(18)
        radius: Theme.corner(Theme.hit(9))
        color: root.pressed ? Theme.handlePressed : Theme.text
        border.width: root.activeFocus ? 2 : 0
        border.color: Theme.handleFocus
    }
    // The ring of the focused buttons (ActionButton): the border of the handle alone is too close to its fill.
    Rectangle {
        anchors.fill: parent
        visible: root.activeFocus && root.focusReason !== Qt.MouseFocusReason
        color: "transparent"
        radius: Theme.corner(8)
        border.width: 2
        border.color: Theme.text
    }
}

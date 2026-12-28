import QtQuick
import ".."
import "../components"

// One of the pieces the Control Center is made of: a surface of its own that a click, Space or Enter acts on. One with
// details shows them on a right click, a long press or the Menu key, in a piece under it (DetailsPiece.qml).
Card {
    id: root
    property string title: ""
    property string status: ""
    property string tooltip: ""
    property bool available: true
    property bool hasDetails: false
    // A switch, on or off; else a button.
    property bool checkable: false
    property bool checked: false
    signal triggered
    signal detailsRequested
    // A pill while the windows are rounded.
    radius: Theme.curve(height / 2)
    opacity: available ? 1 : 0.55
    activeFocusOnTab: true
    Keys.onSpacePressed: event => press(event)
    Keys.onReturnPressed: event => press(event)
    Keys.onEnterPressed: event => press(event)
    Keys.onMenuPressed: if (hasDetails)
        detailsRequested()
    Accessible.role: checkable ? Accessible.CheckBox : Accessible.Button
    Accessible.name: title
    Accessible.description: status
    Accessible.checkable: checkable
    Accessible.checked: checked
    Accessible.onPressAction: if (available)
        triggered()
    function press(event) {
        if (available && !event.isAutoRepeat)
            triggered();
    }
    // Hover, and the ring of the keyboard focus.
    Rectangle {
        anchors.fill: parent
        anchors.margins: root.border.width
        radius: Math.max(0, root.radius - root.border.width)
        color: Theme.raised
        opacity: mouse.containsMouse && root.available ? 1 : 0
        Behavior on opacity {
            NumberAnimation {
                duration: Theme.motionFast
            }
        }
    }
    Rectangle {
        anchors.fill: parent
        visible: root.activeFocus && root.focusReason !== Qt.MouseFocusReason
        color: "transparent"
        radius: root.radius
        border.width: 2
        border.color: Theme.text
    }
    MouseArea {
        id: mouse
        property bool held: false
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        pressAndHoldInterval: 500
        onPressed: held = false
        onPressAndHold: {
            held = true;
            if (root.hasDetails)
                root.detailsRequested();
        }
        onClicked: event => {
            if (held)
                return;
            if (event.button === Qt.RightButton) {
                if (root.hasDetails)
                    root.detailsRequested();
            } else if (root.available) {
                root.triggered();
            }
        }
    }
    Loader {
        active: mouse.containsMouse && (root.tooltip !== "" || root.hasDetails)
        sourceComponent: HintTooltip {
            target: root
            text: [root.tooltip, root.hasDetails ? I18n.tr("controlCenter.detailsHint") : ""].filter(part => part !== "").join("\n")
            hovered: mouse.containsMouse && !mouse.pressed
        }
    }
}

import QtQuick
import QtQuick.Layouts
import ".."
import "../components"

// A piece with a value to slide: its name and the value over an icon and the slider.
Card {
    id: root
    property string title: ""
    property string value: ""
    property string icon: ""
    // What a click on the icon does, for its tooltip; "" leaves it a picture.
    property string iconTooltip: ""
    property string detailsTooltip: ""
    property bool hasDetails: false
    property alias slider: slider
    signal iconClicked
    signal detailsRequested
    implicitHeight: Math.max(Theme.hit(84), column.implicitHeight + 24)
    radius: Theme.curve(32)
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        // A right click anywhere, a click or a long press beside the slider.
        onClicked: if (root.hasDetails)
            root.detailsRequested()
    }
    Loader {
        active: mouse.containsMouse && root.hasDetails
        sourceComponent: HintTooltip {
            target: root
            text: root.detailsTooltip
            hovered: mouse.containsMouse && !mouse.pressed
        }
    }
    ColumnLayout {
        id: column
        anchors {
            left: parent.left
            right: parent.right
            verticalCenter: parent.verticalCenter
            leftMargin: 20
            rightMargin: 20
        }
        spacing: 13
        RowLayout {
            Layout.preferredHeight: Math.round(Theme.textSize(13) * 1.3)
            spacing: 8
            Text {
                Layout.fillWidth: true
                text: root.title
                elide: Text.ElideRight
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: Theme.textSize(13)
                font.weight: 650
            }
            Text {
                text: root.value
                color: Theme.muted
                font.family: Theme.font
                font.pixelSize: Theme.textSize(13)
                font.weight: Font.Medium
            }
        }
        RowLayout {
            Layout.preferredHeight: Theme.hit(20)
            spacing: 12
            Icon {
                Layout.preferredWidth: Theme.hit(20)
                Layout.preferredHeight: Theme.hit(20)
                name: root.icon
                activeFocusOnTab: root.iconTooltip !== ""
                Accessible.role: root.iconTooltip !== "" ? Accessible.Button : Accessible.Graphic
                Accessible.name: root.iconTooltip
                Accessible.onPressAction: root.iconClicked()
                Keys.onSpacePressed: root.iconClicked()
                Keys.onReturnPressed: root.iconClicked()
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: -5
                    visible: parent.activeFocus && parent.focusReason !== Qt.MouseFocusReason
                    color: "transparent"
                    radius: Theme.curve(15)
                    border.width: 2
                    border.color: Theme.text
                }
                MouseArea {
                    id: iconMouse
                    anchors.fill: parent
                    anchors.margins: -8
                    enabled: root.iconTooltip !== ""
                    hoverEnabled: true
                    onClicked: root.iconClicked()
                }
                Loader {
                    active: iconMouse.containsMouse
                    sourceComponent: HintTooltip {
                        target: iconMouse
                        text: root.iconTooltip
                        hovered: iconMouse.containsMouse && !iconMouse.pressed
                    }
                }
            }
            PieceSlider {
                id: slider
                Layout.fillWidth: true
                Layout.preferredHeight: Theme.hit(20)
                Keys.onMenuPressed: if (root.hasDetails)
                    root.detailsRequested()
            }
        }
    }
}

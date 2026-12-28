import QtQuick
import QtQuick.Layouts
import ".."
import "../components"
import "../services"
import "displays"

// Displays (Super + P, the F1 key of the OmniBook): the monitors and their mode (displays/DisplayView.qml).
Overlay {
    id: root
    panelName: "displays"
    dialog: true
    SolidCard {
        id: card
        settingsSection: "displays"
        title: I18n.tr("displays.title")
        anchors.centerIn: parent
        width: Math.min(Theme.dialogNarrow, parent.width - 48)
        height: column.implicitHeight + card.chrome
        ColumnLayout {
            id: column
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
            }
            spacing: 14
            DisplayView {
                Layout.fillWidth: true
                shown: root.visible
            }
        }
    }
}

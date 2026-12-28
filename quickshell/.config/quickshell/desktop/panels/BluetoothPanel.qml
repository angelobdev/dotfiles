import QtQuick
import QtQuick.Layouts
import ".."
import "../components"
import "../services"
import "bluetooth"

Overlay {
    id: root
    panelName: "bluetooth"
    SidePanelCard {
        id: card
        settingsSection: "bluetooth"
        title: I18n.tr("bluetooth.title")
        showBack: true
        ColumnLayout {
            anchors.fill: parent
            spacing: 12
            BluetoothView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                shown: root.visible
            }
        }
    }
}

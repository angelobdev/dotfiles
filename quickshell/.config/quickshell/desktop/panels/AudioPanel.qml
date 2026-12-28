import QtQuick
import QtQuick.Layouts
import ".."
import "../components"
import "../services"
import "audio"

// Sound: a side panel under the bar like its siblings Network and Bluetooth, pushed from the Control Center.
Overlay {
    panelName: "audio"
    SidePanelCard {
        id: card
        title: I18n.tr("audio.panelTitle")
        showBack: true
        settingsSection: "sound"
        ColumnLayout {
            anchors.fill: parent
            spacing: 12
            AudioView {
                Layout.fillWidth: true
                Layout.fillHeight: true
            }
        }
    }
}

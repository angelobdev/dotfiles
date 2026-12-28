import QtQuick
import QtQuick.Layouts
import ".."
import "../components"
import "../services"
import "updates"

// Available updates, opened from the bar icon that shows while there are any (or desktop-shell toggle
// updates): what would be updated, when it was checked, and Update, which opens a terminal on the updates
// screen of the guided installer (desktop-updates upgrade, desktop-manager updates).
Overlay {
    id: root
    panelName: "updates"
    SidePanelCard {
        id: card
        settingsSection: "updates"
        title: I18n.tr("updates.title")
        height: Math.min(layout.implicitHeight + card.chrome, parent.height - Theme.panelClearance)
        ColumnLayout {
            id: layout
            anchors.fill: parent
            spacing: 12
            UpdatesView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                shown: root.visible
            }
        }
    }
}

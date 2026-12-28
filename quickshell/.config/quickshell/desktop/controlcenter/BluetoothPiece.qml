import QtQuick
import Quickshell.Bluetooth
import ".."

PillPiece {
    readonly property int connected: Bluetooth.devices.values.filter(d => d.connected).length
    icon: "bluetooth"
    on: Bluetooth.defaultAdapter?.enabled ?? false
    title: I18n.tr("bluetooth.title")
    status: !Bluetooth.defaultAdapter ? I18n.tr("common.unavailable") : !Bluetooth.defaultAdapter.enabled ? I18n.tr("common.off") : connected > 0 ? I18n.plural("bluetooth.connectedCount.one", "bluetooth.connectedCount.other", connected) : I18n.tr("common.on")
    tooltip: I18n.tr("bluetooth.devicesTitle")
    onTriggered: ShellState.push("bluetooth")
}

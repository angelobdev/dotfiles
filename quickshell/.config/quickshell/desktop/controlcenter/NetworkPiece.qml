import QtQuick
import Quickshell.Networking
import ".."
import "../services"

PillPiece {
    readonly property var device: Networking.devices.values.find(d => d.connected)
    readonly property var network: device?.networks.values.find(n => n.connected)
    icon: NetworkInfo.icon(network)
    on: !!device
    title: I18n.tr("network.label")
    status: network?.name || (device ? I18n.tr("common.on") : Networking.wifiEnabled ? I18n.tr("network.notConnected") : I18n.tr("network.wifiOff"))
    tooltip: I18n.tr("network.tooltip")
    onTriggered: ShellState.push("network")
}

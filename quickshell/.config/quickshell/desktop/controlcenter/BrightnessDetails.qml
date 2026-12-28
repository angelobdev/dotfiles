import QtQuick
import QtQuick.Layouts
import ".."
import "../components"
import "../services"

// Which screen the slider of the piece above moves, the other screens, and what went wrong.
DetailsPiece {
    id: root
    // The slider moves this screen, which is not always the one the panel is open on.
    title: !Brightness.primary ? I18n.tr("brightness.noDisplay") : Brightness.primary.name !== ShellState.activeScreen?.name ? I18n.tr("brightness.otherScreen", [HyprSettings.displayName(Brightness.primary.name)]) : HyprSettings.displayName(Brightness.primary.name)
    Text {
        visible: !!Brightness.primary && !Brightness.primary.available
        text: Brightness.primary?.error || I18n.tr("common.loading")
        textFormat: Text.PlainText
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        color: Theme.muted
        font.family: Theme.font
        font.pixelSize: Theme.textSize(12)
    }
    Repeater {
        model: Brightness.otherNames
        ColumnLayout {
            id: monitorRow
            required property string modelData
            readonly property var monitor: Brightness.monitors.find(m => m.name === modelData)
            readonly property string label: HyprSettings.displayName(modelData)
            Layout.fillWidth: true
            spacing: 3
            Text {
                text: monitorRow.label + ((monitorRow.monitor?.available ?? false) ? " · " + Brightness.displayPercent(monitorRow.monitor) + "%" : "")
                textFormat: Text.PlainText
                color: Theme.muted
                font.pixelSize: Theme.textSize(11)
            }
            ControlSlider {
                id: otherSlider
                Layout.fillWidth: true
                from: 1
                to: 100
                stepSize: 1
                enabled: monitorRow.monitor?.available ?? false
                onMoved: Brightness.setBrightness(monitorRow.monitor, value)
                Accessible.name: I18n.tr("osd.brightness", [monitorRow.label])
                Binding on value {
                    when: !otherSlider.pressed
                    value: Brightness.displayPercent(monitorRow.monitor)
                }
            }
            Text {
                visible: !(monitorRow.monitor?.available ?? false)
                text: monitorRow.monitor?.error || I18n.tr("common.loading")
                textFormat: Text.PlainText
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                color: Theme.muted
                font.pixelSize: Theme.textSize(11)
            }
        }
    }
    Text {
        visible: Brightness.error !== ""
        text: Brightness.error
        textFormat: Text.PlainText
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        color: Theme.dangerText
        font.family: Theme.font
        font.pixelSize: Theme.textSize(12)
    }
}

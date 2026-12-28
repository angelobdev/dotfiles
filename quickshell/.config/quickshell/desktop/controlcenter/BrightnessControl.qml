import QtQuick
import QtQuick.Layouts
import ".."
import "../components"
import "../services"

ControlTile {
    id: root
    property bool expanded: ShellState.recall("controls/brightnessExpanded", Config.expandMonitors)
    onExpandedChanged: ShellState.remember("controls/brightnessExpanded", expanded)
    implicitHeight: column.implicitHeight + 24
    ColumnLayout {
        id: column
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            margins: 12
        }
        spacing: 4
        RowLayout {
            Text {
                text: I18n.tr("brightness.title")
                color: Theme.text
                font.pixelSize: Theme.textSize(13)
                font.weight: Font.DemiBold
                Layout.fillWidth: true
            }
            Text {
                text: Brightness.primary?.available ? Brightness.displayPercent(Brightness.primary) + "%" : "—"
                color: Theme.muted
                font.pixelSize: Theme.textSize(12)
            }
            CompactIconButton {
                visible: Brightness.others.length > 0
                iconName: "chevron-down"
                rotation: root.expanded ? 180 : 0
                Behavior on rotation {
                    NumberAnimation {
                        duration: Theme.motionNormal
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.easeOut
                    }
                }
                tooltip: I18n.tr("brightness.otherDisplays")
                implicitHeight: Theme.hit(26)
                implicitWidth: Theme.hit(28)
                onClicked: root.expanded = !root.expanded
            }
        }
        Text {
            // The slider moves this screen, which is not always the one the panel is open on.
            text: !Brightness.primary ? I18n.tr("brightness.noDisplay") : Brightness.primary.name !== ShellState.activeScreen?.name ? I18n.tr("brightness.otherScreen", [HyprSettings.displayName(Brightness.primary.name)]) : HyprSettings.displayName(Brightness.primary.name)
            textFormat: Text.PlainText
            color: Theme.muted
            font.pixelSize: Theme.textSize(11)
        }
        RowLayout {
            Icon {
                name: "sun"
                Layout.preferredWidth: 20
                Layout.preferredHeight: 20
            }
            ControlSlider {
                id: primarySlider
                Layout.fillWidth: true
                from: 1
                to: 100
                stepSize: 1
                enabled: Brightness.primary?.available ?? false
                onMoved: Brightness.setBrightness(Brightness.primary, value)
                Accessible.name: I18n.tr("brightness.primaryDisplay")
                Binding on value {
                    when: !primarySlider.pressed
                    value: Brightness.displayPercent(Brightness.primary)
                }
            }
        }
        Text {
            visible: !!Brightness.primary && !Brightness.primary.available
            text: Brightness.primary?.error || I18n.tr("common.loading")
            textFormat: Text.PlainText
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            color: Theme.muted
            font.pixelSize: Theme.textSize(11)
        }
        Expander {
            expanded: root.expanded && Brightness.others.length > 0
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
        }
        Text {
            visible: Brightness.error !== ""
            text: Brightness.error
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            color: Theme.dangerText
            font.pixelSize: Theme.textSize(11)
        }
    }
}

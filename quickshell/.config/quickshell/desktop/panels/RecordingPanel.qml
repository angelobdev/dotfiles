import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."
import "../components"
import "../services"

Overlay {
    id: root
    panelName: "recording"
    property string monitor: ""
    property bool area: ShellState.recall("recording/area", false)
    onAreaChanged: ShellState.remember("recording/area", area)
    property string audioMode: ShellState.recall("recording/audioMode", "none")
    onAudioModeChanged: ShellState.remember("recording/audioMode", audioMode)
    onOpened: monitor = ShellState.activeScreen?.name || Quickshell.screens[0]?.name || ""
    SidePanelCard {
        id: card
        title: I18n.tr("recording.title")
        height: Math.min(460, parent.height - Theme.panelClearance)
        ColumnLayout {
            anchors.fill: parent
            spacing: 14
            Text {
                text: Recording.running ? (Recording.stopping ? I18n.tr("recording.saving") : I18n.tr("recording.elapsed", [Recording.elapsed])) : I18n.tr("recording.chooseSource")
                color: Theme.text
                font.pixelSize: Theme.textSize(15)
            }
            GroupCard {
                visible: !Recording.running
                Layout.fillWidth: true
                spacing: 10
                ChoiceChips {
                    options: [
                        {
                            name: "display",
                            label: I18n.tr("recording.display")
                        },
                        {
                            name: "area",
                            label: I18n.tr("recording.area")
                        }
                    ]
                    current: root.area ? "area" : "display"
                    onChosen: name => root.area = name === "area"
                }
                ChoiceChips {
                    visible: !root.area
                    options: Quickshell.screens.map(screen => ({
                                name: screen.name,
                                label: HyprSettings.displayName(screen.name)
                            }))
                    current: root.monitor
                    onChosen: name => root.monitor = name
                }
            }
            Heading {
                visible: !Recording.running
                section: true
                text: I18n.tr("audio.title")
            }
            GroupCard {
                visible: !Recording.running
                Layout.fillWidth: true
                ChoiceChips {
                    options: [
                        {
                            name: "none",
                            label: I18n.tr("recording.noAudio")
                        },
                        {
                            name: "output",
                            label: I18n.tr("audio.speaker")
                        },
                        {
                            name: "input",
                            label: I18n.tr("audio.microphone")
                        }
                    ]
                    current: root.audioMode
                    onChosen: name => root.audioMode = name
                }
            }
            Text {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: Recording.error || Recording.path || I18n.tr("recording.saveLocationHint")
                color: Recording.error ? Theme.dangerText : Theme.muted
                font.pixelSize: Theme.textSize(12)
                textFormat: Text.PlainText
            }
            Item {
                Layout.fillHeight: true
            }
            ActionButton {
                Layout.fillWidth: true
                text: Recording.running ? I18n.tr("recording.stopAndSave") : I18n.tr("recording.start")
                iconName: Recording.running ? "stop" : "record"
                destructive: Recording.running
                highlighted: !Recording.running
                enabled: !Recording.stopping && !Recording.selecting && !!root.monitor
                onClicked: Recording.running ? Recording.stop() : Recording.start(root.monitor, root.area, root.audioMode)
            }
        }
    }
}

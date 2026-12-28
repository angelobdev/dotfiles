import QtQuick
import QtQuick.Layouts
import ".."
import "../components"
import "../services"

// The outputs and inputs, the level of the input, and the way to the Sound panel.
DetailsPiece {
    title: Audio.sink ? Audio.deviceName(Audio.sink) : I18n.tr("audio.noOutput")
    Text {
        text: I18n.tr("audio.outputsHeading")
        color: Theme.muted
        font.pixelSize: Theme.textSize(11)
        font.letterSpacing: 1
    }
    Repeater {
        model: Audio.outputs
        ActionButton {
            required property var modelData
            Layout.fillWidth: true
            alignLeft: true
            implicitHeight: Theme.hit(34)
            font.pixelSize: Theme.textSize(12)
            text: Audio.deviceName(modelData)
            textElide: Text.ElideMiddle
            tooltip: Audio.deviceDetails(modelData)
            iconName: "volume-high"
            iconSize: 16
            normalColor: Audio.absent(modelData) ? Theme.muted : Theme.text
            highlighted: Audio.sink?.id === modelData.id
            tone: "state"
            onClicked: Audio.selectOutput(modelData)
        }
    }
    Text {
        text: I18n.tr("audio.inputsHeading")
        color: Theme.muted
        font.pixelSize: Theme.textSize(11)
        font.letterSpacing: 1
        Layout.topMargin: 10
    }
    Repeater {
        model: Audio.inputs
        ActionButton {
            required property var modelData
            Layout.fillWidth: true
            alignLeft: true
            implicitHeight: Theme.hit(34)
            font.pixelSize: Theme.textSize(12)
            text: Audio.deviceName(modelData)
            textElide: Text.ElideMiddle
            tooltip: Audio.deviceDetails(modelData)
            iconName: "microphone"
            iconSize: 16
            highlighted: Audio.source?.id === modelData.id
            tone: "state"
            onClicked: Audio.selectInput(modelData)
        }
    }
    RowLayout {
        CompactIconButton {
            implicitWidth: Theme.hit(30)
            iconName: "microphone"
            iconSize: 18
            tooltip: I18n.tr("audio.toggleMicrophone")
            enabled: !!Audio.source
            highlighted: Audio.source?.audio?.muted ?? false
            tone: "state"
            onClicked: Audio.toggleMic()
        }
        ControlSlider {
            Layout.fillWidth: true
            enabled: !!Audio.source
            value: Audio.inputVolume / 100
            onMoved: Audio.setInputVolume(value)
            Accessible.name: I18n.tr("audio.inputVolume")
        }
        Text {
            text: Audio.inputVolume + "%"
            color: Theme.muted
            font.pixelSize: Theme.textSize(12)
        }
    }
    ActionButton {
        outlined: true
        text: I18n.tr("audio.openPanel")
        font.pixelSize: Theme.textSize(12)
        onClicked: ShellState.push("audio")
    }
}

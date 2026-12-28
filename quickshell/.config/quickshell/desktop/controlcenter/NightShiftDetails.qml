import QtQuick
import QtQuick.Layouts
import ".."
import "../components"
import "../services"

// The mode and the temperature of Night shift.
DetailsPiece {
    title: I18n.tr("nightShift.title")
    ChoiceChips {
        options: [
            {
                name: "off",
                label: I18n.tr("nightShift.modes.off")
            },
            {
                name: "on",
                label: I18n.tr("nightShift.modes.on")
            },
            {
                name: "auto",
                label: I18n.tr("nightShift.modes.auto")
            }
        ]
        current: NightShift.mode
        onChosen: name => NightShift.setMode(name)
    }
    Text {
        Layout.fillWidth: true
        text: I18n.tr("nightShift.schedule", [Config.nightShiftStart, Config.nightShiftEnd])
        wrapMode: Text.WordWrap
        font.family: Theme.font
        font.pixelSize: Theme.textSize(11)
        color: Theme.muted
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 10
        Text {
            text: I18n.tr("nightShift.kelvin", [slider.value])
            font.family: Theme.font
            font.pixelSize: Theme.textSize(12)
            color: Theme.text
            Layout.preferredWidth: 60
        }
        ControlSlider {
            id: slider
            Layout.fillWidth: true
            from: NightShift.minimum
            to: NightShift.maximum
            stepSize: 100
            value: NightShift.temperature
            // Saved and sent to hyprsunset once the drag ends; arrow keys apply each step.
            onPressedChanged: if (!pressed)
                NightShift.setTemperature(value)
            onMoved: if (!pressed)
                NightShift.setTemperature(value)
            Accessible.name: I18n.tr("nightShift.temperature")
        }
    }
}

import QtQuick
import QtQuick.Layouts
import ".."
import "../components"
import "../services"

// The focus sessions of Do Not Disturb.
DetailsPiece {
    title: I18n.tr("notifications.doNotDisturb")
    ChoiceChips {
        options: [
            {
                name: "0",
                label: I18n.tr("common.off")
            }
        ].concat([25, 50, 90].map(minutes => ({
                    name: String(minutes),
                    label: I18n.tr("focus.start", [minutes])
                })))
        current: Focus.active ? String(SessionState.focusMinutes) : "0"
        onChosen: name => name === "0" ? Focus.stop(false) : Focus.start(Number(name))
    }
    Text {
        Layout.fillWidth: true
        text: Focus.active ? I18n.tr("focus.minutesLeft", [Focus.minutesLeft]) + " · " + I18n.tr("focus.details") : I18n.tr("focus.details")
        wrapMode: Text.WordWrap
        font.family: Theme.font
        font.pixelSize: Theme.textSize(11)
        color: Theme.muted
    }
}

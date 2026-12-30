import QtQuick
import QtQuick.Layouts
import ".."
import "../components"
import "../services"

// How long Keep awake stays on.
DetailsPiece {
    title: I18n.tr("idle.keepAwake")
    ChoiceChips {
        options: [
            {
                name: "off",
                label: I18n.tr("common.off")
            }
        ].concat([30, 60, 120].map(minutes => ({
                    name: String(minutes),
                    label: minutes < 60 ? I18n.tr("focus.start", [minutes]) : I18n.tr("idle.hours", [minutes / 60])
                })), [
            {
                name: "on",
                label: I18n.tr("idle.always")
            }
        ])
        current: Idle.timed ? String(SessionState.keepAwakeMinutes) : Idle.keepAwake ? "on" : "off"
        onChosen: name => name === "on" || name === "off" ? Idle.setKeepAwake(name === "on") : Idle.start(Number(name))
    }
    Text {
        Layout.fillWidth: true
        text: Idle.timed ? Idle.timeLeft + " · " + I18n.tr("idle.details") : I18n.tr("idle.details")
        wrapMode: Text.WordWrap
        font.family: Theme.font
        font.pixelSize: Theme.textSize(11)
        color: Theme.muted
    }
}

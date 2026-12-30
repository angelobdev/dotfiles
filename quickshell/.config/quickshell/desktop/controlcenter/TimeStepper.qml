import QtQuick
import QtQuick.Layouts
import ".."
import "../components"
import "../services/NightShiftSchedule.js" as NightShiftSchedule

// A time of the day (HH:MM), typed, or moved a quarter of an hour at a time.
RowLayout {
    id: root
    property string label: ""
    property string value: ""
    signal changed(string value)
    spacing: 6
    Text {
        Layout.fillWidth: true
        text: root.label
        elide: Text.ElideRight
        font.family: Theme.font
        font.pixelSize: Theme.textSize(12)
        color: Theme.text
    }
    component Step: ActionButton {
        property int minutes: 0
        implicitWidth: Theme.hit(32)
        implicitHeight: Theme.hit(32)
        leftPadding: 0
        rightPadding: 0
        corner: Theme.curve(height / 2)
        autoRepeat: true
        onClicked: root.changed(NightShiftSchedule.shift(root.value, minutes))
    }
    Step {
        text: "−"
        minutes: -15
        Accessible.name: I18n.tr("nightShift.earlier", [root.label])
    }
    InputField {
        id: field
        // The time as saved again, also after what was typed.
        function restore() {
            text = Qt.binding(() => root.value);
        }
        implicitWidth: 74
        implicitHeight: Theme.hit(32)
        horizontalAlignment: TextInput.AlignHCenter
        font.pixelSize: Theme.textSize(13)
        text: root.value
        placeholderText: I18n.tr("settings.timePlaceholder")
        inputMethodHints: Qt.ImhTime
        validator: RegularExpressionValidator {
            regularExpression: /^([01][0-9]|2[0-3]):[0-5][0-9]$/
        }
        Accessible.name: root.label
        // Enter, or the focus elsewhere.
        onEditingFinished: {
            if (acceptableInput && text !== root.value)
                root.changed(text);
        }
        onActiveFocusChanged: if (!activeFocus)
            restore()
        Keys.onUpPressed: root.changed(NightShiftSchedule.shift(root.value, 15))
        Keys.onDownPressed: root.changed(NightShiftSchedule.shift(root.value, -15))
    }
    Step {
        text: "+"
        minutes: 15
        Accessible.name: I18n.tr("nightShift.later", [root.label])
    }
}

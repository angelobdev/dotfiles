pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Shell toggles that outlive restarts and logins (Keep awake, Do Not Disturb, rotation lock, the on-screen
// keyboard form, Night shift), in one small state file. A missing or unreadable file leaves them off, as before they were saved.
Singleton {
    id: root
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/desktop-shell"
    readonly property bool keepAwake: state.keepAwake === true
    // When Keep awake turns off by itself (ms since epoch), 0 for never, and the length chosen.
    readonly property real keepAwakeUntil: state.keepAwakeUntil
    readonly property int keepAwakeMinutes: state.keepAwakeMinutes
    readonly property bool quiet: state.quiet === true
    readonly property bool rotationLock: state.rotationLock === true
    readonly property bool oskFloating: state.oskFloating === true
    readonly property bool oskExtra: state.oskExtra === true
    readonly property string oskTouch: state.oskTouch
    readonly property string nightShiftMode: state.nightShiftMode
    readonly property int nightShiftTemperature: state.nightShiftTemperature
    readonly property real nightShiftOverrideUntil: state.nightShiftOverrideUntil
    readonly property bool nightShiftOverrideValue: state.nightShiftOverrideValue === true
    readonly property real focusUntil: state.focusUntil
    readonly property int focusMinutes: state.focusMinutes
    readonly property bool focusQuietBefore: state.focusQuietBefore === true
    // Recently picked emoji, space separated, newest first.
    readonly property string emojiRecent: state.emojiRecent
    // [{id, at (ms), text}] (services/Reminders.qml).
    readonly property var reminders: state.reminders
    function set(key, value) {
        if (state[key] === value)
            return;
        state[key] = value;
        file.writeAdapter();
    }
    // Several keys with one write: separate writes in a row can read an earlier one back over the later values.
    function setMany(values) {
        let changed = false;
        for (const key in values) {
            if (state[key] !== values[key]) {
                state[key] = values[key];
                changed = true;
            }
        }
        if (changed)
            file.writeAdapter();
    }
    FileView {
        id: file
        path: root.stateDir + "/session.json"
        // Read at once: a write before the first read would save the defaults over the saved values.
        blockLoading: true
        // Only the shell writes this file: watching it made the echo of one write undo the next.
        atomicWrites: true
        printErrors: false
        adapter: JsonAdapter {
            id: state
            property bool keepAwake: false
            property real keepAwakeUntil: 0
            property int keepAwakeMinutes: 0
            property bool quiet: false
            property bool rotationLock: false
            property bool oskFloating: false
            property bool oskExtra: false
            property string oskTouch: ""
            property string nightShiftMode: "off"
            property int nightShiftTemperature: 0
            property real nightShiftOverrideUntil: 0
            property bool nightShiftOverrideValue: false
            property real focusUntil: 0
            property int focusMinutes: 0
            property bool focusQuietBefore: false
            property string emojiRecent: ""
            property var reminders: []
        }
    }
}

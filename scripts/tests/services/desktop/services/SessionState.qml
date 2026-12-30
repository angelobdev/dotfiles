pragma Singleton
import QtQuick

QtObject {
    property string stateDir: "/state/desktop-shell"
    property bool quiet: false
    property bool keepAwake: false
    property real keepAwakeUntil: 0
    property int keepAwakeMinutes: 0
    property bool rotationLock: false
    property bool oskFloating: false
    property bool oskExtra: false
    property string oskTouch: ""
    function set(key, value) {
        this[key] = value;
    }
    function setMany(values) {
        for (const key in values)
            this[key] = values[key];
    }
}

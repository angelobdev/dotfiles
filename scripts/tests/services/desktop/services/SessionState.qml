pragma Singleton
import QtQuick

QtObject {
    property string stateDir: "/state/desktop-shell"
    property bool quiet: false
    property bool rotationLock: false
    property bool oskFloating: false
    property bool oskExtra: false
    property string oskTouch: ""
    function set(key, value) {
        this[key] = value;
    }
}

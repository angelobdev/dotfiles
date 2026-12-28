pragma Singleton
import QtQuick

QtObject {
    property var activeToplevel: null
    property var focusedMonitor: null
    property QtObject monitors: QtObject {
        property var values: []
    }
    property QtObject toplevels: QtObject {
        property var values: []
    }
    property var dispatched: []
    signal rawEvent(var event)
    function event(name, data) {
        rawEvent({
            name: name,
            data: data
        });
    }
    function dispatch(text) {
        dispatched.push(text);
    }
    function refreshMonitors() {
    }
    function refreshWorkspaces() {
    }
    function refreshToplevels() {
    }
}

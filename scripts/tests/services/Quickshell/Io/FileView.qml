import QtQuick
import StandIns

// Touches no file: the test loads what it holds, and counts what the service writes.
QtObject {
    id: file
    property string path: ""
    property bool preload: true
    property bool blockLoading: false
    property bool atomicWrites: false
    property bool printErrors: true
    property bool watchChanges: false
    property QtObject adapter: null
    property string content: ""
    property int writes: 0
    signal loaded
    signal loadFailed
    signal fileChanged
    function text() {
        return content;
    }
    function reload() {
    }
    function writeAdapter() {
        writes++;
    }
    function load(value) {
        content = typeof value === "string" ? value : JSON.stringify(value);
        if (adapter)
            for (const key in value)
                adapter[key] = value[key];
        loaded();
    }
    Component.onCompleted: Stand.files.push(file)
}

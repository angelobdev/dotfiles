import QtQuick
import StandIns

// Runs nothing: the test says what the program printed (say, answer) and reads what it was told (written).
QtObject {
    id: process
    default property list<QtObject> children_
    property bool running: false
    property var command: []
    property bool stdinEnabled: false
    property QtObject stdout: null
    property QtObject stderr: null
    property var written: []
    signal started
    signal exited(int code, int status)
    function write(text) {
        written.push(text.trim());
    }
    // A line of a program that keeps running.
    function say(value) {
        stdout.read(typeof value === "string" ? value : JSON.stringify(value));
    }
    // It ends. As in Quickshell the output is there before the exit, and running may be set again in either.
    function answer(value, code, errors) {
        running = false;
        for (const [stream, text] of [[stdout, typeof value === "string" ? value : JSON.stringify(value)], [stderr, errors ?? ""]]) {
            if (stream && "text" in stream) {
                stream.text = text;
                stream.streamFinished();
            }
        }
        exited(code ?? 0, 0);
    }
    onRunningChanged: if (running)
        started()
    Component.onCompleted: Stand.processes.push(process)
}

pragma Singleton
import QtQuick

// What the services under test started and opened, so that a test can look at it and answer.
QtObject {
    property var processes: []
    property var files: []
    // The notification server.
    property var server: null
    // The commands of Quickshell.execDetached, one string each.
    property var detached: []
    // The last process with this text in its command, running or not.
    function process(text) {
        return processes.filter(process => Array.from(process.command).join(" ").includes(text)).pop() ?? null;
    }
    function file(name) {
        return files.filter(file => file.path.endsWith("/" + name)).pop() ?? null;
    }
    function took(text) {
        return detached.filter(command => command.includes(text)).length;
    }
}

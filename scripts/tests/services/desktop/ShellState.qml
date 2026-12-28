pragma Singleton
import QtQuick
import Quickshell

QtObject {
    property string panel: ""
    property var memory: ({})
    signal launcherTyped(string text)
    function recall(key, fallback) {
        return memory[key] ?? fallback;
    }
    function remember(key, value) {
        memory[key] = value;
    }
    function close() {
        panel = "";
    }
    function open(name) {
        panel = name;
    }
    function screenNamed(name) {
        return Quickshell.screens.find(screen => screen.name === name) ?? null;
    }
}

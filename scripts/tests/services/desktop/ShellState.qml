pragma Singleton
import QtQuick
import Quickshell

QtObject {
    property string panel: ""
    function open(name) {
        panel = name;
    }
    function screenNamed(name) {
        return Quickshell.screens.find(screen => screen.name === name) ?? null;
    }
}

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// Whether a plugin, desktop-hypr or hyprglass, draws the glass behind the surfaces of the shell. The surfaces of a theme of liquid glass are clear
// only then: Hyprland's own blur alone would leave their text unreadable over a bright window (Theme.liquid).
Singleton {
    id: root
    property bool active: false
    Component.onCompleted: reader.running = true
    // The plugins load after the shell started, and a reload of the configuration turns the glass on and off.
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "configreloaded")
                again.restart();
        }
    }
    Timer {
        id: again
        interval: 100
        onTriggered: reader.running = true
    }
    Process {
        id: reader
        command: ["sh", "-c", "hyprctl -j getoption plugin:desktop:glass; echo; echo ,; hyprctl -j hyprglass status"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.active = text.split("\n,\n").some(part => {
                    try {
                        const reply = JSON.parse(part);
                        return reply.int === 1 || reply.features?.layers.active === true;
                    } catch (failure) {
                        return false;
                    }
                });
            }
        }
    }
}

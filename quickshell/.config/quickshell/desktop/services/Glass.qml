pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// Whether desktop-hypr draws the glass behind the surfaces of the shell. The surfaces of a theme of liquid glass are
// clear only then: Hyprland's own blur alone would leave their text unreadable over a bright window (Theme.liquid).
Singleton {
    id: root
    property bool active: false
    Component.onCompleted: reader.running = true
    // The plugin loads after the shell started, and a reload of the configuration turns the glass on and off.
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
        command: ["hyprctl", "-j", "getoption", "plugin:desktop:glass"]
        stdout: StdioCollector {
            onStreamFinished: {
                // Without the plugin the answer is not JSON.
                try {
                    root.active = JSON.parse(text).int === 1;
                } catch (failure) {
                    root.active = false;
                }
            }
        }
    }
}

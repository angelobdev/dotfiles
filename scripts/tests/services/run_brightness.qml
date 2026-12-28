import QtQuick
import QtTest
import StandIns
import Quickshell
import "../services"
import ".."

// The level of each monitor, from the keys, the sliders and slow reads, and the bar it shows.
TestCase {
    name: "Brightness"
    SignalSpy {
        id: spy
        target: Brightness
        signalName: "brightnessChanged"
    }
    function monitor(name, type, percent) {
        return {
            name: name,
            available: true,
            percent: percent,
            backend: {
                type: type,
                device: type === "backlight" ? "intel" : "3"
            }
        };
    }
    function level(percent) {
        return {
            intel: {
                percent: percent,
                floor: 1
            }
        };
    }
    function percents() {
        return Brightness.monitors.map(m => m.percent);
    }
    // name, percent and segments of the changes signalled since the last call.
    function changes() {
        const list = [];
        for (let i = 0; i < spy.count; i++)
            list.push(Array.from(spy.signalArguments[i]));
        spy.clear();
        return list;
    }

    function test_levels() {
        Quickshell.screens = [
            {
                name: "eDP-1"
            },
            {
                name: "DP-1"
            }
        ];
        Osd.visible;
        const reader = Stand.process("brightness.py read");
        verify(reader.running);
        const watcher = Stand.process("brightness.py watch");
        watcher.say(level(50));
        reader.answer([monitor("eDP-1", "backlight", 40), monitor("DP-1", "ddc", 70)]);
        // The sample is newer than the read, and the first reading is no change.
        compare(percents(), [50, 70]);
        compare(changes(), []);
        compare(Brightness.primary.name, "eDP-1");
        compare(Brightness.otherNames, ["DP-1"]);

        // The keys: one segment at their lowest level, all of them at 100%.
        watcher.say(level(100));
        watcher.say(level(1));
        compare(changes(), [["eDP-1", 100, 16], ["eDP-1", 1, 1]]);
        compare([Osd.kind, Osd.percent, Osd.filled, Osd.iconName, Osd.targetScreen.name], ["brightness", 1, 1, "sun", "eDP-1"]);
        watcher.say(level(1));
        compare(changes(), []);

        // A read finds the external monitor moved with its own buttons: no curve, so no segments of its own.
        Brightness.refresh();
        reader.answer([monitor("eDP-1", "backlight", 90), monitor("DP-1", "ddc", 20)]);
        compare(changes(), [["DP-1", 20, -1]]);
        compare(percents(), [1, 20]);
        compare(Osd.filled, 3);

        // What the user asks for shows at once and stays over samples until it is written and read.
        Brightness.setBrightness(Brightness.monitors[0], 130);
        compare(Brightness.displayPercent(Brightness.monitors[0]), 100);
        compare(changes(), [["eDP-1", 100, 16]]);
        const writer = Stand.process("brightness.py set");
        compare(writer.command[4], "100");
        watcher.say(level(60));
        compare(Brightness.displayPercent(Brightness.monitors[0]), 100);
        compare(changes(), []);
        writer.answer({});
        tryVerify(() => reader.running, 1000);
        reader.answer([monitor("eDP-1", "backlight", 60), monitor("DP-1", "ddc", 20)]);
        compare(Brightness.displayPercent(Brightness.monitors[0]), 60);
    }

    function test_osd() {
        Osd.show("volume", 0, false, "DP-1");
        compare([Osd.filled, Osd.iconName], [0, "volume-muted"]);
        Osd.show("volume", 1, false, "DP-1");
        compare([Osd.filled, Osd.iconName], [1, "volume-low"]);
        Osd.show("volume", 140, false, "DP-1");
        compare([Osd.filled, Osd.iconName], [16, "volume-high"]);
        Osd.show("volume", 60, true, "DP-1");
        compare([Osd.filled, Osd.iconName], [0, "volume-muted"]);
        Osd.show("microphone", 60, true, "DP-1");
        compare(Osd.iconName, "microphone-muted");
    }
}

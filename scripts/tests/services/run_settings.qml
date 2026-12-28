import QtQuick
import QtTest
import StandIns
import "../services"
import ".."

// What Settings writes for Hyprland.
TestCase {
    name: "HyprSettings"
    function saved() {
        return Config.user.hyprland;
    }
    function test_1_onlyWhatWasChangedIsKept() {
        HyprSettings.setKeyboard(" it ", "");
        compare(saved(), {
            keyboard: {
                layout: "it",
                variant: ""
            }
        });
        HyprSettings.setPointer("speed", 0.5, 0);
        HyprSettings.setPointer("natural", true, false);
        HyprSettings.setPointer("speed", 0, 0);
        HyprSettings.setLanguage("it");
        HyprSettings.setBinds([
            {
                keys: "SUPER + X"
            }
        ]);
        compare([saved().pointer, saved().assistantLanguage, saved().binds.length], [
            {
                natural: true
            }, "it", 1]);
        HyprSettings.setKeyboard("", "nodeadkeys");
        HyprSettings.setLanguage("");
        HyprSettings.setBinds([]);
        HyprSettings.resetPointer();
        compare(saved(), {});
        const renderer = Stand.process("hyprsettings.py render");
        renderer.answer({
            skipped: ["binds.0"]
        });
        compare(HyprSettings.skipped, ["binds.0"]);
        compare(renderer.command[renderer.command.length - 1], "{}");
    }

    function test_2_aMonitorTriedAndRevertedOrKept() {
        const mode = {
            mode: "1920x1080"
        };
        HyprSettings.setMonitor("A", mode);
        HyprSettings.tryMonitor("B", mode);
        HyprSettings.tryMonitor("A", {
            mode: "800x600"
        });
        compare([Object.keys(HyprSettings.monitors), HyprSettings.monitors.A.mode, HyprSettings.trying, HyprSettings.secondsLeft], [["A", "B"], "800x600", true, 15]);
        HyprSettings.revertMonitors();
        compare([saved().monitors, HyprSettings.trying], [
            {
                A: mode
            }, false]);
        HyprSettings.setMonitor("A", null);
        compare(saved(), {});
    }

    function test_3_shellJsonWrittenByHand() {
        for (const value of [null, 5, "x", [1]]) {
            Config.set("hyprland", value, {});
            compare([HyprSettings.layout, HyprSettings.binds.length, Object.keys(HyprSettings.monitors).length], ["", 0, 0]);
        }
        Config.set("hyprland", {
            monitors: [1],
            pointer: "x",
            binds: {}
        }, {});
        compare([HyprSettings.binds.length, Object.keys(HyprSettings.monitors).length, Object.keys(HyprSettings.pointer).length], [0, 0, 0]);
    }

    function test_4_theFields() {
        compare(["it", "us,it", "", "i", "IT", "us,", "us it"].map(text => HyprSettings.validLayout(text)), [true, true, false, false, false, false, false]);
        compare(["", "nodeadkeys", ",intl", "a_b-2", "A", "a b"].map(text => HyprSettings.validVariant(text)), [true, true, true, true, false, false]);
    }

    function test_5_keysTaken() {
        HyprSettings.readActive();
        const bind = (key, changes) => Object.assign({
                submap: "",
                mouse: false,
                modmask: 64,
                key: key,
                description: ""
            }, changes);
        Stand.process("hyprctl binds").answer([bind("Q", {
                description: "Close"
            }), bind("F1"), bind("R", {
                submap: "resize"
            }), bind("mouse:272", {
                mouse: true
            })]);
        compare(HyprSettings.taken, [
            {
                mask: 64,
                key: "q",
                description: "Close"
            },
            {
                mask: 64,
                key: "f1",
                description: "F1"
            }
        ]);
    }
}

import QtQuick
import QtTest
import Quickshell
import Quickshell.Hyprland
import "../services"
import ".."

// A screenshot from the key to the file.
TestCase {
    name: "Capture"
    function init() {
        Quickshell.screens = [
            {
                name: "A"
            },
            {
                name: "B"
            }
        ];
        Hyprland.focusedMonitor = {
            name: "A"
        };
        compare(Capture.shown, false);
    }
    function cleanup() {
        Capture.request("cancel");
        compare([Capture.shown, Capture.ready, Capture.owner], [false, false, ""]);
    }
    function test_waitsForEveryPicture() {
        Hyprland.event("custom", "desktop-capture window");
        compare([Capture.shown, Capture.ready, Capture.mode, Capture.screenName], [true, false, "window", "A"]);
        Capture.setWaiting("A", false);
        compare(Capture.ready, false);
        Capture.setWaiting("B", false);
        compare(Capture.ready, true);
    }
    function test_pictureThatNeverComes() {
        Capture.request("region");
        tryCompare(Capture, "ready", true);
    }
    function test_sameKeyAgain() {
        Capture.request("region");
        Capture.request("region");
        compare(Capture.shown, false);
        // Not while something is chosen.
        Capture.request("region");
        Capture.owner = "A";
        Capture.request("region");
        compare(Capture.shown, true);
    }
    function test_unknown() {
        compare(Capture.request("everything"), false);
        compare(Capture.shown, false);
    }
    function test_fromAMenu() {
        Capture.later("screen");
        compare(Capture.shown, false);
        tryCompare(Capture, "shown", true);
        compare(Capture.mode, "screen");
    }
}

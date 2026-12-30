import QtQuick
import QtTest
import Quickshell
import Quickshell.Hyprland
import "../services"
import ".."

// What a finger from an edge of the touchscreen brings in, as desktop-hypr tells it.
TestCase {
    name: "EdgeSwipes"
    function init() {
        Quickshell.screens = [
            {
                name: "A"
            }
        ];
        Hyprland.focusedMonitor = {
            name: "A"
        };
        ShellState.panel = "";
        Dock.shown = {};
        Dock.requested = {};
        compare([EdgeSwipes.panel, EdgeSwipes.dockScreen], ["", ""]);
    }
    function send(what) {
        Hyprland.event("custom", "desktop-edge " + what);
    }

    function test_aPanelFollowsAndStays() {
        send("controls A start 20");
        compare([EdgeSwipes.panel, ShellState.panel], ["controls", "controls"]);
        EdgeSwipes.distance = 400;
        send("controls A follow 100");
        compare(EdgeSwipes.progress, 0.25);
        send("controls A follow 900");
        compare(EdgeSwipes.progress, 1);
        send("controls A follow 250");
        send("controls A release 0");
        compare([EdgeSwipes.panel, ShellState.panel], ["", "controls"]);
        // Already open: nothing to bring.
        send("controls A start 20");
        send("controls A release -900");
        compare([EdgeSwipes.panel, ShellState.panel], ["", "controls"]);
        // A finger beside it takes it away.
        verify(EdgeSwipes.take("controls"));
        compare(EdgeSwipes.progress, 1);
        EdgeSwipes.follow(300);
        EdgeSwipes.release(-900);
        compare([EdgeSwipes.panel, ShellState.panel], ["", ""]);
        verify(!EdgeSwipes.take("controls"));
    }
    function test_letGoEarlyOrFlickedBack() {
        send("notifications A start 20");
        EdgeSwipes.distance = 400;
        send("notifications A follow 100");
        send("notifications A release 0");
        compare([EdgeSwipes.panel, ShellState.panel], ["", ""]);
        // What still comes after it ended opens nothing.
        send("notifications A follow 300");
        send("notifications A release 900");
        compare([EdgeSwipes.panel, ShellState.panel], ["", ""]);
    }
    function test_anotherPanelTakesOver() {
        send("notifications A start 20");
        ShellState.panel = "calendar";
        compare(EdgeSwipes.panel, "");
        send("notifications A release -900");
        compare(ShellState.panel, "calendar");
    }
    function test_theDock() {
        send("dock A start 16");
        send("dock A follow 70");
        compare([EdgeSwipes.dockScreen, EdgeSwipes.dockTravel, EdgeSwipes.dockHeld, Dock.requested.A], ["A", 70, true, undefined]);
        send("dock A release 0");
        compare([EdgeSwipes.dockScreen, EdgeSwipes.dockHeld, Dock.requested.A, Dock.touchScreen], ["", false, true, "A"]);
        Dock.requested = {};
        // Flicked back, and passed on to the overview.
        for (const end of ["release -900", "leave"]) {
            send("dock A start 16");
            send("dock A follow 90");
            send("dock A " + end);
            compare([EdgeSwipes.dockScreen, Dock.requested.A], ["", undefined]);
        }
        // Up already.
        Dock.shown = {
            A: true
        };
        send("dock A start 16");
        compare(EdgeSwipes.dockScreen, "");
    }
    function test_announcedOverAFullscreenWindow() {
        send("top A announce");
        compare([EdgeSwipes.announced, EdgeSwipes.announcedScreen, ShellState.panel], ["top", "A", ""]);
        send("controls A start 20");
        compare(EdgeSwipes.announced, "");
        send("controls A release -900");
    }
}

import QtQuick
import QtTest
import Quickshell
import Quickshell.Hyprland
import "../services"
import ".."

// The overview as a gesture and a key drive it.
TestCase {
    name: "Overview"
    function init() {
        Quickshell.screens = [
            {
                name: "A"
            }
        ];
        Hyprland.focusedMonitor = {
            name: "A"
        };
        Hyprland.dispatched = [];
        ShellState.panel = "";
        // Made at its first use, as the shell does when it starts.
        compare(Overview.shown, false);
    }
    function cleanup() {
        Overview.request("close");
        compare(Overview.shown, false);
    }
    // The windows have their pictures.
    function painted() {
        Overview.setWaiting("A", false);
    }

    function test_nothingMovesWithoutThePictures() {
        ShellState.panel = "calendar";
        verify(Overview.request("toggle", ""));
        compare([Overview.shown, Overview.ready, Overview.progress, ShellState.panel], [true, false, 0, ""]);
        Overview.setWaiting("A", true);
        compare(Overview.ready, false);
        painted();
        compare([Overview.ready, Overview.progress], [true, 1]);
        Overview.request("toggle", "");
        compare([Overview.shown, Overview.progress], [false, 0]);
    }
    function test_picturesThatNeverCome() {
        Overview.request("open", "");
        tryCompare(Overview, "progress", 1);
    }
    function test_heldByTheFingers() {
        const send = what => Hyprland.event("custom", "desktop-overview " + what);
        send("follow 0.3");
        compare([Overview.shown, Overview.progress], [true, 0]);
        painted();
        tryCompare(Overview, "progress", 0.3);
        send("follow 1.7");
        compare(Overview.progress, 1);
        send("follow 0");
        compare([Overview.shown, Overview.progress], [true, 0]);
        send("follow 0.6");
        send("release 0");
        compare([Overview.open, Overview.progress], [true, 1]);
        // From where it is: down takes it away, and a flick decides before the middle.
        send("follow -0.2");
        compare(Overview.progress, 0.8);
        send("release -3");
        compare([Overview.shown, Overview.progress], [false, 0]);
        // Let go before the pictures, and a release that follows nothing.
        send("follow 0.1");
        send("release 3");
        compare([Overview.open, Overview.progress], [true, 0]);
        painted();
        compare(Overview.progress, 1);
        send("release -3");
        compare(Overview.open, true);
    }
    function test_refused() {
        compare([Overview.request("follow", ""), Overview.request("release", "x"), Overview.request("spin", "")], [false, false, false]);
        compare(Overview.shown, false);
    }
    function test_pickFocusesOnceItIsGone() {
        Overview.request("open", "");
        painted();
        Overview.pick("0xabc");
        compare(Hyprland.dispatched.length, 1);
        verify(Hyprland.dispatched[0].includes("alter_zorder"));
        tryVerify(() => Hyprland.dispatched.length === 2);
        verify(Hyprland.dispatched[1].includes("focus({ window = \"address:0xabc\""));
    }
    function test_typingOpensTheLauncher() {
        Overview.request("open", "");
        painted();
        let more = "";
        const take = text => more += text;
        ShellState.launcherTyped.connect(take);
        Overview.type("c");
        compare([ShellState.panel, ShellState.recall("launcher/text", ""), Overview.shown], ["launcher", "c", false]);
        Overview.type("a");
        compare(more, "a");
        ShellState.launcherTyped.disconnect(take);
    }
}

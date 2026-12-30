import QtQuick
import QtTest
import StandIns
import Quickshell
import Quickshell.Hyprland
import "../services"
import ".."

// The apps of the dock, their pins and what a click does.
TestCase {
    name: "Dock"
    property var activated: []
    property var home: ({
            id: 1,
            name: "1"
        })
    property var other: ({
            id: 2,
            name: "2"
        })
    function window(title, appId, changes) {
        return Object.assign({
            title: title,
            workspace: home,
            activated: false,
            urgent: false,
            address: title,
            wayland: {
                appId: appId,
                activate: () => activated.push(title)
            }
        }, changes);
    }
    function show(windows) {
        Hyprland.toplevels.values = windows;
    }
    function keys() {
        return Dock.items.map(item => item.key + (item.separatorBefore ? "|" : ""));
    }
    function item(key) {
        return Dock.items.find(item => item.key === key);
    }
    function clicked(key) {
        activated = [];
        Dock.activate(item(key));
        return activated.join();
    }
    function initTestCase() {
        DesktopEntries.applications.values = [
            {
                id: "files"
            },
            {
                id: "zen-browser",
                startupClass: "zen"
            },
            {
                id: "mail"
            },
            {
                id: "desktop-ai"
            },
            {
                id: "file-dialog",
                noDisplay: true
            }
        ];
        Hyprland.focusedMonitor = {
            name: "A",
            activeWorkspace: home
        };
    }

    function test_1_pinsThenRunningApps() {
        show([window("page", "zen"), window("term", "kitty"), window("console", "desktop-ai"), window("page 2", "zen"), window("none", "")]);
        compare(keys(), ["files", "zen-browser|", "kitty"]);
        compare(item("zen-browser").toplevels.map(t => t.title), ["page", "page 2"]);
        compare([item("files").running, item("kitty").running, item("kitty").pinned], [false, true, false]);
        Dock.pin("zen-browser");
        Dock.pin("zen-browser");
        Dock.pin("not-installed");
        Dock.pin("mail");
        compare(Dock.pinned, ["files", "zen-browser", "not-installed", "mail"]);
        compare(keys(), ["files", "zen-browser", "mail", "kitty|"]);
    }

    function test_2_movingPins() {
        const writes = Stand.file("dock.json").writes;
        Dock.movePin("kitty", 0);
        Dock.movePin("mail", 2);
        compare(Stand.file("dock.json").writes, writes);
        Dock.movePin("mail", 0);
        compare(Dock.pinned, ["mail", "files", "zen-browser", "not-installed"]);
        Dock.movePin("mail", 9);
        compare(Dock.pinned, ["files", "zen-browser", "mail", "not-installed"]);
        Dock.unpin("not-installed");
        compare(Dock.pinned, ["files", "zen-browser", "mail"]);
    }

    function test_3_aClick() {
        const minimized = {
            workspace: {
                name: "special:minimized"
            }
        };
        const elsewhere = {
            workspace: other
        };
        show([window("a", "zen", elsewhere), window("b", "zen")]);
        compare(clicked("zen-browser"), "b");
        show([window("a", "zen", minimized), window("b", "zen", elsewhere)]);
        compare(clicked("zen-browser"), "b");
        compare(item("zen-browser").minimized, false);
        // On the focused app the next window, around.
        show([window("a", "zen"), window("b", "zen"), window("c", "zen", {
                activated: true
            })]);
        compare(clicked("zen-browser"), "a");
        verify(item("zen-browser").active);
        show([window("a", "zen", minimized)]);
        compare(item("zen-browser").minimized, true);
        compare(clicked("zen-browser"), "");
        compare(Stand.took('desktop_window_restore("a")'), 1);
        clicked("files");
        compare(Stand.took("launch files"), 1);
    }

    function test_4_theStateOfEachMonitor() {
        Quickshell.screens = [
            {
                name: "A"
            },
            {
                name: "B"
            }
        ];
        verify(!Dock.request("jump"));
        verify(Dock.request("show"));
        compare([Dock.requested.A, Dock.keyboardScreen], [true, "A"]);
        Dock.endKeyboard("A", true);
        compare([Dock.requested.A, Dock.keyboardScreen], [false, ""]);
        Dock.release("A");
        compare(Object.keys(Dock.requested), []);
        Dock.request("touch");
        Dock.release("A");
        compare([Dock.requested.A, Dock.touchScreen], [true, "A"]);
        // An app that asks for attention raises the dock of its monitor.
        show([window("a", "zen", {
                urgent: true,
                monitor: {
                    name: "B"
                }
            })]);
        verify(Dock.peeks.B > Date.now());
        Dock.setShown("B", true);
        Quickshell.screens = [
            {
                name: "B"
            }
        ];
        compare([Object.keys(Dock.requested).length, Dock.touchScreen, Dock.shown.B], [0, "", true]);
        verify(Dock.peeks.B > 0);
    }

    function test_5_recentApps() {
        const file = Stand.file("dock.json");
        file.load({
            pinned: ["files"],
            recent: []
        });
        show([window("page", "zen"), window("m", "mail")]);
        wait(0);
        // Closed one after the other: the last first, and none twice.
        show([window("m", "mail")]);
        wait(0);
        compare(keys(), ["files", "mail|", "zen-browser"]);
        show([]);
        wait(0);
        compare(keys(), ["files", "mail|", "zen-browser"]);
        compare([item("mail").recent, item("mail").running], [true, false]);
        show([window("page", "zen")]);
        wait(0);
        compare(keys(), ["files", "zen-browser|", "mail"]);
        // The dialog of another program is not an app.
        show([window("page", "zen"), window("Open", "file-dialog")]);
        wait(0);
        show([window("page", "zen")]);
        wait(0);
        compare(keys(), ["files", "zen-browser|", "mail"]);
        // A pinned app does not become a recent one when it closes.
        Dock.pin("zen-browser");
        show([]);
        wait(0);
        compare(keys(), ["files", "zen-browser", "mail|"]);
        Dock.forget("mail");
        compare(keys(), ["files", "zen-browser"]);
        Dock.unpin("zen-browser");
        compare(keys(), ["files", "zen-browser|"]);
        Config.dockRecents = false;
        compare(keys(), ["files"]);
        Config.dockRecents = true;
    }

    function test_6_folderAndTrash() {
        Dock.forget("zen-browser");
        DockPlaces.shown = [
            {
                kind: "folder",
                name: "Downloads",
                icons: []
            },
            {
                kind: "trash",
                name: "Trash",
                icons: []
            }
        ];
        show([window("m", "mail")]);
        wait(0);
        compare(keys(), ["files", "mail|", "place:folder|", "place:trash"]);
        compare(Dock.labelOf(item("place:trash")), "Trash");
        Dock.activate(item("place:folder"));
        compare(Dock.folderScreen, "A");
        Dock.closeFolder("A");
        compare(Dock.folderScreen, "");
        clicked("place:trash");
        compare(Stand.took("open the trash"), 1);
        DockPlaces.shown = [];
    }

    function test_7_resizing() {
        Dock.resize(48, 5.4);
        compare(Dock.iconSize, 53);
        Dock.resize(48, 90);
        compare(Dock.iconSize, 64);
        Dock.endResize(false);
        compare([Dock.iconSize, Config.user.dockIconSize], [48, undefined]);
        // On a step of the setting.
        Dock.resize(48, -5);
        Dock.endResize(true);
        compare(Config.user.dockIconSize, 44);
    }
}

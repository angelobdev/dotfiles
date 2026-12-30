pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import ".."
import "../SettingsSchema.js" as Schema
import "DockItems.js" as DockItems

Singleton {
    id: root
    // Per-screen state keyed by monitor name; objects are replaced so bindings notice.
    property var requested: ({})
    property var peeks: ({})
    property var shown: ({})
    property var previousUrgent: []
    // Monitor whose context menu is open; the dock stays up underneath it.
    property string menuScreen: ""
    // Monitor whose dock holds the keyboard after Super+D.
    property string keyboardScreen: ""
    // Monitor whose dock was raised by touch (the assist button in tablet mode): no keyboard surface, which
    // would cover a dock that the docked on-screen keyboard has pushed up; it stays while it is used and
    // goes after 6 s untouched or once an app is opened.
    property string touchScreen: ""
    // Monitor whose folder is open as a fan (dock/DockFan.qml).
    property string folderScreen: ""
    // While the last separator is dragged the icons take this size; it is saved at the end.
    property bool resizing: false
    property int draftSize: 0
    readonly property int iconSize: resizing ? draftSize : Config.dockIconSize
    readonly property var sizeOption: Schema.options.find(option => option.key === "dockIconSize")
    // Desktop-entry IDs from the state file; Config.dockPinned until the user first changes them.
    // A loaded JsonAdapter list is not a JS array (Array.isArray is false), so copy it into one.
    readonly property var pinned: pinState.pinned ? Array.from(pinState.pinned).filter(id => typeof id === "string") : Config.dockPinned
    readonly property string stateFile: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/desktop-shell/dock.json"
    // Desktop-entry IDs of the apps closed last that were not pinned (Config.dockRecents).
    readonly property var recents: Config.dockRecents && pinState.recent ? Array.from(pinState.recent).filter(id => typeof id === "string") : []
    // Pinned apps, then the others that run, then the recent ones, then the folder and the trash (DockItems.js).
    readonly property var items: {
        DesktopEntries.applications.values; // Re-resolve once desktop entries finish loading.
        return DockItems.items(pinned, Hyprland.toplevels.values, hiddenApps, id => DesktopEntries.byId(id), appId => DesktopEntries.heuristicLookup(appId), recents, DockPlaces.shown);
    }
    // Not the entries that menus leave out, such as the file dialog of the portal.
    readonly property var openKeys: items.filter(item => item.running && !item.pinned && item.entry && !item.entry.noDisplay).map(item => item.key)
    property var previousOpen: []
    readonly property var urgentKeys: items.filter(item => item.urgent).map(item => item.key)
    function isPinned(id) {
        return pinned.includes(id);
    }
    function savePins(ids) {
        pinState.pinned = ids;
        pinFile.writeAdapter();
    }
    function pin(id) {
        if (id && !isPinned(id))
            savePins(pinned.concat([id]));
    }
    function unpin(id) {
        if (isPinned(id))
            savePins(pinned.filter(p => p !== id));
    }
    function saveRecents(ids) {
        pinState.recent = ids;
        pinFile.writeAdapter();
    }
    function forget(id) {
        saveRecents(recents.filter(recent => recent !== id));
    }
    // What the dock calls an item.
    function labelOf(item) {
        return item.place?.name || item.entry?.name || item.appId;
    }
    // The size the last separator was dragged to, by change pixels from size.
    function resize(size, change) {
        draftSize = Math.max(sizeOption.min, Math.min(sizeOption.max, Math.round(size + change)));
        resizing = true;
    }
    function endResize(save) {
        if (resizing && save)
            Config.set("dockIconSize", Schema.snap(sizeOption, draftSize), sizeOption.fallback);
        resizing = false;
    }
    function movePin(id, slot) {
        const next = DockItems.movedPin(pinned, items.filter(i => i.pinned).map(i => i.key), id, slot);
        if (next)
            savePins(next);
    }
    // The assistant console has its own icon in the bar (services/Agent.qml): neither its pin nor its
    // window shows in the dock.
    readonly property var hiddenApps: ["desktop-ai"]
    function appIdOf(toplevel) {
        return DockItems.appIdOf(toplevel);
    }
    function focusedName() {
        return Hyprland.focusedMonitor?.name ?? "";
    }
    // show/hide/toggle on the focused monitor. true forces the dock up, false keeps it down even on an
    // empty workspace; either lasts until the pointer has visited the dock or an item is activated.
    function request(action) {
        const name = focusedName();
        if (name === "" || !["show", "hide", "toggle", "touch"].includes(action))
            return false;
        const visible = action === "show" || (action === "toggle" || action === "touch") && !shown[name];
        requested = DockItems.assigned(requested, name, visible);
        keyboardScreen = visible && action !== "touch" ? name : "";
        touchScreen = visible && action === "touch" ? name : "";
        if (touchScreen !== "")
            touchTimer.restart();
        if (!visible)
            peeks = DockItems.assigned(peeks, name, undefined);
        return true;
    }
    // Brought up by a finger from the bottom edge (services/EdgeSwipes.qml), as by the assist button.
    function raise(name) {
        keyboardScreen = "";
        touchScreen = name;
        requested = DockItems.assigned(requested, name, true);
        touchTimer.restart();
    }
    // Leaving keyboard mode: Esc keeps the dock down like "hide", an outside click returns it to normal.
    function endKeyboard(name, hide) {
        if (keyboardScreen === name)
            keyboardScreen = "";
        requested = DockItems.assigned(requested, name, hide ? false : undefined);
    }
    // The fan has closed: the dock goes unless the pointer is on it.
    function closeFolder(name) {
        if (folderScreen === name)
            folderScreen = "";
        requested = DockItems.assigned(requested, name, undefined);
        if (touchScreen === name)
            touchScreen = "";
    }
    function release(name) {
        // A finger leaves the dock after every tap; a touch request ends by itself instead.
        if (touchScreen === name)
            return;
        requested = DockItems.assigned(requested, name, undefined);
    }
    function touched() {
        if (touchScreen !== "")
            touchTimer.restart();
    }
    function peek(name, duration) {
        if (name === "")
            return;
        peeks = DockItems.assigned(peeks, name, Date.now() + duration);
        peekClock.restart();
    }
    function setShown(name, value) {
        if (!!shown[name] !== value)
            shown = DockItems.assigned(shown, name, value ? true : undefined);
    }
    function activate(item) {
        // The fan takes the dock over, which stays up below it.
        if (item.place?.kind === "folder") {
            folderScreen = focusedName();
            keyboardScreen = "";
            return;
        }
        requested = ({});
        keyboardScreen = "";
        touchScreen = "";
        if (item.place) {
            DockPlaces.openTrash();
            return;
        }
        if (!item.running) {
            Apps.launch(item.entry);
            return;
        }
        focusWindow(DockItems.target(item.toplevels, Hyprland.focusedMonitor?.activeWorkspace));
    }
    function isMinimized(toplevel) {
        return DockItems.isMinimized(toplevel);
    }
    // The focused window without an address. Hyprland addresses come with or without 0x: Lua takes both.
    function minimize(address) {
        Quickshell.execDetached(["hyprctl", "eval", "if desktop_window_minimize then desktop_window_minimize(" + (address ? JSON.stringify(address) : "") + ") end"]);
    }
    // A minimized window goes back to its workspace first; the others are activated where they are.
    function focusWindow(toplevel) {
        if (!toplevel)
            return;
        if (isMinimized(toplevel))
            Quickshell.execDetached(["hyprctl", "eval", "if desktop_window_restore then desktop_window_restore(" + JSON.stringify(toplevel.address) + ") end"]);
        else if (toplevel.wayland)
            toplevel.wayland.activate();
        else if (toplevel.workspace)
            Hyprland.dispatch("hl.dsp.focus({ workspace = " + toplevel.workspace.id + " })");
    }
    function launchNew(item) {
        if (item.place?.kind === "folder")
            DockPlaces.openFolder();
        else if (item.place)
            DockPlaces.openTrash();
        else if (item.entry)
            Apps.launch(item.entry);
    }
    function launchIndex(index) {
        const item = items[index - 1];
        if (!item)
            return false;
        activate(item);
        peek(focusedName(), 1000);
        return true;
    }
    onUrgentKeysChanged: {
        for (const key of urgentKeys) {
            if (previousUrgent.includes(key))
                continue;
            const item = items.find(i => i.key === key);
            const window = item?.toplevels.find(t => t.urgent);
            peek(window?.monitor?.name ?? focusedName(), 3000);
        }
        previousUrgent = urgentKeys;
    }
    // Written only for an app that has closed: a pin added to an open one takes it out of the list too.
    // Later, as the list of items is still being made when this changes.
    onOpenKeysChanged: Qt.callLater(noteClosed)
    function noteClosed() {
        const next = DockItems.closed(recents, previousOpen.filter(id => !isPinned(id)), openKeys);
        if (Config.dockRecents && next !== recents)
            saveRecents(next);
        previousOpen = openKeys;
    }
    // Missing or unreadable state leaves pinState.pinned null, so the Config default applies.
    FileView {
        id: pinFile
        path: root.stateFile
        // Read at once: a write before the first read would save the defaults over the saved values.
        blockLoading: true
        watchChanges: true
        atomicWrites: true
        printErrors: false
        onFileChanged: reload()
        adapter: JsonAdapter {
            id: pinState
            property var pinned: null
            property var recent: null
        }
    }
    // A monitor that goes away takes its state with it: a menu or keyboard left on it would block Super + D on
    // every other screen, and a monitor that comes back with the same name would start with its dock forced up.
    Connections {
        target: Quickshell
        function onScreensChanged() {
            const names = Quickshell.screens.map(screen => screen.name);
            if (root.menuScreen !== "" && !names.includes(root.menuScreen))
                root.menuScreen = "";
            if (root.folderScreen !== "" && !names.includes(root.folderScreen))
                root.folderScreen = "";
            if (root.keyboardScreen !== "" && !names.includes(root.keyboardScreen))
                root.keyboardScreen = "";
            if (root.touchScreen !== "" && !names.includes(root.touchScreen))
                root.touchScreen = "";
            root.requested = DockItems.kept(root.requested, names);
            root.peeks = DockItems.kept(root.peeks, names);
            root.shown = DockItems.kept(root.shown, names);
        }
    }
    Timer {
        id: touchTimer
        interval: 6000
        onTriggered: {
            if (root.touchScreen === "")
                return;
            root.requested = DockItems.assigned(root.requested, root.touchScreen, undefined);
            root.touchScreen = "";
        }
    }
    Timer {
        id: peekClock
        interval: 100
        repeat: true
        onTriggered: {
            const now = Date.now();
            const remaining = {};
            for (const name in root.peeks) {
                if (root.peeks[name] > now)
                    remaining[name] = root.peeks[name];
            }
            if (Object.keys(remaining).length !== Object.keys(root.peeks).length)
                root.peeks = remaining;
            if (Object.keys(remaining).length === 0)
                stop();
        }
    }
}

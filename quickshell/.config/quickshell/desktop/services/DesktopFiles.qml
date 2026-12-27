pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import ".."
import "../components/FileUrl.js" as FileUrl
import "DesktopGrid.js" as Grid

// The files on the desktop and the cells their icons were dragged to (components/DesktopIcons.qml), the same on every
// monitor. desktop_files.py lists the Desktop folder as it changes and does what the icons ask.
Singleton {
    id: root
    readonly property bool enabled: Config.desktopIcons
    // { path, file, name, icons, image, folder, shortcut }, by name.
    property var files: []
    // File name -> [column, row], kept in desktop-icons.json in the shell state.
    property var positions: ({})
    readonly property string helper: Quickshell.env("HOME") + "/.local/libexec/desktop/desktop_files.py"

    function run(args) {
        Quickshell.execDetached(["python3", helper].concat(args));
    }
    function open(paths) {
        for (const path of paths)
            run(["open", path]);
    }
    function trash(paths) {
        run(["trash"].concat(paths));
    }
    function moveInto(folder, paths) {
        run(["move", folder].concat(paths));
    }
    // The new name keeps the cell of the old one.
    function rename(item, name) {
        if (name === "" || name === item.file)
            return;
        if (positions[item.file] && !files.some(other => other.file === name)) {
            const next = Object.assign({}, positions);
            next[name] = next[item.file];
            save(next);
        }
        run(["rename", item.path, name]);
    }
    function reveal(paths) {
        const uris = paths.map(path => FileUrl.of(path));
        Quickshell.execDetached(["busctl", "--user", "call", "org.freedesktop.FileManager1", "/org/freedesktop/FileManager1", "org.freedesktop.FileManager1", "ShowItems", "ass", String(uris.length)].concat(uris, [""]));
    }
    function save(next) {
        positions = next;
        file.setText(JSON.stringify(next));
    }
    // Back in order of name.
    function arrange() {
        save({});
    }
    Watcher {
        name: "desktop_files.py"
        // Ends with the shell, even a killed one (setpriv: the kernel signals it).
        command: ["setpriv", "--pdeathsig", "TERM", "--", "python3", root.helper, "watch"]
        wanted: root.enabled
        stdout: SplitParser {
            onRead: line => {
                try {
                    root.files = JSON.parse(line);
                } catch (error) {
                    console.warn("desktop_files.py:", error);
                }
            }
        }
    }
    // Only the shell writes this file; a missing or broken one is an empty arrangement.
    FileView {
        id: file
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/desktop-shell/desktop-icons.json"
        blockLoading: true
        atomicWrites: true
        printErrors: false
        onLoaded: root.positions = Grid.parse(text())
    }
}

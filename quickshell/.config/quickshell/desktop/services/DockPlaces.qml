pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import ".."
import "../components/FileUrl.js" as FileUrl

// The folder and the trash at the end of the dock (dock_places.py): what is in them, and what their icons and menus do.
Singleton {
    id: root
    readonly property bool wanted: Config.dockEnabled && (Config.dockFolder || Config.dockTrash)
    // Config.dockFolderPath as it is: empty is the Downloads folder.
    readonly property string chosen: Config.dockFolderPath
    // { path, name, icons, found, count, files }: files are those of DesktopFiles.qml, the last to arrive first.
    property var folder: ({
            path: "",
            name: "",
            icons: ["folder"],
            found: true,
            count: 0,
            files: []
        })
    // How many items are in the trash; null where there is no trash (no GVfs).
    property var trashed: 0
    readonly property string helper: Quickshell.env("HOME") + "/.local/libexec/desktop/dock_places.py"
    // The places the dock shows, in order (DockItems.js).
    readonly property var shown: {
        const places = [];
        if (Config.dockFolder && folder.path !== "")
            places.push({
                kind: "folder",
                name: folder.name,
                icons: folder.icons
            });
        if (Config.dockTrash && trashed !== null)
            places.push({
                kind: "trash",
                name: I18n.tr("dock.trash.title"),
                icons: [trashed > 0 ? "user-trash-full" : "user-trash"]
            });
        return places;
    }
    function openFolder() {
        Quickshell.execDetached(["gio", "open", folder.path]);
    }
    function openTrash() {
        Quickshell.execDetached(["gio", "open", "trash:///"]);
    }
    function emptyTrash() {
        Quickshell.execDetached(["gio", "trash", "--empty"]);
    }
    // Files dropped on the trash, as file:// URLs.
    function discard(urls) {
        const paths = urls.map(url => FileUrl.path(url)).filter(path => path !== "");
        if (paths.length > 0)
            Quickshell.execDetached(["python3", helper, "trash"].concat(paths));
        return paths.length > 0;
    }
    // The dialog is a window, which an open panel would cover; Settings comes back once it is answered.
    function choose() {
        if (chooser.running)
            return;
        chooser.fromSettings = ShellState.panel === "settings";
        if (ShellState.panel !== "")
            ShellState.close();
        chooser.running = true;
    }
    Process {
        id: chooser
        property bool fromSettings: false
        command: ["python3", root.helper, "choose", root.chosen]
        stdout: StdioCollector {
            onStreamFinished: {
                const path = text.replace(/\n$/, "");
                if (path !== "")
                    Config.set("dockFolderPath", path, "");
            }
        }
        onExited: if (fromSettings)
            ShellState.openSection("settings", "desktop")
    }
    // One for the folder that is set: another one starts it again.
    Variants {
        model: root.wanted ? [root.chosen] : []
        Watcher {
            required property string modelData
            name: "dock_places.py"
            // Ends with the shell, even a killed one (setpriv: the kernel signals it).
            command: ["setpriv", "--pdeathsig", "TERM", "--", "python3", root.helper, "watch", modelData]
            stdout: SplitParser {
                onRead: line => {
                    try {
                        const read = JSON.parse(line);
                        root.folder = read.folder;
                        root.trashed = read.trash;
                    } catch (error) {
                        console.warn("dock_places.py:", error);
                    }
                }
            }
        }
    }
}

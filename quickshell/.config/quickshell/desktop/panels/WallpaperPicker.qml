import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import ".."
import "../components"
import "../services"
import "../components/FileUrl.js" as FileUrl

Overlay {
    id: root
    panelName: "wallpaper"
    dialog: true
    busy: operation.running
    property url selectedUrl: ShellState.recall("wallpaper/selectedUrl", "")
    onSelectedUrlChanged: ShellState.remember("wallpaper/selectedUrl", selectedUrl)
    property string selectedPath: ShellState.recall("wallpaper/selectedPath", "")
    onSelectedPathChanged: ShellState.remember("wallpaper/selectedPath", selectedPath)
    property string failure: ""
    readonly property string collection: Quickshell.env("HOME") + "/.local/share/wallpapers"
    // First opening: the folder of the current wallpaper when it is known, else the wallpapers collection.
    // Later openings of the same shell session bring back the folder last browsed.
    function startFolder() {
        const current = DynamicTheme.wallpaper;
        const slash = current.lastIndexOf("/");
        return FileUrl.of(current.startsWith("/") && slash > 0 ? current.slice(0, slash) : collection);
    }
    function navigate(url) {
        folder.folder = url;
        selectedUrl = "";
        selectedPath = "";
        failure = "";
        files.currentIndex = -1;
    }
    function openEntry(index) {
        if (index < 0 || index >= folder.count)
            return;
        if (folder.isFolder(index))
            navigate(folder.get(index, "fileUrl"));
        else {
            selectedUrl = folder.get(index, "fileUrl");
            selectedPath = folder.get(index, "filePath");
        }
    }
    function apply(reset) {
        if (operation.running || (!reset && !selectedPath))
            return;
        failure = "";
        operation.command = [Quickshell.env("HOME") + "/.local/bin/desktop-wallpaper", reset ? "--reset" : selectedPath];
        operation.running = true;
    }
    onOpened: {
        failure = "";
        files.forceActiveFocus();
    }
    FolderListModel {
        id: folder
        folder: ShellState.recall("wallpaper/folder", root.startFolder())
        onFolderChanged: ShellState.remember("wallpaper/folder", folder)
        nameFilters: ["*.png", "*.jpg", "*.jpeg", "*.webp", "*.jxl", "*.avif", "*.bmp", "*.tif", "*.tiff"]
        caseSensitive: false
        showDirsFirst: true
        showDotAndDotDot: false
        showHidden: false
        showOnlyReadable: true
        // A recreated picker brings back its selection: the row is highlighted again, so Enter opens it.
        onStatusChanged: if (status === FolderListModel.Ready && root.selectedUrl.toString() !== "" && files.currentIndex < 0)
            files.currentIndex = indexOf(root.selectedUrl)
    }
    Process {
        id: operation
        stderr: StdioCollector {
            id: errors
        }
        onExited: (code, status) => {
            if (code === 0) {
                if (ShellState.panel === root.panelName)
                    ShellState.close();
            } else
                root.failure = errors.text.trim() || I18n.tr("wallpaper.errors.setFailed");
        }
    }
    SolidCard {
        id: card
        title: I18n.tr("wallpaper.title")
        anchors.centerIn: parent
        width: Math.min(Theme.dialogWide, parent.width - 48)
        height: Math.min(650, parent.height - 96)
        ColumnLayout {
            anchors.fill: parent
            spacing: 12
            RowLayout {
                ActionButton {
                    outlined: true
                    text: "↑"
                    tooltip: I18n.tr("wallpaper.parentFolder")
                    Accessible.name: I18n.tr("wallpaper.parentFolder")
                    enabled: !operation.running
                    onClicked: root.navigate(folder.parentFolder)
                }
                ActionButton {
                    outlined: true
                    text: I18n.tr("wallpaper.home")
                    enabled: !operation.running
                    onClicked: root.navigate(FileUrl.of(Quickshell.env("HOME")))
                }
                ActionButton {
                    outlined: true
                    text: I18n.tr("wallpaper.collection")
                    enabled: !operation.running
                    onClicked: root.navigate(FileUrl.of(root.collection))
                }
                InputField {
                    id: path
                    Layout.fillWidth: true
                    text: decodeURIComponent(folder.folder.toString().replace(/^file:\/\//, ""))
                    placeholderText: I18n.tr("wallpaper.folderPlaceholder")
                    enabled: !operation.running
                    onAccepted: root.navigate(FileUrl.of(text.startsWith("~/") ? Quickshell.env("HOME") + text.slice(1) : text.startsWith("/") ? text : Quickshell.env("HOME") + "/" + text))
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 16
                ListCard {
                    Layout.preferredWidth: 320
                    Layout.fillHeight: true
                    ListView {
                        id: files
                        anchors.fill: parent
                        clip: true
                        spacing: 3
                        model: folder
                        enabled: !operation.running
                        Keys.onReturnPressed: root.openEntry(currentIndex)
                        Keys.onEnterPressed: root.openEntry(currentIndex)
                        Keys.onPressed: event => {
                            if (event.key === Qt.Key_Backspace) {
                                root.navigate(folder.parentFolder);
                                event.accepted = true;
                            }
                        }
                        delegate: ActionButton {
                            required property string fileName
                            required property string filePath
                            required property url fileUrl
                            required property bool fileIsDir
                            required property int index
                            width: files.width
                            implicitHeight: Theme.hit(40)
                            text: fileName
                            iconName: fileIsDir ? "folder" : "image"
                            alignLeft: true
                            highlighted: files.currentIndex === index
                            tone: "cursor"
                            onClicked: {
                                // Focus first: opening a folder rebuilds the list and destroys this delegate.
                                files.currentIndex = index;
                                files.forceActiveFocus();
                                root.openEntry(index);
                            }
                        }
                        ScrollBar.vertical: ScrollBar {}
                        Text {
                            anchors.centerIn: parent
                            visible: folder.count === 0
                            text: I18n.tr("wallpaper.empty")
                            color: Theme.muted
                            font.pixelSize: Theme.textSize(12)
                        }
                    }
                }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    color: Theme.panelCard
                    radius: Theme.curve(16)
                    clip: true
                    Image {
                        id: preview
                        anchors {
                            fill: parent
                            margins: 10
                        }
                        source: root.selectedUrl
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        sourceSize: Qt.size(1000, 700)
                    }
                    Text {
                        anchors.centerIn: parent
                        width: parent.width - 32
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        text: root.selectedPath ? (preview.status === Image.Error ? I18n.tr("wallpaper.previewUnavailable") : "") : I18n.tr("wallpaper.previewHint")
                        color: Theme.muted
                    }
                }
            }
            Text {
                Layout.fillWidth: true
                text: root.selectedPath
                elide: Text.ElideMiddle
                color: Theme.muted
                textFormat: Text.PlainText
                font.pixelSize: Theme.textSize(12)
            }
            Text {
                visible: root.failure !== ""
                Layout.fillWidth: true
                text: root.failure
                wrapMode: Text.Wrap
                color: Theme.dangerText
                textFormat: Text.PlainText
            }
            RowLayout {
                ActionButton {
                    outlined: true
                    text: I18n.tr("wallpaper.restoreDefault")
                    enabled: !operation.running
                    onClicked: root.apply(true)
                }
                Item {
                    Layout.fillWidth: true
                }
                ActionButton {
                    text: operation.running ? I18n.tr("wallpaper.applying") : I18n.tr("wallpaper.apply")
                    highlighted: true
                    enabled: !!root.selectedPath && !operation.running
                    onClicked: root.apply(false)
                }
            }
        }
    }
}

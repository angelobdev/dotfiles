import QtQuick
import QtQuick.Layouts
import Quickshell
import "../.."
import "../../components"
import "../../services"

// A row of the list of the launcher: an app, a command or a row of a category (services/Commands.qml), a calculation,
// a file or an entry of the clipboard.
ActionButton {
    id: row
    required property var modelData
    required property int index
    // The keyboard is on this row.
    property bool current: false
    // Second line of a file found by its content: the text around the match, else its folder.
    property string detail: ""
    signal launched
    signal menuRequested(point position)
    signal deleted
    // The search field keeps the keyboard after a click.
    focusPolicy: Qt.NoFocus
    readonly property var copied: modelData.kind === "clip" ? modelData.clip : null
    readonly property string thumbnail: copied?.image ? Clipboard.thumbnails[copied.id] ?? "" : ""
    implicitHeight: Theme.hit(detail !== "" || copied?.image ? 54 : 40)
    // An app (its desktop entry) or a command (services/Commands.qml).
    readonly property var entry: modelData.kind === "app" ? modelData.entry : null
    readonly property var command: modelData.kind === "command" ? modelData.entry : null
    readonly property string switchState: command ? Commands.switchState(command) : ""
    readonly property bool opens: !!command && Commands.opens(command)
    readonly property bool marked: switchState !== "" || opens || !!command?.current || !!entry && Dock.isPinned(entry.id)
    // What a row shows on its right: where a command is, why it is off, what Alt replaced, or Apps
    // beside an app found from the first level.
    readonly property string note: command && !Commands.enabled(command) && command.reason ? I18n.tr(command.reason) : modelData.note ?? ""
    // The keys of its bind, as Hints shows them.
    readonly property var keys: command ? Commands.keysOf(command) : []
    rightPadding: 24 + trail.width
    enabled: !command || Commands.enabled(command)
    iconName: command ? (command.icon ?? "") : copied && thumbnail === "" ? (copied.image ? "image" : "clipboard") : ""
    iconSource: command ? "" : copied ? thumbnail : modelData.kind === "calc" ? Quickshell.iconPath("accessories-calculator", "application-x-executable") : modelData.kind === "file" ? Quickshell.iconPath(fileIcon(modelData.path), "text-x-generic") : Quickshell.iconPath(entry.icon, "application-x-executable")
    iconSize: copied?.image ? 36 : command || copied ? 20 : 24
    alignLeft: true
    textElide: command || copied ? Text.ElideRight : Text.ElideMiddle
    text: command ? Commands.label(command) : copied ? Clipboard.label(copied) : modelData.kind === "calc" ? "= " + modelData.text : modelData.kind === "file" ? (detail !== "" ? modelData.path.split("/").pop() : modelData.path.replace(Quickshell.env("HOME"), "~")) : entry.name + (entry.runInTerminal ? I18n.tr("launcher.terminalSuffix") : "")
    tooltip: modelData.kind === "calc" ? I18n.tr("launcher.copyResult") : modelData.kind === "file" ? I18n.tr("launcher.openFile") : ""
    highlighted: current
    tone: "cursor"
    highlightBackground: false
    onClicked: launched()
    // A long press (touch) opens the pin menu like a right click; Button then skips the click.
    onPressAndHold: if (row.entry)
        row.menuRequested(Qt.point(row.width / 2, row.height / 2))
    TapHandler {
        acceptedButtons: Qt.RightButton
        onTapped: point => {
            if (row.entry)
                row.menuRequested(point.position);
        }
    }
    // The icon of a file by its extension; the mime database is not read for a list that changes at every key.
    function fileIcon(path) {
        const name = path.split("/").pop();
        const extension = name.includes(".") ? name.split(".").pop().toLowerCase() : "";
        for (const [icon, extensions] of [["application-pdf", "pdf"], ["image-x-generic", "png jpg jpeg webp gif svg avif heic bmp tiff"], ["audio-x-generic", "mp3 flac ogg opus m4a wav"], ["video-x-generic", "mp4 mkv webm mov avi"], ["package-x-generic", "zip tar gz xz zst 7z rar rpm deb"], ["x-office-document", "odt doc docx rtf"], ["x-office-spreadsheet", "ods xls xlsx csv"], ["x-office-presentation", "odp ppt pptx"], ["text-x-script", "sh py js ts lua qml c h cpp rs go java kt css html"]])
            if (extensions.split(" ").includes(extension))
                return icon;
        return modelData.folder ? "folder" : "text-x-generic";
    }
    // Two lines take the place of the one of the button.
    Component.onCompleted: {
        contentItem.opacity = Qt.binding(() => detail !== "" ? 0 : 1);
        if (copied?.image)
            Clipboard.requestThumbnail(copied.id);
    }
    RowLayout {
        visible: row.detail !== ""
        anchors {
            fill: parent
            leftMargin: 12
            rightMargin: 14
        }
        spacing: 12
        Image {
            Layout.preferredWidth: 28
            Layout.preferredHeight: 28
            source: row.detail !== "" ? row.iconSource : ""
            sourceSize: Qt.size(56, 56)
            fillMode: Image.PreserveAspectFit
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            Text {
                Layout.fillWidth: true
                text: row.text
                textFormat: Text.PlainText
                elide: Text.ElideMiddle
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: Theme.textSize(13)
            }
            Text {
                Layout.fillWidth: true
                text: row.detail
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: Theme.muted
                font.family: Theme.font
                font.pixelSize: Theme.textSize(11)
            }
        }
    }
    // On the right, in a row: the note, the keys of the bind of a command, then its mark: the
    // switch of a command (drawn: the row is what is pressed), the arrow of a category, the dot of the
    // chosen row, the pin of a pinned app.
    Row {
        id: trail
        anchors {
            right: parent.right
            rightMargin: 14
            verticalCenter: parent.verticalCenter
        }
        spacing: 8
        // An entry of the clipboard can be deleted: on the row selected or under the pointer, always by touch.
        PanelIconButton {
            readonly property bool offered: Tablet.active || row.current || row.hovered || hovered
            visible: row.copied !== null
            anchors.verticalCenter: parent.verticalCenter
            focusPolicy: Qt.NoFocus
            iconName: "trash"
            iconSize: 18
            implicitHeight: Theme.hit(32)
            tooltip: I18n.tr("clipboard.deleteItem")
            opacity: offered ? 1 : 0
            enabled: offered
            onClicked: row.deleted()
        }
        Text {
            id: noteText
            anchors.verticalCenter: parent.verticalCenter
            visible: text !== ""
            width: Math.min(implicitWidth, row.width * 0.3)
            text: row.note
            elide: Text.ElideLeft
            color: Theme.muted
            font.family: Theme.font
            font.pixelSize: Theme.textSize(12)
        }
        Row {
            anchors.verticalCenter: parent.verticalCenter
            visible: row.keys.length > 0
            spacing: 3
            Repeater {
                model: row.keys
                Rectangle {
                    id: keycap
                    required property string modelData
                    width: Math.max(height, capText.implicitWidth + 10)
                    height: capText.implicitHeight + 4
                    radius: Theme.corner(4)
                    color: "transparent"
                    border.width: 1
                    border.color: Theme.stroke
                    Text {
                        id: capText
                        anchors.centerIn: parent
                        text: keycap.modelData
                        textFormat: Text.PlainText
                        color: Theme.muted
                        font.family: Theme.font
                        font.pixelSize: Theme.textSize(11)
                    }
                }
            }
        }
        Item {
            anchors.verticalCenter: parent.verticalCenter
            visible: row.marked
            width: 34
            height: 20
            Rectangle {
                anchors.right: parent.right
                visible: row.switchState !== ""
                width: 34
                height: 20
                radius: Theme.corner(10)
                color: row.switchState === "on" ? Theme.active : Theme.track
                Rectangle {
                    x: row.switchState === "on" ? parent.width - width - 3 : 3
                    anchors.verticalCenter: parent.verticalCenter
                    width: 14
                    height: 14
                    radius: Theme.corner(7)
                    color: row.switchState === "on" ? Theme.accent : Theme.muted
                }
            }
            Icon {
                anchors {
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                }
                width: 16
                height: 16
                visible: row.opens
                name: "chevron-right"
                color: row.highlighted ? Theme.text : Theme.muted
            }
            Rectangle {
                anchors {
                    right: parent.right
                    rightMargin: 4
                    verticalCenter: parent.verticalCenter
                }
                visible: !!row.command?.current
                width: 8
                height: 8
                radius: 4
                color: Theme.accent
            }
            // Only pinned apps carry a mark; the hint below says how to pin.
            Icon {
                anchors {
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                }
                width: 16
                height: 16
                visible: !!row.entry && Dock.isPinned(row.entry.id)
                name: "pin"
                color: row.highlighted ? Theme.accentText : Theme.muted
            }
        }
    }
}

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import ".."
import "../components"
import "../services"

Overlay {
    id: root
    panelName: "clipboard"
    dialog: true
    property bool confirmClear: false
    // Esc cancels the question to clear the history before it closes the panel (components/Overlay.qml).
    function goBack() {
        if (!confirmClear)
            return false;
        confirmClear = false;
        return true;
    }
    readonly property var shown: Clipboard.matching(search.text)
    // With an image on screen, text rows leave its thumbnail room, so every label starts at one edge.
    readonly property bool images: shown.some(e => e.image)
    onOpened: {
        confirmClear = false;
        search.clear();
        Clipboard.refresh();
        // In tablet mode the search field waits for a tap: focused, it would open the keyboard just to browse.
        if (!Tablet.active)
            search.forceActiveFocus();
    }
    SolidCard {
        id: card
        search: SearchInput {
            id: search
            anchors.fill: parent
            placeholderText: I18n.tr("clipboard.searchPlaceholder")
            onTextChanged: clips.currentIndex = 0
            Keys.onDownPressed: clips.currentIndex = Math.min(clips.count - 1, clips.currentIndex + 1)
            Keys.onUpPressed: clips.currentIndex = Math.max(0, clips.currentIndex - 1)
            onAccepted: if (root.shown[clips.currentIndex])
                Clipboard.act("copy", root.shown[clips.currentIndex].id)
        }
        title: I18n.tr("clipboard.title")
        actions: [
            HeaderButton {
                iconName: Clipboard.paused ? "play" : "pause"
                tooltip: Clipboard.paused ? I18n.tr("clipboard.resume") : I18n.tr("clipboard.pause")
                enabled: Config.clipboardEnabled
                onClicked: Clipboard.paused = !Clipboard.paused
            },
            HeaderButton {
                iconName: "trash"
                tooltip: I18n.tr("clipboard.clearHistory")
                enabled: !Clipboard.busy && Clipboard.entries.length > 0
                onClicked: root.confirmClear = !root.confirmClear
            }
        ]
        anchors.centerIn: parent
        width: Math.min(Theme.dialogMedium, parent.width - 32)
        height: Math.min(560, parent.height - Theme.panelClearance)
        ColumnLayout {
            anchors.fill: parent
            spacing: 12
            RowLayout {
                visible: root.confirmClear
                Layout.fillWidth: true
                Text {
                    text: I18n.tr("clipboard.confirmClear")
                    color: Theme.text
                    Layout.fillWidth: true
                }
                ActionButton {
                    text: I18n.tr("common.delete")
                    destructive: true
                    onClicked: {
                        Clipboard.act("clear");
                        root.confirmClear = false;
                    }
                }
                ActionButton {
                    outlined: true
                    text: I18n.tr("common.cancel")
                    onClicked: root.confirmClear = false
                }
            }
            ListCard {
                Layout.fillWidth: true
                Layout.fillHeight: true
                ListView {
                    id: clips
                    anchors.fill: parent
                    clip: true
                    spacing: 4
                    // Keyed by entry: a new clip or a deleted one keeps the list where it is.
                    model: ScriptModel {
                        values: root.shown
                        objectProp: "id"
                    }
                    delegate: RowLayout {
                        required property var modelData
                        required property int index
                        width: clips.width
                        // The delete icon shows on the selected or hovered row only (always in tablet mode); its slot stays.
                        readonly property bool showDelete: Tablet.active || clips.currentIndex === index || rowHover.hovered || trash.hovered
                        HoverHandler {
                            id: rowHover
                        }
                        ActionButton {
                            readonly property string thumbnail: modelData.image ? Clipboard.thumbnails[modelData.id] ?? "" : ""
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            implicitHeight: 46
                            text: Clipboard.label(modelData)
                            iconName: thumbnail !== "" ? "" : modelData.image ? "image" : "clipboard"
                            iconSource: thumbnail
                            iconSize: modelData.image ? 32 : 20
                            leftPadding: root.images && !modelData.image ? 24 : 12
                            alignLeft: true
                            highlighted: clips.currentIndex === index
                            tone: "cursor"
                            enabled: !Clipboard.busy
                            onClicked: Clipboard.act("copy", modelData.id)
                            Component.onCompleted: if (modelData.image)
                                Clipboard.requestThumbnail(modelData.id)
                        }
                        PanelIconButton {
                            id: trash
                            iconName: "trash"
                            tooltip: I18n.tr("clipboard.deleteItem")
                            opacity: showDelete ? 1 : 0
                            enabled: showDelete && !Clipboard.busy
                            onClicked: Clipboard.act("delete", modelData.id)
                        }
                    }
                    ScrollBar.vertical: ScrollBar {}
                    Text {
                        anchors.centerIn: parent
                        visible: clips.count === 0
                        text: I18n.tr("clipboard.empty")
                        color: Theme.muted
                    }
                }
            }
            // What went wrong or why nothing is collected, in place of the keys.
            Text {
                visible: text !== ""
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: Clipboard.error || (!Config.clipboardEnabled ? I18n.tr("clipboard.disabled") : Clipboard.paused ? I18n.tr("clipboard.paused") : "")
                color: Clipboard.error ? Theme.dangerText : Theme.muted
                font.pixelSize: Theme.textSize(12)
                textFormat: Text.PlainText
            }
            KeyHints {
                visible: !Clipboard.error && Config.clipboardEnabled && !Clipboard.paused
                hints: I18n.tr("clipboard.navigationHint")
                note: I18n.tr("clipboard.historyNote")
            }
        }
    }
}

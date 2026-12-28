import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

// A context menu built from plain entries: { kind: "item" | "heading" | "separator", text, icon, glyph,
// checked, destructive, enabled, keepOpen, action, hint, submenu }. icon is an image (a tray icon); glyph names a
// shell icon (assets/icons), drawn in the colour of the text; hint is a muted text on the right (a shortcut);
// submenu draws an arrow on the right, and → triggers such an entry as Enter does. Hover and arrow keys share one
// selection, Enter triggers it; ← and → on others are told to the menu's owner (sideways).
Rectangle {
    id: root
    property var entries: []
    property int menuWidth: 252
    signal triggered(var entry)
    // ← (-1), or → (1) on an entry without a submenu: a menu bar moves to the next menu.
    signal sideways(int direction)
    signal dismissed
    // The arrow keys moved the selection last, not the pointer: it takes the ring of the focused buttons (ActionButton).
    property bool byKeyboard: false
    function selectable(index) {
        const entry = entries[index];
        return !!entry && (entry.kind ?? "item") === "item" && entry.enabled !== false;
    }
    function step(direction) {
        for (let i = 1; i <= entries.length; i++) {
            const index = (list.currentIndex + direction * i + entries.length * 2) % entries.length;
            if (selectable(index)) {
                list.currentIndex = index;
                byKeyboard = true;
                return;
            }
        }
    }
    function trigger(index) {
        if (!selectable(index))
            return;
        const entry = entries[index];
        if (entry.action)
            entry.action();
        triggered(entry);
    }
    // A menu with a checkable item reserves the leading column on every item, so the labels line up.
    readonly property bool hasCheck: entries.some(entry => entry.checked !== undefined)
    Accessible.role: Accessible.PopupMenu
    implicitWidth: menuWidth
    implicitHeight: list.contentHeight + 12
    radius: Theme.radius
    color: Theme.background
    border.width: Theme.frameWidth
    border.color: Theme.frameActive
    GlassEdge {}
    // Entries rebuild whenever a window retitles; the selection stays unless it no longer exists, and is
    // cleared each time the menu opens.
    onEntriesChanged: if (list.currentIndex >= entries.length)
        list.currentIndex = -1
    onVisibleChanged: if (visible)
        list.currentIndex = -1
    Keys.onUpPressed: step(-1)
    Keys.onDownPressed: step(1)
    Keys.onTabPressed: step(1)
    Keys.onBacktabPressed: step(-1)
    Keys.onReturnPressed: trigger(list.currentIndex)
    Keys.onEnterPressed: trigger(list.currentIndex)
    Keys.onSpacePressed: trigger(list.currentIndex)
    Keys.onEscapePressed: dismissed()
    Keys.onRightPressed: {
        if (entries[list.currentIndex]?.submenu && selectable(list.currentIndex))
            trigger(list.currentIndex);
        else
            sideways(1);
    }
    Keys.onLeftPressed: sideways(-1)
    // Presses on headings, separators and padding stay inside the menu.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
    }
    ListView {
        id: list
        anchors {
            fill: parent
            margins: 6
        }
        interactive: false
        currentIndex: -1
        // Rows keyed by position: entries rebuilt with new text (a window retitled, one opened) update the rows in
        // place instead of recreating them, which lost a press in progress and the hover.
        model: ScriptModel {
            values: root.entries.map((entry, index) => Object.assign({
                    row: String(index)
                }, entry))
            objectProp: "row"
        }
        delegate: Item {
            id: row
            required property var modelData
            required property int index
            readonly property string kind: modelData.kind ?? "item"
            readonly property bool current: list.currentIndex === index
            width: list.width
            height: kind === "separator" ? 9 : kind === "heading" ? Theme.hit(28) : Theme.hit(32)
            opacity: modelData.enabled === false ? 0.4 : 1
            Accessible.role: kind === "separator" ? Accessible.Separator : kind === "heading" ? Accessible.StaticText : Accessible.MenuItem
            Accessible.name: modelData.text ?? ""
            Accessible.checkable: modelData.checked !== undefined
            Accessible.checked: modelData.checked === true
            Accessible.onPressAction: root.trigger(index)
            Rectangle {
                anchors.centerIn: parent
                visible: row.kind === "separator"
                width: parent.width - 12
                height: 1
                color: Theme.stroke
            }
            Rectangle {
                anchors.fill: parent
                visible: row.kind === "item"
                radius: Theme.corner(7)
                color: mouse.pressed ? Theme.track : row.current ? Theme.raised : "transparent"
                border.width: row.current && root.byKeyboard ? 2 : 0
                border.color: Theme.text
            }
            RowLayout {
                anchors {
                    fill: parent
                    leftMargin: 10
                    rightMargin: 10
                }
                visible: row.kind !== "separator"
                spacing: 8
                Item {
                    Layout.preferredWidth: 16
                    Layout.preferredHeight: 16
                    visible: row.kind === "item" && (root.hasCheck || row.modelData.checked !== undefined || !!row.modelData.icon || !!row.modelData.glyph)
                    Icon {
                        anchors.fill: parent
                        visible: row.modelData.checked === undefined && !!row.modelData.glyph
                        name: row.modelData.glyph ?? ""
                        color: row.modelData.destructive ? Theme.danger : Theme.text
                    }
                    Image {
                        anchors.fill: parent
                        visible: row.modelData.checked === undefined && !row.modelData.glyph
                        source: row.modelData.icon ?? ""
                        sourceSize: Qt.size(32, 32)
                        fillMode: Image.PreserveAspectFit
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: row.modelData.checked !== undefined
                        text: row.modelData.checked ? "●" : ""
                        color: Theme.text
                        font.pixelSize: Theme.textSize(9)
                    }
                }
                Text {
                    Layout.fillWidth: true
                    text: row.modelData.text ?? ""
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: row.kind === "heading" ? Theme.muted : row.modelData.destructive ? Theme.dangerText : Theme.text
                    font.family: Theme.font
                    font.pixelSize: Theme.textSize(row.kind === "heading" ? 12 : 13)
                    font.weight: row.kind === "heading" ? Font.DemiBold : Font.Normal
                }
                Text {
                    visible: row.kind === "item" && !!row.modelData.hint
                    text: row.modelData.hint ?? ""
                    textFormat: Text.PlainText
                    color: Theme.muted
                    font.family: Theme.font
                    font.pixelSize: Theme.textSize(11)
                }
                Icon {
                    Layout.preferredWidth: 14
                    Layout.preferredHeight: 14
                    visible: row.kind === "item" && !!row.modelData.submenu
                    name: "chevron-right"
                    color: Theme.muted
                }
            }
            MouseArea {
                id: mouse
                anchors.fill: parent
                enabled: row.kind === "item" && row.modelData.enabled !== false
                hoverEnabled: true
                onContainsMouseChanged: if (containsMouse) {
                    list.currentIndex = row.index;
                    root.byKeyboard = false;
                }
                onClicked: root.trigger(row.index)
            }
        }
    }
}

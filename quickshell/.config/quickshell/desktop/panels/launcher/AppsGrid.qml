import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import "../.."
import "../../components"
import "../../services"
import "../../services/LauncherGrid.js" as Grid

// The Applications view of the launcher: a row of categories, the apps used most lately, a line and every app by
// name. The keyboard stays in the search field (panels/Launcher.qml), which calls move, turn and entry.
ColumnLayout {
    id: root
    // The apps to list, in order, and the ones to suggest above them ([] while searching).
    property var entries: []
    property var suggested: []
    property bool searching: false
    property string category: ""
    property int index: 0
    readonly property var labels: ({
            "": I18n.tr("launcher.categories.all"),
            "office": I18n.tr("launcher.categories.office"),
            "internet": I18n.tr("launcher.categories.internet"),
            "development": I18n.tr("launcher.categories.development"),
            "graphics": I18n.tr("launcher.categories.graphics"),
            "multimedia": I18n.tr("launcher.categories.multimedia"),
            "games": I18n.tr("launcher.categories.games"),
            "education": I18n.tr("launcher.categories.education"),
            "utilities": I18n.tr("launcher.categories.utilities"),
            "system": I18n.tr("launcher.categories.system")
        })
    readonly property var categories: Grid.used(entries)
    readonly property var listed: entries.filter(entry => Grid.belongs(entry, category))
    readonly property int columns: Math.max(3, Math.floor(list.width / Theme.hit(106)))
    readonly property var grid: Grid.rows(category === "" && !searching ? suggested.slice(0, columns) : [], listed, columns)
    // The height that shows every row.
    readonly property real wanted: (chips.visible ? chips.height + spacing : 0) + Math.max(Theme.hit(112), grid.reduce((sum, row) => sum + heightOf(row), 0))
    signal launched(var entry)
    signal menuRequested(var entry, Item item, point position)
    spacing: 12
    onGridChanged: index = Math.min(index, Math.max(0, Grid.move(grid, 0, 100000, 0)))
    onCategoriesChanged: if (category !== "" && !categories.includes(category))
        category = ""
    onCategoryChanged: reset()
    function heightOf(row) {
        return row.first < 0 ? 17 : Theme.hit(112);
    }
    function entry() {
        return Grid.at(grid, index);
    }
    function reset() {
        index = 0;
        list.positionViewAtBeginning();
    }
    function move(across, down) {
        index = Grid.move(grid, index, across, down);
        const row = Grid.rowOf(grid, index);
        if (row === 0)
            list.positionViewAtBeginning();
        else if (row > 0)
            list.positionViewAtIndex(row, ListView.Contain);
    }
    // The next category, or the one before.
    function turn(step) {
        const names = [""].concat(categories);
        category = names[(names.indexOf(category) + step + names.length) % names.length];
        chips.positionViewAtIndex(names.indexOf(category), ListView.Contain);
    }
    ListView {
        id: chips
        Layout.fillWidth: true
        Layout.preferredHeight: Theme.hit(32)
        visible: root.categories.length > 1
        orientation: ListView.Horizontal
        spacing: 6
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: [""].concat(root.categories)
        delegate: ActionButton {
            required property string modelData
            implicitHeight: Theme.hit(32)
            focusPolicy: Qt.NoFocus
            outlined: true
            tone: "state"
            highlighted: root.category === modelData
            text: root.labels[modelData] ?? modelData
            onClicked: root.category = modelData
        }
    }
    ListView {
        id: list
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.grid
        ScrollBar.vertical: ScrollBar {}
        delegate: Item {
            id: row
            required property var modelData
            width: list.width
            height: root.heightOf(modelData)
            Rectangle {
                visible: row.modelData.first < 0
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: 1
                color: Theme.stroke
            }
            Repeater {
                model: row.modelData.entries
                Item {
                    id: cell
                    required property var modelData
                    required property int index
                    readonly property bool current: root.index === row.modelData.first + index
                    readonly property bool pinned: Dock.isPinned(modelData.id)
                    x: index * width
                    width: list.width / root.columns
                    height: row.height
                    Accessible.role: Accessible.Button
                    Accessible.name: modelData.name
                    Accessible.onPressAction: root.launched(modelData)
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 3
                        radius: Theme.corner(14)
                        color: cell.current ? Theme.selection : hover.hovered ? Theme.raised : "transparent"
                        Behavior on color {
                            ColorAnimation {
                                duration: Theme.motionFast
                            }
                        }
                    }
                    Image {
                        id: icon
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: Theme.hit(14)
                        width: Theme.hit(52)
                        height: width
                        asynchronous: true
                        source: Quickshell.iconPath(cell.modelData.icon, "application-x-executable")
                        sourceSize: Qt.size(width * 2, height * 2)
                        fillMode: Image.PreserveAspectFit
                        scale: press.pressed ? 0.94 : 1
                        Behavior on scale {
                            NumberAnimation {
                                duration: Theme.motionFast
                            }
                        }
                    }
                    Icon {
                        anchors {
                            top: parent.top
                            right: parent.right
                            margins: 12
                        }
                        width: 14
                        height: 14
                        visible: cell.pinned
                        name: "pin"
                        color: Theme.muted
                    }
                    Text {
                        anchors {
                            top: icon.bottom
                            topMargin: 8
                            left: parent.left
                            right: parent.right
                            leftMargin: 8
                            rightMargin: 8
                        }
                        text: cell.modelData.name
                        textFormat: Text.PlainText
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: Theme.textSize(12)
                    }
                    HoverHandler {
                        id: hover
                    }
                    TapHandler {
                        id: press
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: root.launched(cell.modelData)
                        // A long press (touch) opens the pin menu like a right click.
                        onLongPressed: {
                            root.index = row.modelData.first + cell.index;
                            root.menuRequested(cell.modelData, cell, Qt.point(cell.width / 2, cell.height / 2));
                        }
                    }
                    TapHandler {
                        acceptedButtons: Qt.RightButton
                        onTapped: point => {
                            root.index = row.modelData.first + cell.index;
                            root.menuRequested(cell.modelData, cell, point.position);
                        }
                    }
                }
            }
        }
        Text {
            anchors.centerIn: parent
            visible: root.grid.length === 0
            text: I18n.tr("launcher.empty")
            color: Theme.muted
            font.family: Theme.font
            font.pixelSize: Theme.textSize(13)
        }
    }
}

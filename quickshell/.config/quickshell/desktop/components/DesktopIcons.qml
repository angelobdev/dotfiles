import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import ".."
import "../services"
import "../services/DesktopGrid.js" as Grid
import "FileUrl.js" as FileUrl

// The icons of the Desktop folder on one empty desktop, as on macOS: from the top right corner down, in cells they can
// be dragged between (services/DesktopFiles.qml). A click selects, Ctrl + click adds, a drag from the empty desktop
// selects what it covers; double click or Enter opens, F2 renames, Delete moves to the trash.
Item {
    id: root
    // A right click or a long press on the empty desktop, and on an icon (those selected with it).
    signal menuRequested(real x, real y)
    signal iconMenuRequested(real x, real y, var items)
    readonly property var files: DesktopFiles.enabled ? DesktopFiles.files : []
    // File names.
    property var selected: []
    property string renaming: ""
    readonly property int cellWidth: Theme.hit(104)
    readonly property int cellHeight: Theme.hit(116)
    readonly property int margin: 12
    // Clear of the bar and of the dock, which shows on an empty workspace.
    readonly property int topEdge: Theme.barReserved + margin
    readonly property int bottomEdge: Config.dockEnabled ? Theme.hit(Config.dockIconSize) + 40 : margin
    readonly property int columns: Math.max(1, Math.floor((width - margin * 2) / cellWidth))
    readonly property int rows: Math.max(1, Math.floor((height - topEdge - bottomEdge) / cellHeight))
    readonly property var cells: Grid.place(files.map(item => item.file), DesktopFiles.positions, columns, rows)
    // The icons being dragged, how far, and the folder they are over.
    property var dragged: []
    property point dragOffset: Qt.point(0, 0)
    property string dropFolder: ""

    function cellX(cell) {
        return width - margin - (cell[0] + 1) * cellWidth;
    }
    function cellY(cell) {
        return topEdge + cell[1] * cellHeight;
    }
    function itemsOf(names) {
        return files.filter(item => names.includes(item.file));
    }
    function fileAt(x, y) {
        const column = Math.floor((width - margin - x) / cellWidth);
        const row = Math.floor((y - topEdge) / cellHeight);
        return files.find(item => cells[item.file]?.[0] === column && cells[item.file]?.[1] === row) ?? null;
    }
    function open(names) {
        DesktopFiles.open(itemsOf(names).map(item => item.path));
        selected = [];
    }
    function rename(name) {
        renaming = itemsOf([name]).some(item => !item.shortcut) ? name : "";
    }
    function drop() {
        const folder = files.find(item => item.file === dropFolder);
        if (folder)
            DesktopFiles.moveInto(folder.path, itemsOf(dragged).map(item => item.path));
        else
            DesktopFiles.save(Grid.move(cells, dragged, -Math.round(dragOffset.x / cellWidth), Math.round(dragOffset.y / cellHeight), columns, rows));
        dragged = [];
        dropFolder = "";
    }
    // Files that went away do not stay selected.
    onFilesChanged: {
        selected = selected.filter(name => files.some(item => item.file === name));
        if (!files.some(item => item.file === renaming))
            renaming = "";
    }
    // The keyboard goes back to the windows.
    Connections {
        target: Hyprland
        function onActiveToplevelChanged() {
            if (Hyprland.activeToplevel) {
                root.selected = [];
                root.renaming = "";
            }
        }
    }
    focus: true
    Keys.onPressed: event => {
        if (renaming !== "")
            return;
        if (event.key === Qt.Key_Escape)
            selected = [];
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
            open(selected);
        else if (event.key === Qt.Key_Delete)
            DesktopFiles.trash(itemsOf(selected).map(item => item.path));
        else if (event.key === Qt.Key_F2 && selected.length === 1)
            rename(selected[0]);
        else if (event.key === Qt.Key_A && event.modifiers & Qt.ControlModifier)
            selected = files.map(item => item.file);
        else
            return;
        event.accepted = true;
    }
    MouseArea {
        id: empty
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        pressAndHoldInterval: 500
        property point origin: Qt.point(0, 0)
        property bool banding: false
        onPressed: mouse => {
            root.selected = [];
            root.renaming = "";
            origin = Qt.point(mouse.x, mouse.y);
        }
        onPositionChanged: mouse => {
            if (!(pressedButtons & Qt.LeftButton) || root.files.length === 0 || !banding && Math.abs(mouse.x - origin.x) + Math.abs(mouse.y - origin.y) < 10)
                return;
            banding = true;
            band.x = Math.min(mouse.x, origin.x);
            band.y = Math.min(mouse.y, origin.y);
            band.width = Math.abs(mouse.x - origin.x);
            band.height = Math.abs(mouse.y - origin.y);
            root.selected = root.files.filter(item => {
                const cell = root.cells[item.file];
                if (!cell)
                    return false;
                const x = root.cellX(cell);
                const y = root.cellY(cell);
                return band.x < x + root.cellWidth && band.x + band.width > x && band.y < y + root.cellHeight && band.y + band.height > y;
            }).map(item => item.file);
        }
        onReleased: banding = false
        onCanceled: banding = false
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton)
                root.menuRequested(mouse.x, mouse.y);
        }
        onPressAndHold: mouse => {
            if (mouse.button === Qt.LeftButton && !banding)
                root.menuRequested(mouse.x, mouse.y);
        }
    }
    Repeater {
        model: ScriptModel {
            values: root.files.filter(item => root.cells[item.file])
            objectProp: "path"
        }
        Item {
            id: icon
            required property var modelData
            readonly property string file: modelData.file
            readonly property var cell: root.cells[file] ?? [0, 0]
            readonly property bool isSelected: root.selected.includes(file)
            readonly property bool isDragged: root.dragged.includes(file)
            readonly property bool isTarget: root.dropFolder === file
            x: root.cellX(cell) + (isDragged ? root.dragOffset.x : 0)
            y: root.cellY(cell) + (isDragged ? root.dragOffset.y : 0)
            z: isDragged ? 1 : 0
            width: root.cellWidth
            height: root.cellHeight
            opacity: isDragged ? 0.8 : 1
            Accessible.role: Accessible.Button
            Accessible.name: modelData.name
            Rectangle {
                anchors.fill: picture
                anchors.margins: -5
                radius: Theme.corner(10)
                visible: icon.isSelected || icon.isTarget
                color: icon.isTarget ? Theme.accent : "#40000000"
                opacity: icon.isTarget ? 0.5 : 1
            }
            Image {
                id: picture
                anchors {
                    top: parent.top
                    topMargin: 6
                    horizontalCenter: parent.horizontalCenter
                }
                width: Theme.hit(60)
                height: width
                asynchronous: true
                fillMode: Image.PreserveAspectFit
                sourceSize: Qt.size(width * 2, height * 2)
                source: {
                    if (icon.modelData.image)
                        return FileUrl.of(icon.modelData.image);
                    for (const name of icon.modelData.icons) {
                        const found = name.startsWith("/") ? FileUrl.of(name) : Quickshell.iconPath(name, true);
                        if (found !== "")
                            return found;
                    }
                    return Quickshell.iconPath("text-x-generic", "application-x-executable");
                }
            }
            // Readable on any wallpaper: white with a shadow, on the accent while selected.
            Rectangle {
                anchors {
                    fill: label
                    leftMargin: (label.width - label.paintedWidth) / 2 - 5
                    rightMargin: anchors.leftMargin
                    topMargin: -1
                    bottomMargin: -1
                }
                visible: icon.isSelected && root.renaming !== icon.file
                radius: Theme.corner(5)
                color: Theme.accent
            }
            Text {
                id: label
                anchors {
                    top: picture.bottom
                    topMargin: 6
                    left: parent.left
                    right: parent.right
                    leftMargin: 6
                    rightMargin: 6
                }
                visible: root.renaming !== icon.file
                text: icon.modelData.name
                textFormat: Text.PlainText
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                color: icon.isSelected ? Theme.accentText : "white"
                font.pixelSize: Theme.textSize(12)
                font.weight: Font.Medium
                layer.enabled: !icon.isSelected
                layer.effect: MultiEffect {
                    shadowEnabled: true
                    shadowColor: "black"
                    shadowOpacity: 0.9
                    shadowBlur: 0.25
                    shadowVerticalOffset: 1
                }
            }
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                pressAndHoldInterval: 500
                property point origin: Qt.point(0, 0)
                // A click on one of several selected icons selects it alone, unless it was the start of a drag.
                property bool alone: false
                // In root coordinates: the icon moves along with the pointer.
                function at(mouse) {
                    return mapToItem(root, mouse.x, mouse.y);
                }
                onPressed: mouse => {
                    root.renaming = "";
                    origin = at(mouse);
                    alone = icon.isSelected && !(mouse.modifiers & Qt.ControlModifier) && mouse.button === Qt.LeftButton;
                    if (mouse.modifiers & Qt.ControlModifier)
                        root.selected = icon.isSelected ? root.selected.filter(name => name !== icon.file) : root.selected.concat(icon.file);
                    else if (!icon.isSelected)
                        root.selected = [icon.file];
                }
                onPositionChanged: mouse => {
                    if (!(pressedButtons & Qt.LeftButton))
                        return;
                    const point = at(mouse);
                    if (!icon.isDragged && Math.abs(point.x - origin.x) + Math.abs(point.y - origin.y) < 10)
                        return;
                    alone = false;
                    if (!icon.isDragged)
                        root.dragged = root.selected.includes(icon.file) ? root.selected : [icon.file];
                    root.dragOffset = Qt.point(point.x - origin.x, point.y - origin.y);
                    const under = root.fileAt(point.x, point.y);
                    root.dropFolder = under?.folder && !root.dragged.includes(under.file) ? under.file : "";
                }
                onReleased: if (icon.isDragged)
                    root.drop()
                onCanceled: {
                    root.dragged = [];
                    root.dropFolder = "";
                }
                onClicked: mouse => {
                    if (mouse.button === Qt.RightButton)
                        menu(mouse);
                    else if (Tablet.active)
                        // One tap opens, as on a tablet.
                        root.open([icon.file]);
                    else if (alone)
                        root.selected = [icon.file];
                }
                onDoubleClicked: mouse => {
                    if (mouse.button === Qt.LeftButton && !Tablet.active)
                        root.open([icon.file]);
                }
                onPressAndHold: mouse => {
                    if (mouse.button === Qt.LeftButton && !icon.isDragged)
                        menu(mouse);
                }
                function menu(mouse) {
                    const point = at(mouse);
                    root.iconMenuRequested(point.x, point.y, root.itemsOf(root.selected));
                }
            }
            Loader {
                active: root.renaming === icon.file
                anchors {
                    top: picture.bottom
                    topMargin: 4
                    left: parent.left
                    right: parent.right
                }
                sourceComponent: Rectangle {
                    implicitHeight: input.implicitHeight + 8
                    radius: Theme.corner(5)
                    color: Theme.background
                    border.width: 1
                    border.color: Theme.accent
                    TextInput {
                        id: input
                        anchors {
                            fill: parent
                            margins: 4
                        }
                        text: icon.file
                        color: Theme.text
                        selectionColor: Theme.accent
                        selectedTextColor: Theme.accentText
                        font.pixelSize: Theme.textSize(12)
                        clip: true
                        Accessible.name: I18n.tr("desktopIcons.rename")
                        // The name without its extension, as in Files.
                        Component.onCompleted: {
                            forceActiveFocus();
                            const dot = icon.modelData.folder ? -1 : text.lastIndexOf(".");
                            select(0, dot > 0 ? dot : text.length);
                        }
                        Keys.onReturnPressed: accept()
                        Keys.onEnterPressed: accept()
                        Keys.onEscapePressed: leave()
                        function accept() {
                            DesktopFiles.rename(icon.modelData, text.trim());
                            leave();
                        }
                        function leave() {
                            root.renaming = "";
                            root.forceActiveFocus();
                        }
                    }
                }
            }
        }
    }
    Rectangle {
        id: band
        visible: empty.banding
        z: 2
        color: "#30ffffff"
        border.width: 1
        border.color: "#80ffffff"
    }
}

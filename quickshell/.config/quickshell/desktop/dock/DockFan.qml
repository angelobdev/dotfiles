import QtQuick
import Quickshell
import ".."
import "../components"
import "../services"
import "DockFanModel.js" as FanModel

// The folder of the dock open as a fan, as on macOS: its last files one above the other, the latest nearest to the dock,
// and the folder itself at the top. A click opens, a right click shows the file in Files; arrow keys, Enter and Esc work.
MenuLayer {
    id: root
    property bool folderOpen: false
    signal finished
    // The middle of the top of the folder icon, on the screen.
    property point origin: Qt.point(0, 0)
    readonly property int iconSize: Theme.hit(48)
    readonly property int step: iconSize + 14
    readonly property var folder: DockPlaces.folder
    readonly property var files: folder.files.slice(0, FanModel.capacity(origin.y - Theme.barReserved - 12, step, 10))
    // The files, then the folder: { file } or { label }.
    readonly property var rows: files.map(file => ({
                key: file.path,
                file: file,
                label: file.name
            })).concat([
        {
            key: "folder",
            label: !folder.found ? I18n.tr("dock.folder.missing") : folder.count > files.length && files.length > 0 ? I18n.plural("dock.folder.more.one", "dock.folder.more.other", folder.count - files.length) : I18n.tr("dock.folder.open")
        }
    ])
    property int current: -1
    // From the dock (0) to its shape (1).
    property real spread: 0
    visible: folderOpen || spread > 0
    // Above the folder icon, anchor.
    function show(anchor) {
        const window = anchor.QsWindow.window;
        const point = anchor.mapToItem(window.contentItem, anchor.width / 2, 0);
        // As in DockMenu.qml: the dock is at the bottom of this screen, above the docked on-screen keyboard.
        origin = Qt.point(point.x, point.y + (screen.height - Keyboard.reservedOn(screen.name) - window.height));
        current = -1;
        folderOpen = true;
        spread = 1;
        keys.forceActiveFocus();
    }
    function hide() {
        folderOpen = false;
        spread = 0;
    }
    Behavior on spread {
        NumberAnimation {
            duration: Theme.motionNormal
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.folderOpen ? Theme.easeOut : Theme.easeIn
        }
    }
    onDismissRequested: finished()
    function move(direction) {
        current = current === -1 ? direction > 0 ? 0 : rows.length - 1 : (current + direction + rows.length) % rows.length;
    }
    function open(row) {
        if (!row)
            return;
        if (row.file)
            DesktopFiles.open([row.file.path]);
        else if (folder.found)
            DockPlaces.openFolder();
        else
            DockPlaces.choose();
        finished();
    }
    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onUpPressed: root.move(1)
        Keys.onDownPressed: root.move(-1)
        Keys.onTabPressed: root.move(1)
        Keys.onBacktabPressed: root.move(-1)
        Keys.onReturnPressed: root.open(root.rows[root.current])
        Keys.onEnterPressed: root.open(root.rows[root.current])
        Keys.onSpacePressed: root.open(root.rows[root.current])
        Keys.onEscapePressed: root.finished()
        Repeater {
            model: ScriptModel {
                values: root.rows
                objectProp: "key"
            }
            // As large as the icon, which it turns around; the name is on its left.
            Item {
                id: row
                required property var modelData
                required property int index
                readonly property var place: FanModel.place(index, root.step, root.width - root.origin.x - root.iconSize / 2 - 16)
                readonly property bool isCurrent: root.current === index
                x: root.origin.x + place.x * root.spread - width / 2
                y: root.origin.y - place.y * root.spread - height / 2
                width: root.iconSize
                height: root.iconSize
                rotation: place.angle * root.spread
                opacity: root.spread
                Accessible.role: Accessible.Button
                Accessible.name: modelData.label
                Accessible.onPressAction: root.open(modelData)
                FilePicture {
                    anchors.fill: parent
                    visible: !!row.modelData.file
                    file: row.modelData.file ?? null
                    scale: row.isCurrent ? 1.12 : 1
                    Behavior on scale {
                        NumberAnimation {
                            duration: Theme.motionFast
                        }
                    }
                }
                Rectangle {
                    anchors.centerIn: parent
                    visible: !row.modelData.file
                    width: Theme.hit(36)
                    height: width
                    radius: width / 2
                    color: row.isCurrent ? Theme.accent : Theme.tooltip
                    border.width: row.isCurrent ? 0 : 1
                    border.color: Theme.stroke
                    Icon {
                        anchors.centerIn: parent
                        width: Theme.hit(18)
                        height: width
                        name: "folder"
                        color: row.isCurrent ? Theme.accentText : Theme.text
                    }
                }
                Rectangle {
                    id: capsule
                    anchors {
                        right: parent.left
                        rightMargin: 10
                        verticalCenter: parent.verticalCenter
                    }
                    width: name.width + 24
                    height: Theme.hit(28)
                    radius: height / 2
                    color: row.isCurrent ? Theme.accent : Theme.tooltip
                    border.width: row.isCurrent ? 0 : 1
                    border.color: Theme.stroke
                    Text {
                        id: name
                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, 280)
                        text: row.modelData.label
                        textFormat: Text.PlainText
                        elide: Text.ElideMiddle
                        color: row.isCurrent ? Theme.accentText : Theme.text
                        font.family: Theme.font
                        font.pixelSize: Theme.textSize(13)
                    }
                }
                MouseArea {
                    anchors {
                        fill: parent
                        leftMargin: -capsule.width - 10
                    }
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onContainsMouseChanged: if (containsMouse)
                        root.current = row.index
                    onClicked: event => {
                        if (event.button === Qt.RightButton && row.modelData.file) {
                            DesktopFiles.reveal([row.modelData.file.path]);
                            root.finished();
                        } else {
                            root.open(row.modelData);
                        }
                    }
                }
            }
        }
    }
}

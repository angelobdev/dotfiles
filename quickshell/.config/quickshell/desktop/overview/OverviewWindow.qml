import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import ".."
import "../bar/WorkspaceModel.js" as WorkspaceModel
import "../components"
import "../components/FileUrl.js" as FileUrl
import "../services"
import "OverviewModel.js" as OverviewModel

// The overview of one monitor (services/Overview.qml). A layer cannot show what is under it, so it draws the desktop
// again: the wallpaper, and the windows, each from where it is on the screen (progress 0) to its place side by side
// (progress 1).
PanelWindow {
    id: root
    // A string notifies only on a change: Quickshell announces the screen again while visible is being set.
    property string screenName: ""
    readonly property var monitor: Hyprland.monitorFor(screen)
    readonly property var workspace: monitor?.activeWorkspace ?? null
    readonly property real progress: Overview.progress
    // The size of the screen, not of the window, which has none until it is mapped: the wallpaper stays decoded
    // between openings (about 20 MB), as reading it takes five times longer than all the rest.
    readonly property size pixels: Qt.size(Math.round(screen.width * (monitor?.scale ?? 1)), Math.round(screen.height * (monitor?.scale ?? 1)))
    // The windows in the overview: not the minimized ones (the dock has them), nor those behind another of their group.
    readonly property var windows: Overview.shown ? Hyprland.toplevels.values.filter(t => t.workspace && t.workspace === workspace && t.wayland && t.lastIpcObject?.at && t.lastIpcObject.hidden !== true) : []
    readonly property var slotted: OverviewModel.arrange(windows.map(frameOf), area, 28)
    readonly property var desktops: WorkspaceModel.fromHyprland(Hyprland, Config.minimumWorkspaces)
    readonly property int newId: WorkspaceModel.newId(desktops, screenName)
    // The room under the strip, with the name of a window below it.
    readonly property rect area: Qt.rect(48, strip.restY + strip.height + 32, width - 96, height - strip.restY - strip.height - 32 - 64)
    property string selected: ""
    property string dragged: ""
    // The desktop a dragged window is over: its id, 0 for none.
    readonly property int dropId: dragged === "" ? 0 : strip.desktopAt(dragPoint)
    property point dragPoint: Qt.point(0, 0)
    function frameOf(toplevel) {
        const state = toplevel.lastIpcObject;
        return {
            key: toplevel.address,
            x: state.at[0] - (monitor?.x ?? 0),
            y: state.at[1] - (monitor?.y ?? 0),
            width: state.size[0],
            height: state.size[1]
        };
    }
    function report() {
        if (!Overview.shown)
            return;
        let done = picture.status !== Image.Loading;
        for (let i = 0; i < tiles.count; ++i)
            done = done && tiles.itemAt(i)?.painted === true;
        Overview.setWaiting(screenName, !done);
    }
    visible: Overview.shown && !Tablet.remaps(screenName)
    onVisibleChanged: {
        selected = "";
        dragged = "";
        Qt.callLater(report);
    }
    onWindowsChanged: Qt.callLater(report)
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "desktop-overview"
    WlrLayershell.keyboardFocus: Overview.screenName === screenName ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Item {
        id: stage
        anchors.fill: parent
        focus: true
        // Nothing until the pictures are there: the desktop shows through, and what replaces it looks the same.
        opacity: Overview.ready ? 1 : 0
        Keys.onPressed: event => {
            const arrow = ({
                    [Qt.Key_Left]: [-1, 0],
                    [Qt.Key_Right]: [1, 0],
                    [Qt.Key_Up]: [0, -1],
                    [Qt.Key_Down]: [0, 1]
                })[event.key];
            const desktop = OverviewModel.desktopOf(event.text);
            if (arrow)
                root.selected = OverviewModel.neighbour(root.slotted, root.selected, arrow[0], arrow[1]);
            else if (event.key === Qt.Key_Escape)
                Overview.request("close");
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                if (root.slotted[root.selected])
                    Overview.pick(root.selected);
                else
                    Overview.request("close");
            } else if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
                return;
            else if (desktop > 0 && ShellState.panel !== "launcher")
                Overview.visit(root.screenName, desktop);
            else if (event.text.trim() !== "" && event.text >= " ")
                Overview.type(event.text);
            else
                return;
            event.accepted = true;
        }

        // The bar is under this surface, and fades into the wallpaper; the rest is replaced at once.
        Item {
            id: backdrop
            anchors.fill: parent
            Item {
                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                }
                height: Theme.barReserved
                clip: true
                opacity: Math.min(1, root.progress * 3)
                Image {
                    width: root.width
                    height: root.height
                    source: picture.source
                    sourceSize: root.pixels
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
            }
            Item {
                anchors {
                    fill: parent
                    topMargin: Theme.barReserved
                }
                clip: true
                Image {
                    id: picture
                    y: -Theme.barReserved
                    width: root.width
                    height: root.height
                    source: DynamicTheme.wallpaper !== "" ? FileUrl.of(DynamicTheme.wallpaper) : ""
                    sourceSize: root.pixels
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    onStatusChanged: root.report()
                }
            }
        }
        // What the glass of the strip is over: it changes, and is drawn again, with the wallpaper only.
        ShaderEffectSource {
            id: glassSource
            sourceItem: glassImage
            sourceRect: Qt.rect(0, 0, root.width, root.height)
            visible: false
        }
        Image {
            id: glassImage
            visible: false
            width: root.width
            height: root.height
            source: picture.source
            sourceSize: root.pixels
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
        // The same darkening for every wallpaper, so the windows stand out.
        Rectangle {
            anchors.fill: parent
            color: "#000000"
            opacity: (Theme.light ? 0.12 : 0.28) * root.progress
        }
        MouseArea {
            anchors.fill: parent
            onClicked: Overview.request("close")
        }
        Text {
            visible: root.windows.length === 0
            x: root.area.x + (root.area.width - width) / 2
            y: root.area.y + (root.area.height - height) / 2
            opacity: root.progress
            text: I18n.tr("overview.empty")
            color: "#ffffff"
            style: Text.Raised
            styleColor: "#80000000"
            font.pixelSize: Theme.textSize(17)
        }
        Repeater {
            id: tiles
            model: ScriptModel {
                values: root.windows
            }
            OverviewTile {
                required property var modelData
                toplevel: modelData
                frame: root.frameOf(modelData)
                slot: root.slotted[modelData.address] ?? null
                progress: root.progress
                selected: root.selected === modelData.address
                dropping: root.dragged === modelData.address && root.dropId !== 0
                onPaintedChanged: root.report()
                onHovered: root.selected = modelData.address
                onPicked: Overview.pick(modelData.address)
                onDragMoved: at => {
                    root.dragged = modelData.address;
                    root.dragPoint = at;
                }
                onDropped: {
                    if (root.dropId !== 0 && root.dropId !== root.workspace?.id)
                        Overview.moveWindow(modelData.address, root.dropId);
                    root.dragged = "";
                }
            }
        }
        DesktopStrip {
            id: strip
            readonly property int restY: 16
            anchors.horizontalCenter: parent.horizontalCenter
            y: OverviewModel.between(-height - 40, restY, root.progress)
            under: glassSource
            screenSize: Qt.size(root.width, root.height)
            maximumWidth: root.width - 48
            origin: Qt.point(monitorX, monitorY)
            readonly property real monitorX: root.monitor?.x ?? 0
            readonly property real monitorY: root.monitor?.y ?? 0
            desktops: Overview.shown ? root.desktops[root.screenName] ?? [] : []
            activeId: root.workspace?.id ?? -1
            newId: root.newId
            dropId: root.dropId
            wallpaper: picture.source
            onVisited: id => Overview.visit(root.screenName, id)
        }
        // The top-left corner closes the overview it opened, once the pointer has left it (bar/Bar.qml).
        Item {
            width: 8
            height: 8
            HoverHandler {
                id: corner
                enabled: !Tablet.active
            }
        }
        // The pointer seen elsewhere, not only "not on the corner", which is also true until it enters the new surface.
        HoverHandler {
            onPointChanged: if (hovered && (point.position.x > 8 || point.position.y > 8)) {
                cornerTimer.armed = true;
                Overview.cornerHeld = false;
            }
        }
        Timer {
            id: cornerTimer
            property bool armed: false
            interval: 220
            running: corner.hovered && armed && Overview.open
            onTriggered: {
                Overview.cornerHeld = true;
                Overview.request("close");
            }
        }
        Connections {
            target: Overview
            function onShownChanged() {
                cornerTimer.armed = false;
            }
        }
    }
}

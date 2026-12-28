import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import ".."
import "../components"
import "../services"
import "CaptureModel.js" as CaptureModel

// The screenshot editor of one monitor (services/Capture.qml): the frozen screen, darker outside what is chosen, with
// the bar of the ways to choose at first and the bar of the tools beside the selection afterwards.
PanelWindow {
    id: root
    property string screenName: ""
    readonly property var monitor: Hyprland.monitorFor(screen)
    readonly property real density: monitor?.scale ?? 1
    readonly property var bounds: ({
            width: width,
            height: height
        })
    readonly property bool mine: Capture.owner === screenName
    // What is chosen: null, or { kind: region | window | screen, x, y, width, height }; a window also has its address,
    // radius and whether the screen does not show all of it.
    property var selection: null
    readonly property bool chosen: selection !== null && !choosing
    // An area is being drawn.
    property bool choosing: false
    property var drawing: CaptureModel.history()
    readonly property var marks: CaptureModel.marks(drawing)
    // The mark being drawn or moved, over the others; lifted is its id among them.
    property var draft: null
    property int lifted: 0
    property int picked: 0
    property int lastId: 0
    readonly property var windows: Capture.shown ? CaptureModel.stacked(Hyprland.toplevels.values.filter(onScreen).map(frameOf)) : []
    property var hot: null
    property bool exporting: false
    property string exportAction: ""

    function onScreen(toplevel) {
        const state = toplevel.lastIpcObject;
        if (!state?.at || state.hidden === true || !toplevel.workspace || toplevel.monitor !== monitor)
            return false;
        return toplevel.workspace === monitor?.activeWorkspace || toplevel.workspace.name === monitor?.lastIpcObject?.specialWorkspace?.name;
    }
    function frameOf(toplevel) {
        const state = toplevel.lastIpcObject;
        // Whole pixels, and only what is on this monitor.
        return Object.assign({
            address: toplevel.address,
            toplevel: toplevel,
            floating: state.floating === true,
            fullscreen: state.fullscreen > 1,
            special: toplevel.workspace.name.startsWith("special:"),
            order: state.focusHistoryID ?? 0
        }, CaptureModel.between(Qt.point(state.at[0] - monitor.x, state.at[1] - monitor.y), Qt.point(state.at[0] - monitor.x + state.size[0], state.at[1] - monitor.y + state.size[1]), bounds, density));
    }
    function choose(value) {
        selection = value;
        choosing = false;
        Capture.owner = value ? screenName : "";
    }
    function chooseWindow(window) {
        choose({
            kind: "window",
            x: window.x,
            y: window.y,
            width: window.width,
            height: window.height,
            radius: window.fullscreen ? 0 : Theme.radius,
            toplevel: window.toplevel,
            covered: CaptureModel.covered(window, windows) || underShell(window)
        });
    }
    // Under a panel of the shell, or near the corner of the notifications.
    function underShell(window) {
        return ShellState.panel !== "" && ShellState.activeScreen === screen || Notices.popups.length > 0 && CaptureModel.intersects(window, {
            x: width - 440,
            y: 0,
            width: 440,
            height: height / 2
        });
    }
    function chooseScreen() {
        choose({
            kind: "screen",
            x: 0,
            y: 0,
            width: width,
            height: height
        });
    }
    function push(list) {
        drawing = CaptureModel.pushed(drawing, list);
    }
    function start(kind, x, y) {
        const mark = {
            id: ++lastId,
            kind: kind,
            color: Capture.color,
            size: Capture.size,
            x1: x,
            y1: y,
            x2: x,
            y2: y
        };
        if (kind === "pen" || kind === "highlighter")
            mark.points = [
                {
                    x: x,
                    y: y
                }
            ];
        if (kind === "number")
            mark.number = CaptureModel.nextNumber(marks);
        return mark;
    }
    function writeAt(x, y) {
        writer.mark = start("text", x, y - CaptureModel.TEXTS[Capture.size] * 0.6);
        writer.text = "";
        writer.forceActiveFocus();
    }
    function endWriting() {
        if (!writer.mark)
            return;
        const mark = Object.assign({}, writer.mark, {
            text: writer.text,
            x2: writer.mark.x1 + writer.contentWidth,
            y2: writer.mark.y1 + writer.contentHeight
        });
        writer.mark = null;
        stage.forceActiveFocus();
        if (!CaptureModel.empty(mark))
            push(marks.concat([mark]));
    }
    function remove() {
        if (picked !== 0)
            push(marks.filter(mark => mark.id !== picked));
        picked = 0;
    }
    function undo() {
        endWriting();
        picked = 0;
        drawing = CaptureModel.undone(drawing);
    }
    function redo() {
        picked = 0;
        drawing = CaptureModel.redone(drawing);
    }
    function finish(action) {
        if (!chosen || exporting)
            return;
        endWriting();
        picked = 0;
        exportAction = action;
        exporting = true;
    }
    function leave() {
        if (writer.mark)
            endWriting();
        else if (picked !== 0)
            picked = 0;
        else if (Capture.tool !== "select" && chosen)
            Capture.tool = "select";
        else
            Capture.close();
    }
    onMineChanged: if (!mine && !choosing)
        selection = null
    visible: Capture.shown
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    // Nothing takes the pointer or the keyboard before the picture is there.
    mask: Capture.ready ? null : nowhere
    Region {
        id: nowhere
    }
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "desktop-capture"
    WlrLayershell.keyboardFocus: Capture.ready && (Capture.owner || Capture.screenName) === screenName ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Connections {
        target: Capture
        function onReadyChanged() {
            if (!Capture.ready)
                return;
            stage.forceActiveFocus();
            if (Capture.mode === "screen" && Capture.screenName === root.screenName)
                root.chooseScreen();
        }
    }

    Item {
        id: stage
        anchors.fill: parent
        focus: true
        opacity: Capture.ready ? 1 : 0
        Keys.onPressed: event => {
            const control = event.modifiers & Qt.ControlModifier;
            const key = event.key;
            const arrow = ({
                    [Qt.Key_Left]: [-1, 0],
                    [Qt.Key_Right]: [1, 0],
                    [Qt.Key_Up]: [0, -1],
                    [Qt.Key_Down]: [0, 1]
                })[key];
            event.accepted = true;
            if (key === Qt.Key_Escape)
                root.leave();
            else if (!root.chosen) {
                if (key === Qt.Key_Tab || key === Qt.Key_Space)
                    Capture.mode = Capture.modes[(Capture.modes.indexOf(Capture.mode) + 1) % Capture.modes.length];
                else if (key === Qt.Key_Return || key === Qt.Key_Enter) {
                    if (Capture.mode === "window" && root.hot)
                        root.chooseWindow(root.hot);
                    else if (Capture.mode === "screen")
                        root.chooseScreen();
                }
            } else if (key === Qt.Key_Return || key === Qt.Key_Enter || control && (key === Qt.Key_C || key === Qt.Key_S))
                root.finish("save");
            else if (control && key === Qt.Key_Z)
                event.modifiers & Qt.ShiftModifier ? root.redo() : root.undo();
            else if (control && key === Qt.Key_Y)
                root.redo();
            else if (key === Qt.Key_Delete || key === Qt.Key_Backspace)
                root.remove();
            else if (arrow) {
                // One pixel of the screen, ten with Shift.
                const step = (event.modifiers & Qt.ShiftModifier ? 10 : 1) / root.density;
                if (root.picked !== 0)
                    root.push(root.marks.map(mark => mark.id === root.picked ? CaptureModel.moved(mark, arrow[0] * step, arrow[1] * step) : mark));
                else if (root.selection.kind === "region")
                    root.selection = Object.assign({}, root.selection, CaptureModel.shifted(root.selection, arrow[0] * step, arrow[1] * step, root.bounds, root.density));
            } else {
                const tool = tools.list.find(tool => tool.key === event.text.toLowerCase());
                if (tool)
                    Capture.tool = tool.name;
            }
        }

        // The picture and what is drawn on it: what the file is cut from.
        Item {
            id: sheet
            anchors.fill: parent
            Item {
                id: frozen
                anchors.fill: parent
                ScreencopyView {
                    id: view
                    anchors.fill: parent
                    captureSource: Capture.shown ? root.screen : null
                    live: false
                    paintCursor: false
                    onHasContentChanged: Capture.setWaiting(root.screenName, !hasContent)
                }
                // A window under others, whole: its own picture over the screen.
                Loader {
                    active: root.selection?.kind === "window" && root.selection.covered
                    x: root.selection?.x ?? 0
                    y: root.selection?.y ?? 0
                    sourceComponent: ClippingRectangle {
                        width: root.selection.width
                        height: root.selection.height
                        radius: root.selection.radius
                        color: Theme.panelBody
                        ScreencopyView {
                            anchors.fill: parent
                            captureSource: root.selection.toplevel.wayland
                            live: false
                        }
                    }
                }
            }
            Repeater {
                model: root.marks.filter(mark => mark.id !== root.lifted)
                Mark {
                    required property var modelData
                    mark: modelData
                    picture: frozen
                }
            }
            Loader {
                anchors.fill: parent
                active: root.draft !== null
                sourceComponent: Mark {
                    mark: root.draft
                    picture: frozen
                }
            }
            TextEdit {
                id: writer
                property var mark: null
                visible: mark !== null
                x: mark?.x1 ?? 0
                y: mark?.y1 ?? 0
                color: mark?.color ?? "white"
                selectionColor: Theme.accent
                font.family: Theme.font
                font.weight: Font.DemiBold
                font.pixelSize: CaptureModel.TEXTS[mark?.size ?? 0]
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Escape || (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & Qt.ShiftModifier)) {
                        root.endWriting();
                        event.accepted = true;
                    }
                }
                Rectangle {
                    anchors {
                        fill: parent
                        margins: -5
                    }
                    z: -1
                    radius: 4
                    color: "transparent"
                    border.width: 1
                    border.color: Theme.accent
                }
            }
        }
        // What the glass of the bars is over.
        ShaderEffectSource {
            id: glassSource
            sourceItem: frozen
            sourceRect: Qt.rect(0, 0, root.width, root.height)
            visible: false
        }

        // Darker around the selection, or everywhere while choosing.
        Item {
            id: shade
            anchors.fill: parent
            readonly property var hole: root.selection ?? (Capture.owner === "" && Capture.mode === "window" ? root.hot : null) ?? (Capture.owner === "" && Capture.mode === "screen" && board.containsMouse ? root.bounds : null)
            readonly property real fromX: hole ? hole.x ?? 0 : 0
            readonly property real fromY: hole ? hole.y ?? 0 : 0
            readonly property real toX: hole ? fromX + hole.width : 0
            readonly property real toY: hole ? fromY + hole.height : 0
            readonly property color tint: "#73000000"
            Rectangle {
                width: parent.width
                height: shade.fromY
                color: shade.tint
            }
            Rectangle {
                y: shade.fromY
                width: shade.fromX
                height: shade.toY - shade.fromY
                color: shade.tint
            }
            Rectangle {
                x: shade.toX
                y: shade.fromY
                width: parent.width - x
                height: shade.toY - shade.fromY
                color: shade.tint
            }
            Rectangle {
                y: shade.toY
                width: parent.width
                height: parent.height - y
                color: shade.tint
            }
            Rectangle {
                visible: shade.hole !== null
                x: shade.fromX - 1
                y: shade.fromY - 1
                width: shade.toX - shade.fromX + 2
                height: shade.toY - shade.fromY + 2
                radius: root.selection?.kind === "window" || shade.hole === root.hot && root.hot !== null ? Theme.radius : 0
                color: "transparent"
                border.width: Capture.owner === "" ? 3 : 1
                border.color: Capture.owner === "" ? Theme.accent : "#e6ffffff"
            }
        }
        // Around the mark that is picked.
        Rectangle {
            readonly property var mark: root.draft && root.lifted === root.picked ? root.draft : root.marks.find(mark => mark.id === root.picked) ?? null
            readonly property var box: mark ? CaptureModel.box(mark) : null
            visible: box !== null && root.picked !== 0
            x: (box?.x ?? 0) - 7
            y: (box?.y ?? 0) - 7
            width: (box?.width ?? 0) + 14
            height: (box?.height ?? 0) + 14
            radius: 5
            color: "transparent"
            border.width: 1.5
            border.color: Theme.accent
        }
        Repeater {
            model: root.chosen && root.selection.kind === "region" ? CaptureModel.handles(root.selection) : []
            Rectangle {
                required property var modelData
                x: modelData.x - width / 2
                y: modelData.y - height / 2
                width: 10
                height: 10
                radius: 5
                color: "#ffffff"
                border.width: 1
                border.color: "#80000000"
            }
        }

        MouseArea {
            id: board
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            // What a press started: region, move, resize, draw, lift.
            property string action: ""
            property string handle: ""
            property point origin: Qt.point(0, 0)
            property var before: null
            readonly property string under: root.chosen && root.selection.kind === "region" && containsMouse ? CaptureModel.handleAt(root.selection, mouseX, mouseY, 10) : ""
            readonly property bool inside: root.chosen && CaptureModel.contains(root.selection, mouseX, mouseY)
            cursorShape: {
                const at = action === "resize" ? handle : under;
                if (at !== "")
                    return ({
                            n: Qt.SizeVerCursor,
                            s: Qt.SizeVerCursor,
                            e: Qt.SizeHorCursor,
                            w: Qt.SizeHorCursor,
                            nw: Qt.SizeFDiagCursor,
                            se: Qt.SizeFDiagCursor,
                            ne: Qt.SizeBDiagCursor,
                            sw: Qt.SizeBDiagCursor
                        })[at];
                if (!root.chosen)
                    return Capture.mode === "region" ? Qt.CrossCursor : Qt.PointingHandCursor;
                if (!inside)
                    return Qt.ArrowCursor;
                return Capture.tool === "select" ? root.selection.kind === "region" ? Qt.SizeAllCursor : Qt.ArrowCursor : Capture.tool === "text" ? Qt.IBeamCursor : Qt.CrossCursor;
            }
            function hover() {
                root.hot = CaptureModel.windowAt(root.windows, mouseX, mouseY);
            }
            onContainsMouseChanged: if (!containsMouse)
                root.hot = null
            onPressed: event => {
                if (event.button === Qt.RightButton) {
                    root.leave();
                    return;
                }
                // Another monitor has the selection.
                if (Capture.owner !== "" && !root.mine)
                    return;
                origin = Qt.point(event.x, event.y);
                const writing = writer.mark !== null;
                root.endWriting();
                hover();
                if (!root.chosen) {
                    if (Capture.mode === "window") {
                        if (root.hot)
                            root.chooseWindow(root.hot);
                    } else if (Capture.mode === "screen")
                        root.chooseScreen();
                    else
                        action = "region";
                    return;
                }
                before = root.selection;
                handle = under;
                if (handle !== "")
                    action = "resize";
                else if (Capture.tool !== "select") {
                    if (!inside || writing)
                        return;
                    if (Capture.tool === "text") {
                        root.writeAt(event.x, event.y);
                        return;
                    }
                    root.draft = root.start(Capture.tool, event.x, event.y);
                    action = "draw";
                } else {
                    root.picked = inside ? CaptureModel.markAt(root.marks, event.x, event.y) : 0;
                    if (root.picked !== 0) {
                        before = root.marks.find(mark => mark.id === root.picked);
                        action = "lift";
                    } else if (root.selection.kind === "region")
                        action = inside ? "move" : "region";
                }
            }
            onPositionChanged: event => {
                const at = Qt.point(event.x, event.y);
                const dx = event.x - origin.x;
                const dy = event.y - origin.y;
                const square = event.modifiers & Qt.ShiftModifier;
                if (action === "")
                    hover();
                else if (action === "region") {
                    // A click on the darker part does not throw the selection away.
                    if (!root.choosing && Math.abs(dx) + Math.abs(dy) < 6)
                        return;
                    root.choosing = true;
                    Capture.owner = root.screenName;
                    root.selection = Object.assign({
                        kind: "region"
                    }, CaptureModel.between(origin, at, root.bounds, root.density));
                } else if (action === "move")
                    root.selection = Object.assign({}, before, CaptureModel.shifted(before, dx, dy, root.bounds, root.density));
                else if (action === "resize")
                    root.selection = Object.assign({}, before, CaptureModel.resized(before, handle, dx, dy, root.bounds, root.density));
                else if (action === "draw")
                    root.draft = CaptureModel.drawn(root.draft, event.x, event.y, square);
                else if (action === "lift" && (root.lifted !== 0 || Math.abs(dx) + Math.abs(dy) > 3)) {
                    root.draft = CaptureModel.moved(before, dx, dy);
                    root.lifted = root.picked;
                }
            }
            onReleased: {
                const draft = root.draft;
                if (action === "region" && root.choosing) {
                    const large = root.selection.width >= 4 && root.selection.height >= 4;
                    root.choose(large ? root.selection : null);
                } else if (action === "resize" && (root.selection.width < 4 || root.selection.height < 4))
                    root.selection = before;
                else if (action === "draw" && !CaptureModel.empty(draft))
                    root.push(root.marks.concat([draft]));
                else if (action === "lift" && root.lifted !== 0)
                    root.push(root.marks.map(mark => mark.id === root.lifted ? draft : mark));
                root.draft = null;
                root.lifted = 0;
                action = "";
            }
            onDoubleClicked: if (root.chosen && inside && Capture.tool === "select")
                root.finish("save")
        }

        // The size of the area, in pixels of the file, while it is drawn or resized.
        Rectangle {
            visible: root.choosing || board.action === "resize"
            x: Math.min(root.width - width - 8, (root.selection?.x ?? 0) + (root.selection?.width ?? 0) + 8)
            y: Math.min(root.height - height - 8, (root.selection?.y ?? 0) + (root.selection?.height ?? 0) + 8)
            width: sizeText.implicitWidth + 18
            height: 26
            radius: Theme.curve(13)
            color: "#cc000000"
            Text {
                id: sizeText
                anchors.centerIn: parent
                text: Math.round((root.selection?.width ?? 0) * root.density) + " × " + Math.round((root.selection?.height ?? 0) * root.density)
                color: "#ffffff"
                font.family: Theme.font
                font.pixelSize: Theme.textSize(12)
            }
        }

        CaptureBar {
            visible: Capture.owner === "" && !root.choosing && (board.containsMouse || containsPointer.hovered || Capture.screenName === root.screenName)
            under: glassSource
            maximumWidth: root.width - 32
            x: Math.round((root.width - width) / 2)
            y: root.height - height - 48
            HoverHandler {
                id: containsPointer
            }
            Row {
                spacing: 4
                Repeater {
                    model: [["region", "region", "capture.modes.region"], ["window", "window", "capture.modes.window"], ["screen", "monitor", "capture.modes.screen"]]
                    Rectangle {
                        id: way
                        required property var modelData
                        readonly property bool current: Capture.mode === modelData[0]
                        width: wayRow.implicitWidth + 28
                        height: Theme.hit(38)
                        radius: Theme.curve(height / 2)
                        color: current ? Theme.accent : wayPointer.containsMouse ? Qt.alpha(Theme.text, 0.16) : "transparent"
                        Accessible.role: Accessible.RadioButton
                        Accessible.name: wayText.text
                        Accessible.checked: current
                        Accessible.onPressAction: Capture.mode = modelData[0]
                        Row {
                            id: wayRow
                            anchors.centerIn: parent
                            spacing: 8
                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 18
                                height: 18
                                name: way.modelData[1]
                                color: wayText.color
                            }
                            Text {
                                id: wayText
                                anchors.verticalCenter: parent.verticalCenter
                                text: I18n.tr(way.modelData[2])
                                color: way.current ? Theme.accentText : Theme.text
                                font.family: Theme.font
                                font.pixelSize: Theme.textSize(14)
                            }
                        }
                        MouseArea {
                            id: wayPointer
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Capture.mode = way.modelData[0]
                        }
                    }
                }
            }
            CaptureButton {
                height: Theme.hit(38)
                icon: "close"
                label: I18n.tr("common.cancel")
                onClicked: Capture.close()
            }
        }

        CaptureBar {
            id: tools
            readonly property var list: [
                {
                    name: "select",
                    title: "capture.tools.select",
                    icon: "pointer",
                    key: "v"
                },
                {
                    name: "rectangle",
                    title: "capture.tools.rectangle",
                    icon: "rectangle",
                    key: "r"
                },
                {
                    name: "ellipse",
                    title: "capture.tools.ellipse",
                    icon: "ellipse",
                    key: "e"
                },
                {
                    name: "arrow",
                    title: "capture.tools.arrow",
                    icon: "arrow",
                    key: "a"
                },
                {
                    name: "pen",
                    title: "capture.tools.pen",
                    icon: "pen",
                    key: "d"
                },
                {
                    name: "highlighter",
                    title: "capture.tools.highlighter",
                    icon: "highlighter",
                    key: "h"
                },
                {
                    name: "text",
                    title: "capture.tools.text",
                    icon: "text",
                    key: "t"
                },
                {
                    name: "pixelate",
                    title: "capture.tools.pixelate",
                    icon: "pixelate",
                    key: "p"
                },
                {
                    name: "number",
                    title: "capture.tools.number",
                    icon: "number",
                    key: "n"
                }
            ]
            readonly property var at: CaptureModel.place(tools, root.selection ?? root.bounds, root.bounds, 12)
            visible: root.chosen && root.mine && board.action === ""
            under: glassSource
            maximumWidth: root.width - 32
            x: at.x
            y: at.y
            Row {
                Repeater {
                    model: tools.list
                    CaptureButton {
                        required property var modelData
                        icon: modelData.icon
                        keys: modelData.key.toUpperCase()
                        label: I18n.tr(modelData.title)
                        checked: Capture.tool === modelData.name
                        onClicked: {
                            root.endWriting();
                            root.picked = 0;
                            Capture.tool = modelData.name;
                        }
                    }
                }
            }
            Row {
                Repeater {
                    model: Capture.colors
                    CaptureButton {
                        required property string modelData
                        required property int index
                        width: 28
                        height: Theme.hit(34)
                        swatch: modelData
                        label: I18n.tr(Capture.colorNames[index])
                        checked: Capture.color === modelData
                        onClicked: {
                            Capture.color = modelData;
                            if (root.picked !== 0)
                                root.push(root.marks.map(mark => mark.id === root.picked ? Object.assign({}, mark, {
                                        color: modelData
                                    }) : mark));
                        }
                    }
                }
            }
            Row {
                Repeater {
                    model: ["capture.sizes.small", "capture.sizes.medium", "capture.sizes.large"]
                    CaptureButton {
                        id: step
                        required property string modelData
                        required property int index
                        width: 28
                        height: Theme.hit(34)
                        label: I18n.tr(modelData)
                        Rectangle {
                            anchors.centerIn: parent
                            width: [5, 9, 14][step.index]
                            height: width
                            radius: width / 2
                            color: Capture.size === step.index ? Theme.accent : Theme.text
                        }
                        onClicked: Capture.size = index
                    }
                }
            }
            Row {
                CaptureButton {
                    icon: "undo"
                    keys: "Ctrl + Z"
                    label: I18n.tr("capture.undo")
                    enabled: root.drawing.index > 0
                    onClicked: root.undo()
                }
                CaptureButton {
                    icon: "redo"
                    keys: "Ctrl + Shift + Z"
                    label: I18n.tr("capture.redo")
                    enabled: root.drawing.index < root.drawing.steps.length - 1
                    onClicked: root.redo()
                }
            }
            Row {
                CaptureButton {
                    icon: "text-scan"
                    label: I18n.tr("capture.text")
                    onClicked: root.finish("text")
                }
                CaptureButton {
                    icon: "qr-code"
                    label: I18n.tr("capture.qr")
                    onClicked: root.finish("qr")
                }
                CaptureButton {
                    visible: Installed.has("assistant")
                    icon: "assistant"
                    label: I18n.tr("capture.ask")
                    onClicked: root.finish("ask")
                }
            }
            Row {
                spacing: 4
                CaptureButton {
                    icon: "close"
                    keys: "Esc"
                    label: I18n.tr("common.cancel")
                    onClicked: Capture.close()
                }
                CaptureButton {
                    primary: true
                    icon: "check"
                    keys: I18n.tr("capture.enter")
                    label: I18n.tr("capture.save")
                    onClicked: root.finish("save")
                }
            }
        }
    }

    // What becomes the file, at the pixels of the screen; under the picture, which hides it.
    Loader {
        id: output
        z: -1
        active: root.exporting
        // A window alone gets the room for its shadow.
        readonly property bool alone: root.selection?.kind === "window"
        readonly property real margin: alone && root.selection.radius > 0 ? CaptureModel.snap(56, root.density) : 0
        sourceComponent: Item {
            id: paper
            readonly property var area: root.selection ?? ({
                    x: 0,
                    y: 0,
                    width: 1,
                    height: 1
                })
            // In pixels. An item is grabbed by whole logical pixels, up to one more on each side: capture.py cuts it off.
            readonly property size pixels: Qt.size(Math.round((area.width + 2 * output.margin) * root.density), Math.round((area.height + 2 * output.margin) * root.density))
            width: Math.ceil(pixels.width / root.density - 0.001)
            height: Math.ceil(pixels.height / root.density - 0.001)
            RectangularShadow {
                visible: output.margin > 0
                x: output.margin
                y: output.margin
                width: paper.area.width
                height: paper.area.height
                radius: paper.area.radius ?? 0
                offset: Qt.vector2d(0, 14)
                blur: 40
                color: "#73000000"
            }
            ShaderEffectSource {
                id: piece
                visible: false
                sourceItem: sheet
                sourceRect: Qt.rect(paper.area.x, paper.area.y, paper.area.width, paper.area.height)
                textureSize: Qt.size(Math.round(paper.area.width * root.density), Math.round(paper.area.height * root.density))
            }
            ShaderEffect {
                readonly property var source: piece
                readonly property size extent: piece.textureSize
                readonly property real corner: (paper.area.radius ?? 0) * root.density
                x: output.margin
                y: output.margin
                width: paper.area.width
                height: paper.area.height
                fragmentShader: "../assets/shaders/cutout.frag.qsb"
            }
        }
    }
    // Two frames later it has been drawn.
    FrameAnimation {
        property int frames: 0
        running: root.exporting && output.status === Loader.Ready
        onRunningChanged: frames = 0
        onTriggered: {
            if (++frames !== 2)
                return;
            const size = output.item.pixels;
            output.item.grabToImage(result => Capture.finish(result, size.width + "x" + size.height, root.exportAction));
        }
    }
}

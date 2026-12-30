import QtQuick
import Quickshell
import Quickshell.Services.UPower
import ".."
import "../components"
import "../services"
import "DockModel.js" as DockModel

Row {
    id: root
    required property var modelData
    required property int index
    // Supplied by the dock window: the pointer x relative to the dock centre (NaN when away), how far
    // the magnification has eased in (0–1), and the row layout the resting positions come from.
    property real pointerOffset: NaN
    property real zoomAmount: 0
    property int count: 1
    // The items with a separator before them, and whether the one before this item is the last: that one resizes the dock.
    property var separators: []
    readonly property bool resizes: modelData.separatorBefore && index === separators[separators.length - 1]
    // While a pin is dragged: how far this item slides aside, whether that slide animates, and whether
    // this item is the one being dragged (its slot stays empty; the window draws the moving icon).
    property real shift: 0
    property bool shiftAnimated: false
    property bool dragged: false
    // Keyboard selection (Super+D): the window draws the ring, the item shows its tooltip.
    property bool selected: false
    // Whether the dock is shown: a hidden dock stays mapped, so an urgent pulse would still redraw it.
    property bool onScreen: true
    // Urgent windows pulse until they are focused or the hint clears. On battery the icon blinks in two steps
    // instead of fading, like the assistant dot: a fade redraws the dock on every frame.
    readonly property bool pulsing: modelData.urgent && onScreen && Theme.motionSlow > 0
    readonly property bool fading: pulsing && !UPower.onBattery
    property real pulse: 1
    // Where the window anchors the selection ring and the context menu.
    readonly property Item anchorItem: cell
    readonly property int size: Theme.hit(Dock.iconSize)
    readonly property int cellWidth: size + DockModel.CELL_PADDING
    readonly property real zoom: 1 + (DockModel.magnify(pointerOffset - DockModel.baseOffset(index, count, separators, cellWidth, DockModel.SEPARATOR), cellWidth, Config.dockMagnification) - 1) * zoomAmount
    readonly property string label: Dock.labelOf(modelData)
    // Files held over the trash.
    property bool dropping: false
    // Rendered once at the largest size, so magnifying never reloads the image, nor does resizing until it ends.
    property int renderSize: 0
    Binding {
        root.renderSize: root.size * 2 * Math.max(1, Config.dockMagnification)
        when: !Dock.resizing
        restoreMode: Binding.RestoreNone
    }
    signal menuRequested(var item, Item anchor)
    signal dragStarted(var item)
    signal dragMoved(point position)
    signal dragFinished(bool canceled)
    height: size + 30
    spacing: 0
    transform: Translate {
        x: root.shift
        Behavior on x {
            enabled: root.shiftAnimated
            NumberAnimation {
                duration: Theme.motionFast
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.easeOut
            }
        }
    }
    // Pinned apps, the others and the places are split by hairlines. The last one resizes the dock: a drag up or down.
    Item {
        visible: root.modelData.separatorBefore
        width: DockModel.SEPARATOR
        height: parent.height
        Rectangle {
            anchors.centerIn: parent
            width: 1
            height: root.size * 0.7
            color: grip.containsMouse || grip.pressed ? Theme.muted : Theme.stroke
        }
        MouseArea {
            id: grip
            property int startSize: 0
            property real startY: 0
            anchors {
                fill: parent
                leftMargin: -3
                rightMargin: -3
            }
            enabled: root.resizes
            hoverEnabled: true
            preventStealing: true
            cursorShape: Qt.SizeVerCursor
            Accessible.role: Accessible.Separator
            Accessible.name: I18n.tr("dock.resize")
            // In window coordinates, as the dock grows under the pointer; a tablet draws the icons larger.
            onPressed: event => {
                startSize = Dock.iconSize;
                startY = mapToItem(null, event.x, event.y).y;
                Dock.touched();
            }
            onPositionChanged: event => {
                if (pressed)
                    Dock.resize(startSize, (startY - mapToItem(null, event.x, event.y).y) * startSize / Theme.hit(startSize));
            }
            onReleased: Dock.endResize(true)
            onCanceled: Dock.endResize(false)
        }
        HintTooltip {
            target: grip
            text: I18n.tr("dock.resize")
            above: true
            hovered: grip.containsMouse && !grip.pressed && !Tablet.active
        }
    }
    Item {
        id: cell
        width: root.cellWidth * root.zoom
        height: parent.height
        Accessible.role: Accessible.Button
        Accessible.name: root.label
        // Magnified icons rise above the cell; the click area rises with them.
        MouseArea {
            id: mouse
            property point pressPoint: Qt.point(0, 0)
            property bool moved: false
            // A long press (touch) opens the menu like a right click; the release then does nothing.
            property bool held: false
            // In tablet mode a finger that moves before its pin lifts neither taps nor drags.
            property bool strayed: false
            property point lastPoint: Qt.point(0, 0)
            anchors {
                left: parent.left
                right: parent.right
                top: icon.top
                bottom: parent.bottom
            }
            hoverEnabled: true
            // Keep the pointer while a pin is dragged off the dock.
            preventStealing: true
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
            pressAndHoldInterval: 500
            onPressed: event => {
                pressPoint = mapToItem(null, event.x, event.y);
                lastPoint = pressPoint;
                moved = false;
                held = false;
                strayed = false;
                Dock.touched();
            }
            onPressAndHold: event => {
                if (moved || strayed || event.button !== Qt.LeftButton)
                    return;
                held = true;
                root.menuRequested(root.modelData, cell);
            }
            // Pinned apps start dragging after 6 px (24 in tablet mode, where a finger always moves a little
            // while it taps). Distances and positions are in window coordinates: this area moves and grows
            // with the magnification, so a still pointer would seem to travel across it.
            readonly property real dragThreshold: Tablet.active ? 24 : 6
            onPositionChanged: event => {
                if (!(pressedButtons & Qt.LeftButton) || strayed)
                    return;
                const point = mapToItem(null, event.x, event.y);
                lastPoint = point;
                if (!moved) {
                    if (Math.hypot(point.x - pressPoint.x, point.y - pressPoint.y) <= dragThreshold)
                        return;
                    // A finger only drags a pin that has lifted (see lift); moving earlier is a slide, or a
                    // reach for the long press menu.
                    if (Tablet.active) {
                        strayed = true;
                        return;
                    }
                    // The mouse drags a pin at once, but not once its menu is open (the pointer goes there).
                    if (!root.modelData.pinned || held)
                        return;
                    moved = true;
                    root.dragStarted(root.modelData);
                }
                root.dragMoved(point);
            }
            onReleased: if (moved)
                root.dragFinished(false)
            onCanceled: if (moved) {
                moved = false;
                root.dragFinished(true);
            }
            onClicked: event => {
                if (moved || held || strayed)
                    return;
                if (event.button === Qt.RightButton)
                    root.menuRequested(root.modelData, cell);
                else if (event.button === Qt.MiddleButton)
                    Dock.launchNew(root.modelData);
                else
                    Dock.activate(root.modelData);
            }
            // In tablet mode a pin held still past its menu lifts out of the dock and follows the finger; the
            // menu closes for it.
            Timer {
                interval: 1500
                running: mouse.held && mouse.pressed && !mouse.strayed && !mouse.moved && Tablet.active && root.modelData.pinned
                onTriggered: {
                    mouse.moved = true;
                    root.dragStarted(root.modelData);
                    root.dragMoved(mouse.lastPoint);
                }
            }
        }
        Image {
            id: icon
            anchors.horizontalCenter: parent.horizontalCenter
            // Grows upward from a fixed baseline above the running dot.
            y: 15 + root.size - height
            width: root.size * root.zoom
            height: root.size * root.zoom
            source: DockModel.iconOf(root.modelData, name => Quickshell.iconPath(name, true)) || Quickshell.iconPath("application-x-executable")
            sourceSize: Qt.size(root.renderSize, root.renderSize)
            fillMode: Image.PreserveAspectFit
            opacity: root.dragged ? 0 : root.pulsing ? root.pulse : 1
            scale: mouse.pressed && !mouse.moved ? 0.92 : root.dropping ? 1.15 : 1
            Behavior on scale {
                NumberAnimation {
                    duration: Theme.motionFast
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.easeOut
                }
            }
        }
        Timer {
            interval: Theme.motionSlow * 2
            repeat: true
            running: root.pulsing && !root.fading
            onTriggered: root.pulse = root.pulse < 1 ? 1 : 0.35
            onRunningChanged: root.pulse = 1
        }
        SequentialAnimation {
            running: root.fading
            loops: Animation.Infinite
            NumberAnimation {
                target: root
                property: "pulse"
                to: 0.35
                duration: Theme.motionSlow * 2
                easing.type: Easing.InOutSine
            }
            NumberAnimation {
                target: root
                property: "pulse"
                to: 1
                duration: Theme.motionSlow * 2
                easing.type: Easing.InOutSine
            }
        }
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 4
            visible: root.modelData.running
            width: root.modelData.active ? 14 : 4
            height: 4
            radius: 2
            color: root.modelData.urgent ? Theme.danger : root.modelData.active ? Theme.accent : Theme.muted
            // Every window of the app minimized: a fainter dot, as the app is open but out of sight.
            opacity: root.modelData.minimized && !root.modelData.urgent ? 0.4 : 1
            Behavior on width {
                NumberAnimation {
                    duration: Theme.motionFast
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.easeOut
                }
            }
        }
        HintTooltip {
            target: cell
            text: root.label
            above: true
            gap: 8 + Math.max(0, -icon.y)
            // A touch leaves the pointer over the icon (desktop-hypr moves it there when the application knows no touch): no hover tooltip in tablet mode.
            hovered: mouse.containsMouse && !mouse.pressed && !Tablet.active || root.selected
        }
    }
}

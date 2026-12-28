import QtQuick
import Quickshell
import Quickshell.Widgets
import ".."
import "../components"
import "../services"
import "OverviewModel.js" as OverviewModel

// One window in the overview: its live picture between its frame on the screen and its slot, its name and its close
// button. Pressed and moved, it follows the pointer, to be left on a desktop of the strip.
Item {
    id: root
    required property var toplevel
    // Both { x, y, width, height }; the slot null while the layout does not have the window yet.
    required property var frame
    required property var slot
    property real progress: 0
    property bool selected: false
    // Over a desktop: as small as it will be there.
    property bool dropping: false
    readonly property bool painted: picture.painted
    readonly property string appId: Dock.appIdOf(toplevel)
    readonly property bool floating: toplevel.lastIpcObject?.floating === true
    readonly property bool dragging: pointer.drag.active
    readonly property var target: slot ?? frame
    signal hovered
    signal picked
    signal dragMoved(point at)
    signal dropped

    // The slot moves smoothly when the windows change; the way in and out follows progress alone.
    property real slotX: target.x
    property real slotY: target.y
    property real slotWidth: target.width
    property real slotHeight: target.height
    readonly property bool settled: progress === 1 && painted
    component Glide: NumberAnimation {
        duration: Theme.motionNormal
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Theme.easeOut
    }
    Behavior on slotX {
        enabled: root.settled
        Glide {}
    }
    Behavior on slotY {
        enabled: root.settled
        Glide {}
    }
    Behavior on slotWidth {
        enabled: root.settled
        Glide {}
    }
    Behavior on slotHeight {
        enabled: root.settled
        Glide {}
    }
    x: OverviewModel.between(frame.x, slotX, progress)
    y: OverviewModel.between(frame.y, slotY, progress)
    width: OverviewModel.between(frame.width, slotWidth, progress)
    height: OverviewModel.between(frame.height, slotHeight, progress)
    // As they are stacked on the screen: floating windows over the tiles, the last used first; and the picked one,
    // the selected one in its place, or the one being dragged, over all.
    z: dragging ? 3000 : Overview.focusAddress === toplevel.address || selected && progress === 1 ? 2000 : (floating ? 1000 : 500) - (toplevel.lastIpcObject?.focusHistoryID ?? 0)
    Accessible.role: Accessible.Button
    Accessible.name: toplevel.title || appId
    Accessible.onPressAction: picked()

    Item {
        id: body
        width: parent.width
        height: parent.height
        opacity: root.dropping ? 0.85 : 1
        // Around the pointer, wherever the window was taken.
        property real shrink: root.dropping ? Math.min(1, 180 / Math.max(1, width)) : 1
        Behavior on shrink {
            Glide {}
        }
        transform: Scale {
            origin.x: pointer.grab.x
            origin.y: pointer.grab.y
            xScale: body.shrink
            yScale: body.shrink
        }
        Rectangle {
            anchors {
                fill: parent
                margins: -5
            }
            radius: rounded.radius + 5
            color: "transparent"
            border.width: 3
            border.color: Theme.accent
            visible: root.selected && root.progress > 0.9 && !root.dragging
        }
        ClippingRectangle {
            id: rounded
            anchors.fill: parent
            color: "transparent"
            radius: OverviewModel.between(root.toplevel.lastIpcObject?.fullscreen > 0 ? 0 : Theme.radius, Theme.corner(14), root.progress)
            WindowPicture {
                id: picture
                anchors.fill: parent
                toplevel: root.toplevel
                live: true
            }
        }
    }
    MouseArea {
        id: pointer
        anchors.fill: parent
        enabled: root.progress > 0.5
        hoverEnabled: true
        property point grab: Qt.point(0, 0)
        drag.target: body
        drag.threshold: 12
        onEntered: root.hovered()
        onPressed: event => grab = Qt.point(event.x, event.y)
        onPositionChanged: event => {
            if (drag.active)
                root.dragMoved(mapToItem(null, event.x, event.y));
        }
        onReleased: {
            const moved = drag.active;
            if (moved)
                root.dropped();
            body.x = 0;
            body.y = 0;
            if (!moved && containsMouse)
                root.picked();
        }
        onCanceled: {
            root.dropped();
            body.x = 0;
            body.y = 0;
        }
    }
    // The name, across the lower edge.
    Rectangle {
        id: label
        visible: opacity > 0
        opacity: root.selected && !root.dragging ? Math.max(0, root.progress * 4 - 3) : 0
        anchors {
            horizontalCenter: parent.horizontalCenter
            top: parent.bottom
            topMargin: -height / 2
        }
        width: Math.min(name.implicitWidth + 50, Math.max(root.width, 260))
        height: 32
        radius: Theme.curve(16)
        color: Theme.panelControl
        border.width: 1
        border.color: Theme.panelLine
        Image {
            x: 10
            anchors.verticalCenter: parent.verticalCenter
            width: 18
            height: 18
            sourceSize: Qt.size(36, 36)
            source: Quickshell.iconPath(DesktopEntries.heuristicLookup(root.appId)?.icon || root.appId, "application-x-executable")
        }
        Text {
            id: name
            anchors {
                left: parent.left
                right: parent.right
                leftMargin: 36
                rightMargin: 14
                verticalCenter: parent.verticalCenter
            }
            text: root.toplevel.title || root.appId
            textFormat: Text.PlainText
            color: Theme.text
            font.pixelSize: Theme.textSize(13)
            elide: Text.ElideRight
        }
    }
    // Closes the window; always there for a finger, which hovers nothing.
    Rectangle {
        id: close
        visible: root.progress === 1 && !root.dragging && (root.selected || Tablet.active)
        x: -width / 2 + 4
        y: -height / 2 + 4
        width: Theme.hit(28)
        height: width
        radius: Theme.curve(width / 2)
        color: closePointer.containsMouse ? Theme.danger : Theme.panelControl
        border.width: 1
        border.color: Theme.panelLine
        Accessible.role: Accessible.Button
        Accessible.name: I18n.tr("overview.closeWindow", [root.toplevel.title || root.appId])
        Icon {
            anchors.centerIn: parent
            width: 14
            height: 14
            name: "close"
            color: closePointer.containsMouse ? Theme.accentText : Theme.text
        }
        MouseArea {
            id: closePointer
            anchors.fill: parent
            hoverEnabled: true
            onClicked: root.toplevel.wayland?.close()
        }
    }
}

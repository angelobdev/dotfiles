import QtQuick
import Quickshell
import Quickshell.Wayland
import ".."
import "../services"

PanelWindow {
    id: root
    required property string panelName
    // A panel on a solid background (SolidCard.qml); false for one of glass, which Hyprland draws behind it.
    property bool solid: true
    // The layer rules of Hyprland go by it (rules.lua, plugins.lua).
    property string layerName: solid ? "desktop-panel" : "desktop-overlay"
    // Panels with a multi-step Escape (cancel, then close) handle it themselves.
    property bool closeOnEscape: true
    // Centred dialogs scale from the middle; side panels slide down from the bar at the top right.
    property bool dialog: false
    readonly property bool open: ShellState.panel === panelName
    // A command still running: components/LazyPanel.qml keeps the panel until it ends.
    property bool busy: false
    // 0 closed .. 1 open; the window stays mapped until the closing animation reaches 0. It starts at 0, so a
    // panel created open (LazyPanel) still animates in.
    property real reveal: 0
    // Held by a finger from the top edge, or let go by it and still on its way (services/EdgeSwipes.qml): the panel slides in
    // whole, its lower end under the finger, instead of the animation of `reveal`.
    readonly property bool held: EdgeSwipes.panel === panelName
    // The lower end of what the panel draws, for those a finger can hold (0: it cannot).
    property real pullHeight: 0
    property Scale motionScale: Scale {
        // Side panels grow from the top of their card (SidePanelCard: 20 px under the bar, 12 from the edge).
        origin.x: root.dialog ? root.width / 2 : root.width - 12 - Math.min(Config.controlCenterWidth, root.width - 24) / 2
        origin.y: root.dialog ? root.height / 2 : Theme.barReserved + 20
        xScale: root.held || ShellState.navigation !== 0 ? 1 : 0.97 + 0.03 * root.reveal
        yScale: xScale
    }
    // Moving between the Control Center and a sub-panel pushes sideways: the new panel comes in from the
    // direction of travel while the old one leaves the other way.
    property Translate motionShift: Translate {
        x: ShellState.navigation === 0 ? 0 : (root.open ? 1 : -1) * ShellState.navigation * 24 * (1 - root.reveal)
        y: root.held ? -(1 - EdgeSwipes.progress) * root.pullHeight : root.dialog || ShellState.navigation !== 0 ? 0 : -10 * (1 - root.reveal)
    }
    signal opened
    // Panels place their card in this area, which is their parent: the screen above the docked on-screen
    // keyboard while it is shown, so centred dialogs and side panels stay clear of it.
    default property alias content: stageItem.data
    property Item stage: Item {
        id: stageItem
        parent: root.contentItem
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
        }
        height: parent.height - Keyboard.reservedOn(root.screen?.name ?? "")
    }
    // The screen it opened on, kept while it closes: show() moves activeScreen first, also when it closes this
    // panel from another monitor, and the fading panel would be rebuilt there. A screen that went away is not kept.
    property var shownOn: null
    screen: (Quickshell.screens.includes(shownOn) ? shownOn : ShellState.activeScreen) || Quickshell.screens[0]
    visible: open || reveal > 0
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: Qt.rgba(Theme.scrim.r, Theme.scrim.g, Theme.scrim.b, Theme.scrim.a * (held ? EdgeSwipes.progress : reveal))
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: layerName
    // A closing panel must not keep the keyboard or swallow clicks while it fades out. In tablet mode an open
    // panel takes the focus on demand: an exclusive layer receives every touch, so keys of the on-screen
    // keyboard never reached it, while the keyboard itself never takes the focus away from the panel.
    WlrLayershell.keyboardFocus: !open ? WlrKeyboardFocus.None : Tablet.active ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
    mask: !open ? passThrough : Keyboard.areaVisible && Keyboard.screenName === screen?.name ? aroundKeyboard : null
    Behavior on reveal {
        enabled: !root.held
        NumberAnimation {
            duration: root.open ? Theme.motionNormal : Theme.motionFast
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.open ? Theme.easeOut : Theme.easeIn
        }
    }
    onOpenChanged: if (open) {
        shownOn = ShellState.activeScreen;
        contentItem.forceActiveFocus();
        opened();
    }
    Component.onCompleted: {
        reveal = Qt.binding(() => open ? 1 : 0);
        // Created open: the opening a panel gets when it was already there.
        if (open) {
            shownOn = ShellState.activeScreen;
            contentItem.forceActiveFocus();
            opened();
        }
        contentItem.transform = [motionScale, motionShift];
        // Reach full opacity early so the blur behind the card does not pop in late.
        contentItem.opacity = Qt.binding(() => root.held ? 1 : Math.min(1, root.reveal * 2));
    }
    // Esc goes one step back: inside the panel when it has a step to go back from (goBack, which a panel with inner
    // views replaces and which says whether it went back), then to the Control Center for a panel it opened (Network,
    // Bluetooth, Sound); on the panel opened first it closes.
    function goBack() {
        return false;
    }
    contentItem.Keys.onEscapePressed: {
        if (!closeOnEscape || goBack())
            return;
        if (ShellState.pushed === panelName)
            ShellState.back();
        else
            ShellState.close();
    }
    FocusReveal {
        item: root.contentItem.Window.activeFocusItem
    }
    Region {
        id: passThrough
    }
    // The on-screen keyboard keeps its touches: an open panel takes none in its rectangle, whichever of the
    // two surfaces the compositor puts on top.
    KeyboardHole {
        id: aroundKeyboard
        content: root.contentItem
    }
    Binding {
        target: EdgeSwipes
        property: "distance"
        value: root.pullHeight
        when: root.open && root.pullHeight > 0
        restoreMode: Binding.RestoreNone
    }
    MouseArea {
        anchors.fill: parent
        onClicked: ShellState.close()
        // One finger up, from beside the panel, takes it away as it came.
        DragHandler {
            id: takeAway
            property bool holds: false
            target: null
            enabled: root.open && root.pullHeight > 0 && HyprSettings.pointer.edgeSwipes !== false
            acceptedDevices: PointerDevice.TouchScreen
            xAxis.enabled: false
            onActiveChanged: {
                if (active)
                    holds = EdgeSwipes.take(root.panelName);
                else if (holds) {
                    holds = false;
                    EdgeSwipes.release(speed);
                }
            }
            // The speed of the last movement: that of the centroid is gone once the finger has left.
            property real speed: 0
            onTranslationChanged: if (holds) {
                speed = centroid.velocity.y;
                EdgeSwipes.follow(root.pullHeight + Math.min(0, translation.y));
            }
        }
    }
}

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
    property Scale motionScale: Scale {
        // Side panels grow from the top of their card (SidePanelCard: 20 px under the bar, 12 from the edge).
        origin.x: root.dialog ? root.width / 2 : root.width - 12 - Math.min(Config.controlCenterWidth, root.width - 24) / 2
        origin.y: root.dialog ? root.height / 2 : Theme.barReserved + 20
        xScale: ShellState.navigation !== 0 ? 1 : 0.97 + 0.03 * root.reveal
        yScale: xScale
    }
    // Moving between the Control Center and a sub-panel pushes sideways: the new panel comes in from the
    // direction of travel while the old one leaves the other way.
    property Translate motionShift: Translate {
        x: ShellState.navigation === 0 ? 0 : (root.open ? 1 : -1) * ShellState.navigation * 24 * (1 - root.reveal)
        y: root.dialog || ShellState.navigation !== 0 ? 0 : -10 * (1 - root.reveal)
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
    // Showing the window creates it, and Quickshell announces its screen again while visible is being set:
    // read directly, that re-entered the visible binding (a binding loop). A string notifies only on a change.
    readonly property string screenName: screen?.name ?? ""
    screen: (Quickshell.screens.includes(shownOn) ? shownOn : ShellState.activeScreen) || Quickshell.screens[0]
    visible: (open || reveal > 0) && !Tablet.remaps(screenName)
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: Qt.rgba(Theme.scrim.r, Theme.scrim.g, Theme.scrim.b, Theme.scrim.a * reveal)
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: layerName
    // A closing panel must not keep the keyboard or swallow clicks while it fades out. In tablet mode an open
    // panel takes the focus on demand: an exclusive layer receives every touch, so keys of the on-screen
    // keyboard never reached it, while the keyboard itself never takes the focus away from the panel.
    WlrLayershell.keyboardFocus: !open ? WlrKeyboardFocus.None : Tablet.active ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
    mask: !open ? passThrough : Keyboard.areaVisible && Keyboard.screenName === screen?.name ? aroundKeyboard : null
    Behavior on reveal {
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
        contentItem.opacity = Qt.binding(() => Math.min(1, root.reveal * 2));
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
    MouseArea {
        anchors.fill: parent
        onClicked: ShellState.close()
    }
}

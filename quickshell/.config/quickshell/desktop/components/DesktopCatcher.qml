import QtQuick
import Quickshell
import Quickshell.Wayland
import ".."
import "../services"

// The empty desktop of one screen: a transparent layer under every window, over the wallpaper, with the icons of the
// Desktop folder (DesktopIcons.qml), that opens the launcher (apps and commands) on a right click or a long press
// (touch). Windows are above it, so their clicks never reach it. While the assistant console or the shelf is open on
// this screen, ConsoleCatcher takes the presses instead.
PanelWindow {
    id: root
    // From the screen model (reading screen.name here loops: mapping the window updates it).
    required property string screenName
    signal menuRequested(real x, real y)
    visible: screenName !== ""
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    mask: Agent.consoleScreen === screenName || Agent.shelfScreen === screenName ? none : null
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "desktop-menu-catcher"
    // The keyboard only for a selection of icons; otherwise the pointer between two windows would take it from them.
    // Taken at the first click, when the layer had no use for it yet, by asking for it alone for a moment.
    readonly property bool selecting: icons.selected.length > 0
    property bool taking: false
    onSelectingChanged: {
        taking = selecting;
        if (selecting)
            taken.restart();
    }
    Timer {
        id: taken
        interval: 150
        onTriggered: root.taking = false
    }
    WlrLayershell.keyboardFocus: icons.renaming !== "" || taking && !menu.visible ? WlrKeyboardFocus.Exclusive : selecting && !menu.visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    Region {
        id: none
    }
    DesktopIcons {
        id: icons
        anchors.fill: parent
        onMenuRequested: (x, y) => root.menuRequested(x, y)
        onIconMenuRequested: (x, y, items) => menu.open(x, y, items)
    }
    MenuLayer {
        id: menu
        screen: root.screen
        property var items: []
        property point origin: Qt.point(0, 0)
        function open(x, y, chosen) {
            items = chosen;
            origin = Qt.point(x, y);
            visible = true;
            popup.forceActiveFocus();
        }
        onDismissRequested: visible = false
        PopupMenu {
            id: popup
            x: menu.clampX(menu.origin.x, width)
            y: menu.clampY(menu.origin.y, height)
            width: implicitWidth
            height: implicitHeight
            entries: {
                const paths = menu.items.map(item => item.path);
                const list = [
                    {
                        text: I18n.tr("desktopIcons.open"),
                        action: () => DesktopFiles.open(paths)
                    },
                    {
                        text: I18n.tr("desktopIcons.reveal"),
                        action: () => DesktopFiles.reveal(paths)
                    }
                ];
                // The name of an application is in its file, not the name of it.
                if (menu.items.length === 1 && !menu.items[0].shortcut)
                    list.push({
                        text: I18n.tr("desktopIcons.rename"),
                        action: () => icons.rename(menu.items[0].file)
                    });
                return list.concat([
                    {
                        text: I18n.tr("desktopIcons.arrange"),
                        action: () => DesktopFiles.arrange()
                    },
                    {
                        kind: "separator"
                    },
                    {
                        text: I18n.tr("desktopIcons.trash"),
                        destructive: true,
                        action: () => DesktopFiles.trash(paths)
                    }
                ]);
            }
            onTriggered: menu.visible = false
            onDismissed: menu.visible = false
        }
    }
}

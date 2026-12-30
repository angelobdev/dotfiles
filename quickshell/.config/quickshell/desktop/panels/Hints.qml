import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Io
import Quickshell.Hyprland
import ".."
import "../services"
import "../components"
import "../services/BindKeys.js" as BindKeys

Overlay {
    id: root
    panelName: "hints"
    dialog: true
    property var bindings: []
    // The touchscreen gestures (hypr/config/input.lua) and touch interactions of the shell: first in
    // tablet mode, after the shortcuts otherwise, and left out on a computer without a touchscreen.
    readonly property var gestures: (HyprSettings.pointer.edgeSwipes === false ? [] : [
        {
            keys: I18n.tr("hints.gestures.fromBottom"),
            name: I18n.tr("hints.gestures.dockOverview")
        },
        {
            keys: I18n.tr("hints.gestures.fromTopRight"),
            name: I18n.tr("controlCenter.title")
        },
        {
            keys: I18n.tr("hints.gestures.fromTop"),
            name: I18n.tr("notifications.title")
        }
    ]).concat([
        {
            keys: I18n.tr("hints.gestures.sideways"),
            name: I18n.tr("hints.gestures.workspace")
        },
        {
            keys: I18n.tr("hints.gestures.up"),
            name: I18n.tr("hints.gestures.overview")
        },
        {
            keys: I18n.tr("hints.gestures.down"),
            name: I18n.tr("hints.gestures.appWindows")
        },
        {
            keys: I18n.tr("hints.gestures.together"),
            name: I18n.tr("launcher.title")
        },
        {
            keys: I18n.tr("hints.gestures.apart"),
            name: I18n.tr("hints.gestures.showDesktop")
        },
        {
            keys: I18n.tr("hints.gestures.threeHold"),
            name: I18n.tr("hints.gestures.assist")
        },
        {
            keys: I18n.tr("hints.gestures.twoHold"),
            name: I18n.tr("hints.gestures.dragWindow")
        },
        {
            keys: I18n.tr("hints.gestures.borderHold"),
            name: I18n.tr("hints.gestures.resize")
        },
        {
            keys: I18n.tr("hints.gestures.longPress"),
            name: I18n.tr("hints.gestures.menu")
        },
        {
            keys: I18n.tr("hints.gestures.swipeNotice"),
            name: I18n.tr("hints.gestures.dismiss")
        },
        {
            keys: I18n.tr("hints.gestures.swipeTabs"),
            name: I18n.tr("hints.gestures.nextTab")
        }
    ]).map(g => Object.assign(g, {
            submap: "",
            release: false,
            category: I18n.tr("hints.categories.gestures")
        }))
    property string error: ""
    readonly property var categories: [I18n.tr("launcher.title"), I18n.tr("hints.categories.shell"), I18n.tr("hints.categories.screenCapture"), I18n.tr("hints.categories.windows"), I18n.tr("hints.categories.workspaces"), I18n.tr("hints.categories.mouse"), I18n.tr("hints.categories.audioBrightness"), I18n.tr("session.title"), I18n.tr("hints.categories.other")]
    function category(bind) {
        const name = (bind.description || "").toLowerCase();
        if ((bind.key || "").startsWith("XF86Audio") || (bind.key || "").startsWith("XF86MonBrightness"))
            return I18n.tr("hints.categories.audioBrightness");
        if ((bind.key || "").startsWith("mouse:"))
            return I18n.tr("hints.categories.mouse");
        if (/screenshot|recording|screen area/.test(name))
            return I18n.tr("hints.categories.screenCapture");
        if (/^ai assistant/.test(name))
            return I18n.tr("hints.categories.other");
        if (/workspace|scratchpad|^shelf/.test(name))
            return I18n.tr("hints.categories.workspaces");
        if (/lock|suspend|logout|reboot|shut down|session/.test(name))
            return I18n.tr("session.title");
        if (/applications|control center|notifications|quickshell|network|wi-fi|sound.*devices|battery|calendar|hints|wallpaper|clipboard|theming|switch theme|do not disturb|keep awake|^dock|color picker|focus session|^emoji$|zoom|^displays$/.test(name))
            return I18n.tr("hints.categories.shell");
        if (/browser|terminal|kitty|1password|password manager|file manager|calculator/.test(name))
            return I18n.tr("launcher.title");
        if (/window|focus|floating|fullscreen|^move |tiling|split|pseudo|switch windows/.test(name))
            return I18n.tr("hints.categories.windows");
        return I18n.tr("hints.categories.other");
    }
    function shortcut(bind) {
        if (BindKeys.isCopilot(bind))
            return I18n.tr("keys.copilot");
        const parts = [];
        for (const [mask, label] of [[64, I18n.tr("hints.keys.super")], [4, I18n.tr("hints.keys.ctrl")], [1, I18n.tr("hints.keys.shift")], [8, I18n.tr("hints.keys.alt")], [128, I18n.tr("hints.keys.altgr")]])
            if ((bind.modmask & mask) !== 0)
                parts.push(label);
        parts.push(bind.key ? BindKeys.keyName(bind.key, (key, args) => I18n.tr(key, args)) : "code:" + bind.keycode);
        return parts.join(" + ");
    }
    function refreshBindings() {
        if (!reader.running)
            reader.running = true;
    }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "configreloaded" && root.visible)
                root.refreshBindings();
        }
    }
    Connections {
        target: I18n
        function onLanguageChanged() {
            if (root.visible)
                root.refreshBindings();
        }
        function onItalianChanged() {
            if (root.visible)
                root.refreshBindings();
        }
        function onEnglishChanged() {
            if (root.visible)
                root.refreshBindings();
        }
    }
    onOpened: {
        search.clear();
        error = "";
        // In tablet mode the search field waits for a tap: focused, it would open the keyboard just to browse.
        if (!Tablet.active)
            search.forceActiveFocus();
        refreshBindings();
    }
    Process {
        id: reader
        command: ["hyprctl", "-j", "binds"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    // Switch binds (the tablet mode switch) are not shortcuts.
                    root.bindings = JSON.parse(text).filter(b => !(b.key || "").startsWith("switch:")).map(b => ({
                                keys: root.shortcut(b),
                                name: I18n.bindDescription(b.description || b.dispatcher),
                                submap: b.submap || "",
                                release: b.release,
                                category: root.category(b)
                            })).sort((a, b) => root.categories.indexOf(a.category) - root.categories.indexOf(b.category));
                } catch (e) {
                    root.error = I18n.tr("hints.errors.readFailed");
                }
            }
        }
        onExited: (code, status) => {
            if (code !== 0)
                root.error = I18n.tr("hints.errors.noBindings");
        }
    }
    SolidCard {
        id: card
        search: SearchInput {
            id: search
            anchors.fill: parent
            placeholderText: I18n.tr("hints.searchPlaceholder")
        }
        scrollsUnder: true
        title: Tablet.active ? I18n.tr("hints.titleTablet") : I18n.tr("hints.title")
        anchors.centerIn: parent
        width: Math.min(Theme.dialogWide, parent.width - 48)
        height: Math.min(650, parent.height - 96)
        ColumnLayout {
            anchors.fill: parent
            spacing: 14
            ListView {
                id: list
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                // Room for the header of the panel, which the list scrolls under.
                header: Item {
                    width: 1
                    height: card.covered - 10
                }
                model: (Tablet.active ? root.gestures.concat(root.bindings) : Tablet.touchscreen ? root.bindings.concat(root.gestures) : root.bindings).filter(b => (!b.unit || Installed.has(b.unit[0], b.unit[1])) && (b.keys + " " + b.name + " " + b.submap + " " + b.category).toLowerCase().includes(search.text.toLowerCase()))
                section.property: "category"
                section.criteria: ViewSection.FullString
                section.delegate: Item {
                    required property string section
                    width: list.width
                    height: 38
                    Text {
                        anchors {
                            left: parent.left
                            leftMargin: 4
                            bottom: parent.bottom
                            bottomMargin: 8
                        }
                        text: section
                        color: Theme.muted
                        font.pixelSize: Theme.textSize(11)
                        font.weight: Font.DemiBold
                        font.letterSpacing: 0.6
                    }
                }
                delegate: Rectangle {
                    id: row
                    required property var modelData
                    readonly property bool first: ListView.previousSection !== ListView.section
                    readonly property bool last: ListView.nextSection !== ListView.section
                    width: list.width
                    height: Math.max(40, description.implicitHeight + 16)
                    topLeftRadius: first ? Theme.curve(16) : 0
                    topRightRadius: topLeftRadius
                    bottomLeftRadius: last ? Theme.curve(16) : 0
                    bottomRightRadius: bottomLeftRadius
                    color: rowHover.hovered ? Theme.panelControl : Theme.panelCard
                    Rectangle {
                        visible: !row.first
                        x: 14
                        width: parent.width - 28
                        height: 1
                        color: Theme.panelLine
                    }
                    HoverHandler {
                        id: rowHover
                    }
                    RowLayout {
                        anchors {
                            fill: parent
                            leftMargin: 14
                            rightMargin: 14
                        }
                        spacing: 14
                        Text {
                            text: modelData.keys
                            Layout.preferredWidth: 256
                            color: Theme.accentLabel
                            font.family: Theme.font
                            font.pixelSize: Theme.textSize(12)
                            elide: Text.ElideRight
                        }
                        Text {
                            id: description
                            text: modelData.name + (modelData.submap ? " [" + modelData.submap + "]" : "") + (modelData.release ? I18n.tr("hints.releaseSuffix") : "")
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            color: Theme.text
                            font.pixelSize: Theme.textSize(13)
                            textFormat: Text.PlainText
                        }
                    }
                }
                ScrollBar.vertical: ScrollBar {}
            }
            Text {
                visible: root.error !== ""
                text: root.error
                color: Theme.dangerText
            }
            Text {
                visible: !reader.running && list.count === 0 && !root.error
                text: I18n.tr("hints.empty")
                color: Theme.muted
            }
            Text {
                Layout.bottomMargin: 14
                text: I18n.plural("hints.shortcutCount.one", "hints.shortcutCount.other", root.bindings.length)
                color: Theme.muted
                font.pixelSize: Theme.textSize(12)
            }
        }
    }
}

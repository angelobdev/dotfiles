import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Io
import Quickshell.Hyprland
import ".."
import "../services"
import "../components"
import "../services/BindKeys.js" as BindKeys
import "HintsModel.js" as HintsModel

Overlay {
    id: root
    panelName: "hints"
    dialog: true
    property var bindings: []
    // The touchscreen gestures (hypr/config/input.lua) and touch interactions of the shell: a tab of their own, the first
    // to show in tablet mode, and left out on a computer without a touchscreen.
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
            words: "",
            tab: "gestures",
            section: I18n.tr("hints.sections.gestures")
        }))
    property string error: ""
    property string tab: "apps"
    // A search looks in every tab.
    readonly property bool searching: search.text.trim() !== ""
    readonly property var entries: HintsModel.rows(bindings).map(row => ({
                keys: row.series !== "" ? seriesKeys(row) : row.binds.map(bind => bind.keys).filter((keys, i, all) => all.indexOf(keys) === i).join("   ·   "),
                name: row.series !== "" ? seriesName(row) : row.binds[0].name,
                submap: row.binds[0].submap,
                release: row.binds[0].release,
                tab: row.tab,
                section: I18n.tr(HintsModel.sectionKey(row.section)),
                // Each one of a series is found too.
                words: row.binds.map(bind => bind.keys + " " + bind.name).join(" ")
            })).concat(Tablet.touchscreen ? gestures : [])
    readonly property var tabs: HintsModel.TABS.filter(name => name !== "gestures" || Tablet.touchscreen).map(name => ({
                name: name,
                label: I18n.tr(HintsModel.tabKey(name))
            }))
    readonly property var shown: {
        const wanted = search.text.trim().toLowerCase();
        return entries.filter(row => wanted === "" ? row.tab === tab : [row.keys, row.name, row.submap, row.section, row.words].join(" ").toLowerCase().includes(wanted));
    }
    function choose(name) {
        search.clear();
        tab = name;
        list.positionViewAtBeginning();
    }
    function step(by) {
        const at = tabs.findIndex(entry => entry.name === tab);
        choose(tabs[(at + by + tabs.length) % tabs.length].name);
    }
    // "Super + 1 … 0", "Super + ← ↑ ↓ →".
    function seriesKeys(row) {
        const labels = row.binds.map(bind => BindKeys.keyName(bind.key, (key, args) => I18n.tr(key, args)));
        const keys = HintsModel.numbered(row.series) ? labels[0] + " … " + labels[labels.length - 1] : labels.join(" ");
        return modifiers(row.binds[0]).concat(keys).join(" + ");
    }
    function seriesName(row) {
        return I18n.tr(HintsModel.SERIES[row.series], HintsModel.numbered(row.series) ? [HintsModel.span(row.binds)] : []);
    }
    function modifiers(bind) {
        const parts = [];
        for (const [mask, label] of [[64, I18n.tr("hints.keys.super")], [4, I18n.tr("hints.keys.ctrl")], [1, I18n.tr("hints.keys.shift")], [8, I18n.tr("hints.keys.alt")], [128, I18n.tr("hints.keys.altgr")]])
            if ((bind.modmask & mask) !== 0)
                parts.push(label);
        return parts;
    }
    function shortcut(bind) {
        if (BindKeys.isCopilot(bind))
            return I18n.tr("keys.copilot");
        const parts = modifiers(bind);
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
        tab = Tablet.active && Tablet.touchscreen ? "gestures" : "apps";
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
                    root.bindings = JSON.parse(text).map(b => Object.assign(b, {
                                keys: root.shortcut(b),
                                name: I18n.bindDescription(b.description || b.dispatcher),
                                submap: b.submap || ""
                            }));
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
            onTextChanged: list.positionViewAtBeginning()
            // The tabs, while there is no text for the arrows to move in.
            Keys.onLeftPressed: event => {
                event.accepted = !root.searching;
                if (event.accepted)
                    root.step(-1);
            }
            Keys.onRightPressed: event => {
                event.accepted = !root.searching;
                if (event.accepted)
                    root.step(1);
            }
        }
        scrollsUnder: true
        tabs: root.tabs
        tab: root.searching ? "" : root.tab
        onTabChosen: name => root.choose(name)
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
                footer: Item {
                    width: 1
                    height: 14
                }
                model: root.shown
                section.property: "section"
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
        }
    }
}

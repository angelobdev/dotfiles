import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import QtQuick.Window
import ".."
import "../components"
import "../services"
import "theming"
import "settings"
import "network"
import "bluetooth"
import "displays"
import "audio"
import "agent"
import "system"
import "settings/SettingsSearch.js" as Search
import "settings/SettingsSections.js" as Sections

// Settings: one entry point for configuring the desktop, after GNOME Settings. A sidebar of sections on the
// left, the chosen section on the right; on a narrow screen one of the two at a time, with Back. Sections are
// built the first time they show, then kept while the panel is loaded (components/LazyPanel.qml). A search
// field tops the sidebar: while it has text, the sidebar lists the matching sections, tabs and options.
Overlay {
    id: root
    panelName: "settings"
    dialog: true
    // A solid window, with the glass inside: Hyprland draws nothing behind it (plugins.lua, rules.lua).
    // Every section, in sidebar order and grouped under a label (settings.sidebar.<group>), after GNOME Settings. Network, Bluetooth, Displays and Sound show the views
    // of their quick panels, Appearance the Theming view; the others are built from SettingsSchema.js
    // (settings/OptionsSection.qml).
    // Labels as catalog keys, translated where shown: a translation reload would otherwise make a new array, and the
    // page Repeater below would rebuild every page visited so far (scroll, focus and half-typed values lost).
    readonly property var sections: Sections.sections
    // Names that open a tab of a section: the updates panel links to System → Updates.
    readonly property var sectionAliases: ({
            updates: ["system", "updates"],
            plugins: ["system", "plugins"]
        })
    readonly property var sectionNames: sections.map(entry => entry.name)
    readonly property var groupLabels: ({
            connections: I18n.tr("settings.sidebar.connections"),
            devices: I18n.tr("settings.sidebar.devices"),
            personalization: I18n.tr("settings.sidebar.personalization"),
            input: I18n.tr("settings.sidebar.input"),
            system: I18n.tr("settings.sidebar.system")
        })
    // The sidebar: each group's label, then its sections.
    readonly property var sidebarRows: {
        const rows = [];
        for (const entry of sections) {
            if (entry.unit && !Installed.has(entry.unit))
                continue;
            if (rows.length === 0 || rows[rows.length - 1].group !== entry.group)
                rows.push({
                    heading: true,
                    group: entry.group,
                    label: groupLabels[entry.group] ?? entry.group
                });
            rows.push(entry);
        }
        return rows;
    }
    // Up and down in the sidebar skip the labels; false at either end.
    function sidebarStep(step) {
        let index = sidebarRows.findIndex(row => !row.heading && row.name === section);
        do
            index += step;
        while (index >= 0 && index < sidebarRows.length && sidebarRows[index].heading);
        if (index < 0 || index >= sidebarRows.length)
            return false;
        showSection(sidebarRows[index].name, "");
        return true;
    }
    property string section: ShellState.recall("settings/section", "appearance")
    onSectionChanged: {
        ShellState.remember("settings/section", section);
        if (!visited.includes(section))
            visited = visited.concat([section]);
    }
    // Narrow screens show the sidebar or a section, not both; Back returns to the sidebar.
    readonly property bool compact: card.width < 820
    // Sections that show a view without a key footer (no keys of their own beyond Tab): the panel adds one with
    // the keys it handles there.
    readonly property var viewSections: ["network", "bluetooth", "displays", "sound", "assistant", "system"]
    property bool showingSidebar: false
    // The page of the section on screen, null until it is built.
    readonly property var page: pages.count > 0 ? pages.itemAt(sectionNames.indexOf(section))?.item ?? null : null
    // What the header covers of a page at rest: the pages scroll under it (their `covered`).
    readonly property int covered: 14 + header.height + 16
    // The sections shown before and after this one since the panel opened, for Back and Forward.
    property var past: []
    property var future: []
    // Back goes out of the details of a page first, then to the section before; on a narrow screen to the sidebar.
    readonly property bool canBack: compact || (page?.inDetails ?? false) || past.length > 0
    function back() {
        if (page?.goBack?.() ?? false)
            return;
        if (compact) {
            showingSidebar = true;
            (searching ? searchField : sidebar).forceActiveFocus();
        } else if (past.length > 0) {
            const after = [section].concat(future);
            const before = past.slice(0, -1);
            showSection(past[past.length - 1], "");
            past = before;
            future = after;
        }
    }
    function forward() {
        if (future.length === 0)
            return;
        const after = future.slice(1);
        showSection(future[0], "");
        future = after;
    }
    // The page of the Appearance section, for IPC (shell.qml theming()); set when it loads.
    property var appearance: null
    // A tab asked for before its section page existed.
    property string requestedTab: ""
    // Sections shown at least once: their pages stay loaded. The one it opens on counts too: onSectionChanged does
    // not run for the initial value, and its page would be rebuilt after the first switch. Written here and in
    // onSectionChanged, never from a Loader, so the active bindings below do not loop.
    property var visited: []
    Component.onCompleted: visited = [section]
    // The search: while it has text, the sidebar shows what matches (SettingsSearch.js), in the language shown and
    // among the sections shown.
    readonly property string query: searchField.text
    readonly property bool searching: query.trim() !== ""
    readonly property var searchResults: searching ? Search.find(Search.entries(key => I18n.tr(key), sidebarRows.filter(row => !row.heading)), query) : []
    // The result Up and Down are on, which Enter opens.
    property int searchCurrent: 0
    onQueryChanged: searchCurrent = 0

    // Ctrl+F, or / on the sidebar: the search field, its text selected to type over; on a narrow screen the
    // sidebar shows first.
    function focusSearch() {
        if (compact)
            showingSidebar = true;
        searchField.forceActiveFocus();
        searchField.selectAll();
    }
    function searchStep(step) {
        if (searchResults.length === 0)
            return;
        searchCurrent = Math.max(0, Math.min(searchResults.length - 1, searchCurrent + step));
        results.positionViewAtIndex(searchCurrent, ListView.Contain);
    }
    // A result: its section, with its tab, and for an option its row, scrolled to and made the current one. The
    // results stay, to try the next one; Esc clears them.
    function openResult(entry) {
        if (!entry)
            return;
        searchCurrent = Math.max(0, searchResults.indexOf(entry));
        showSection(entry.section, entry.tab);
        const page = pages.itemAt(sectionNames.indexOf(entry.section))?.item;
        if (entry.key !== "")
            page?.reveal?.(entry.key);
        else if (entry.section === "system")
            Qt.callLater(() => page?.focusItem?.forceActiveFocus());
    }
    // Esc clears the search first, then goes back inside a section (the details of a network), then closes.
    function escapePressed() {
        if (searchField.text !== "") {
            searchField.clear();
            return;
        }
        const page = pages.itemAt(sectionNames.indexOf(section))?.item;
        if (!(page?.goBack?.() ?? false))
            ShellState.close();
    }

    // A section by name, an unknown one falls back to the first. tab: a tab inside it (Appearance), "" for the
    // one it remembers.
    function showSection(name, tab) {
        // "section/tab" names a tab too (system/advanced, appearance/font).
        if (name.includes("/")) {
            tab = name.split("/")[1];
            name = name.split("/")[0];
        }
        const alias = sectionAliases[name];
        if (alias) {
            name = alias[0];
            tab = alias[1];
        }
        const next = sectionNames.includes(name) ? name : sectionNames[0];
        if (next !== section) {
            past = past.concat([section]);
            future = [];
        }
        section = next;
        showingSidebar = false;
        // Set above, so the page is loaded by now, unless the panel is being created: then the page takes the
        // tab when it loads (requestedTab).
        const item = pages.itemAt(sectionNames.indexOf(section))?.item;
        requestedTab = item ? "" : (tab ?? "");
        if (item && (section === "appearance" || section === "system"))
            item.open(tab ?? "");
        else
            Qt.callLater(() => pages.itemAt(sectionNames.indexOf(section))?.item?.focusItem?.forceActiveFocus());
    }
    // ShellState.openSection keeps the section asked for; another one asked while open moves there. A search left
    // from the last time is gone.
    onOpened: {
        searchField.clear();
        showSection(ShellState.recall("settings/section", section), "");
        past = [];
        future = [];
        revealRequested();
    }
    // An option the commands of the launcher asked for (ShellState "settings/reveal", services/Commands.qml): scrolled
    // to and selected once its page is there (a page loads with the panel, or a frame later).
    function revealRequested() {
        const key = ShellState.recall("settings/reveal", "");
        ShellState.remember("settings/reveal", "");
        if (key !== "")
            revealer.reveal(key);
    }
    Timer {
        id: revealer
        property string key: ""
        property int tries: 0
        interval: 50
        repeat: true
        function reveal(name) {
            key = name;
            tries = 0;
            restart();
        }
        onTriggered: {
            const page = pages.itemAt(root.sectionNames.indexOf(root.section))?.item;
            if (page?.reveal) {
                page.reveal(key);
                stop();
            } else if (++tries > 20) {
                stop();
            }
        }
    }
    closeOnEscape: false
    contentItem.Keys.onEscapePressed: root.escapePressed()
    Connections {
        target: ShellState
        function onSectionRequested(name, section) {
            if (name === root.panelName) {
                root.showSection(section, "");
                root.revealRequested();
            }
        }
    }
    // Ctrl+F: the search, from anywhere in the panel (text fields of the pages have no use for it).
    Shortcut {
        enabled: root.open
        sequence: "Ctrl+F"
        onActivated: root.focusSearch()
    }
    // The window: a solid sidebar and page, in two neutral colours of the theme, with the controls floating over them on
    // glass.
    Item {
        id: card
        // The cards on it take its colours (components/Panel.js).
        readonly property bool solidPanel: true
        readonly property real sideWidth: root.compact ? width : 268
        readonly property real radius: Theme.curve(26)
        anchors {
            horizontalCenter: parent.horizontalCenter
            verticalCenter: parent.verticalCenter
            verticalCenterOffset: -10
        }
        width: Math.min(Theme.dialogSettings, parent.width - 48)
        height: Math.min(852, parent.height - 96)
        RectangularShadow {
            anchors.fill: parent
            visible: !Theme.reduceEffects
            radius: card.radius
            offset.y: 30
            blur: 80
            color: Theme.light ? "#66000000" : "#8c000000"
        }
        // A press on the window is not one beside it.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }
        // Everything under the glass.
        Item {
            id: under
            anchors.fill: parent
            Rectangle {
                anchors.fill: parent
                radius: card.radius
                color: Theme.panelBody
            }
            // Sidebar: one row per section, or the results while searching.
            Rectangle {
                id: sidePane
                readonly property real covered: 74
                visible: !root.compact || root.showingSidebar
                width: card.sideWidth
                height: parent.height
                topLeftRadius: card.radius
                bottomLeftRadius: card.radius
                topRightRadius: root.compact ? card.radius : 0
                bottomRightRadius: topRightRadius
                color: Theme.panelSide
                Rectangle {
                    visible: !root.compact
                    anchors.right: parent.right
                    width: 1
                    height: parent.height
                    color: Theme.panelLine
                }
                Item {
                    anchors {
                        fill: parent
                        leftMargin: 14
                        rightMargin: 14
                    }
                ListView {
                    id: sidebar
                    anchors.fill: parent
                    visible: !root.searching
                    clip: true
                    readonly property real covered: sidePane.covered - 16
                    header: Item {
                        width: 1
                        height: sidebar.covered
                    }
                    footer: Item {
                        width: 1
                        height: 12
                    }
                    spacing: 2
                    model: root.sidebarRows
                    currentIndex: Math.max(0, root.sidebarRows.findIndex(row => !row.heading && row.name === root.section))
                    keyNavigationEnabled: false
                    highlightMoveDuration: Theme.motionNormal
                    Accessible.role: Accessible.List
                    Accessible.name: I18n.tr("settings.title")
                    // Up from the first section goes to the search.
                    Keys.onUpPressed: {
                        if (!root.sidebarStep(-1))
                            searchField.forceActiveFocus();
                    }
                    Keys.onDownPressed: root.sidebarStep(1)
                    // "/" starts a search; other keys stay with the list.
                    Keys.onPressed: event => {
                        if (event.text === "/") {
                            root.focusSearch();
                            event.accepted = true;
                        }
                    }
                    // A group label, or a section.
                    delegate: Item {
                        id: sidebarRow
                        required property var modelData
                        required property int index
                        width: sidebar.width
                        height: Theme.hit(38)
                        Text {
                            visible: sidebarRow.modelData.heading === true
                            anchors {
                                left: parent.left
                                leftMargin: 12
                                bottom: parent.bottom
                                bottomMargin: 6
                            }
                            // Only group rows have a label; section rows draw their ActionButton instead.
                            text: sidebarRow.modelData.label ?? ""
                            color: Theme.panelMuted
                            font.family: Theme.font
                            font.pixelSize: Theme.textSize(12)
                            font.weight: 650
                        }
                        ActionButton {
                            visible: sidebarRow.modelData.heading !== true
                            anchors.fill: parent
                            alignLeft: true
                            iconGap: 12
                            corner: Theme.curve(11)
                            font.pixelSize: Theme.textSize(14)
                            font.weight: highlighted ? 650 : 500
                            iconName: sidebarRow.modelData.icon ?? ""
                            text: I18n.tr(sidebarRow.modelData.labelKey)
                            highlighted: sidebarRow.modelData.name === root.section
                            // The list has the focus for its current section, not the button, unless Tab or a click gave it.
                            focusRing: activeFocus ? focusReason !== Qt.MouseFocusReason : sidebar.activeFocus && highlighted
                            onClicked: root.showSection(sidebarRow.modelData.name, "")
                        }
                    }
                }
                ListView {
                    id: results
                    visible: root.searching && root.searchResults.length > 0
                    anchors.fill: parent
                    clip: true
                    readonly property real covered: sidePane.covered
                    header: Item {
                        width: 1
                        height: results.covered
                    }
                    spacing: 2
                    model: root.searchResults
                    currentIndex: root.searchCurrent
                    keyNavigationEnabled: false
                    Accessible.role: Accessible.List
                    Accessible.name: I18n.tr("settings.search.results")
                    Keys.onUpPressed: root.searchStep(-1)
                    Keys.onDownPressed: root.searchStep(1)
                    delegate: ActionButton {
                        id: result
                        required property var modelData
                        required property int index
                        width: results.width
                        implicitWidth: results.width
                        implicitHeight: Math.max(Theme.hit(38), resultPath.implicitHeight + topPadding + bottomPadding)
                        alignLeft: true
                        text: modelData.path.join(" › ")
                        highlighted: index === root.searchCurrent
                        tone: "cursor"
                        onClicked: root.openResult(modelData)
                        contentItem: Item {
                            implicitHeight: resultPath.implicitHeight
                            Flow {
                                id: resultPath
                                anchors {
                                    left: parent.left
                                    right: parent.right
                                    verticalCenter: parent.verticalCenter
                                }
                                Repeater {
                                    model: result.modelData.path
                                    // One part of the path, and the separator after it but the last.
                                    Row {
                                        id: part
                                        required property string modelData
                                        required property int index
                                        readonly property bool last: index === result.modelData.path.length - 1
                                        Text {
                                            width: Math.min(implicitWidth, resultPath.width - (part.last ? 0 : separator.implicitWidth))
                                            text: part.modelData
                                            wrapMode: Text.Wrap
                                            color: part.index === 0 || part.last ? result.foreground : Theme.muted
                                            font: result.font
                                            textFormat: Text.PlainText
                                        }
                                        Text {
                                            id: separator
                                            visible: !part.last
                                            text: " › "
                                            color: Theme.muted
                                            font: result.font
                                            textFormat: Text.PlainText
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                    Text {
                        visible: root.searching && root.searchResults.length === 0
                        y: sidePane.covered
                        width: parent.width
                        leftPadding: 12
                        rightPadding: 12
                        text: I18n.tr("settings.search.noResults", [root.query.trim()])
                        wrapMode: Text.Wrap
                        color: Theme.panelMuted
                        font.family: Theme.font
                        font.pixelSize: Theme.textSize(12)
                        textFormat: Text.PlainText
                    }
                }
                TopFade {
                    height: 84
                    topLeftRadius: card.radius
                    topRightRadius: sidePane.topRightRadius
                    tone: Theme.panelSide
                }
            }
            // The chosen section.
            Item {
                id: pagePane
                visible: !root.compact || !root.showingSidebar
                x: root.compact ? 0 : card.sideWidth
                width: parent.width - x
                height: parent.height
                StackLayout {
                    anchors {
                        fill: parent
                        leftMargin: 20
                        rightMargin: 20
                        // A page without a header of its own to scroll under starts below this one.
                        topMargin: root.page?.scrollsUnder ? 0 : root.covered
                        bottomMargin: hints.visible ? hints.height + 24 : root.page?.scrollsUnder ? 0 : 16
                    }
                    currentIndex: root.sectionNames.indexOf(root.section)
                    // One page per section, in sidebar order, built the first time it shows.
                    Repeater {
                    id: pages
                    model: root.sections
                    Loader {
                        id: page
                        required property var modelData
                        // This section is on screen: its view scans, polls and lists only then.
                        readonly property bool shownHere: root.open && root.section === modelData.name && (!root.compact || !root.showingSidebar)
                        // Built the first time it shows, then kept (root.visited, set outside this binding).
                        active: root.visited.includes(modelData.name) || root.section === modelData.name
                        onLoaded: {
                            if (modelData.name === "appearance")
                                root.appearance = item;
                            if (root.section === modelData.name && item.open) {
                                item.open(root.requestedTab);
                                root.requestedTab = "";
                            }
                        }
                        sourceComponent: ({
                                appearance: appearanceView,
                                network: networkView,
                                bluetooth: bluetoothView,
                                displays: displaysView,
                                sound: soundView,
                                assistant: assistantView,
                                system: systemView,
                                keyboard: keyboardView,
                                apps: appsView,
                                power: powerView,
                                privacy: privacyView
                            })[modelData.name] ?? optionsView
                        // Appearance: the theme, wallpaper, font, icons and cursors (panels/theming).
                        Component {
                            id: appearanceView
                            ThemingView {
                                covered: root.covered
                                active: root.open && root.section === "appearance" && (!root.compact || !root.showingSidebar)
                            }
                        }
                        // Network: the title follows the network whose details are open, with Back to the list.
                        Component {
                            id: networkView
                            ColumnLayout {
                                readonly property Item focusItem: network.focusItem
                                readonly property bool inDetails: network.inDetails
                                    readonly property string headerTitle: network.inDetails ? network.title : I18n.tr(page.modelData.labelKey)
                                function goBack() {
                                    return network.goBack();
                                }
                                spacing: 14
                                NetworkView {
                                    id: network
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    shown: page.shownHere
                                }
                            }
                        }
                        Component {
                            id: bluetoothView
                            ColumnLayout {
                                readonly property Item focusItem: bluetooth.focusItem
                                spacing: 14
                                BluetoothView {
                                    id: bluetooth
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    shown: page.shownHere
                                }
                            }
                        }
                        Component {
                            id: displaysView
                            ColumnLayout {
                                readonly property Item focusItem: displays.focusItem
                                spacing: 14
                                DisplayView {
                                    id: displays
                                    Layout.fillWidth: true
                                    shown: page.shownHere
                                }
                                MonitorSettings {
                                    shown: page.shownHere
                                }
                                Item {
                                    Layout.fillHeight: true
                                }
                            }
                        }
                        Component {
                            id: soundView
                            ColumnLayout {
                                readonly property Item focusItem: sound.focusItem
                                spacing: 14
                                AudioView {
                                    id: sound
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                }
                            }
                        }
                        Component {
                            id: assistantView
                            ColumnLayout {
                                readonly property Item focusItem: assistant.focusItem
                                readonly property bool scrollsUnder: true
                                spacing: 14
                                // Taller than the panel with every agent listed: it scrolls, clear of the key footer.
                                ScrollView {
                                    id: assistantScroll
                                    // components/FocusReveal.qml
                                    readonly property real covered: root.covered
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    clip: true
                                    contentWidth: availableWidth
                                    ColumnLayout {
                                        width: assistantScroll.availableWidth
                                        spacing: 14
                                        Item {
                                            implicitHeight: root.covered - 14
                                        }
                                        AgentView {
                                            id: assistant
                                            Layout.fillWidth: true
                                            shown: page.shownHere
                                        }
                                        AgentsGroup {}
                                        AssistantLanguage {}
                                    }
                                }
                            }
                        }
                        // System: About, Updates and Advanced, as tabs.
                        Component {
                            id: systemView
                            SystemView {
                                covered: root.covered
                                shown: page.shownHere
                            }
                        }
                        // Keyboard: the on-screen keyboard options, then the layout and personal shortcuts.
                        Component {
                            id: keyboardView
                            OptionsSection {
                                section: page.modelData.name
                                covered: root.covered
                                KeyboardHyprland {}
                            }
                        }
                        // Apps: what the shortcuts of the terminal, browser, password manager and file manager open.
                        Component {
                            id: appsView
                            OptionsSection {
                                section: page.modelData.name
                                covered: root.covered
                                AppsView {}
                            }
                        }
                        // Power: the battery warnings, then the power profile of the battery panel.
                        Component {
                            id: powerView
                            OptionsSection {
                                section: page.modelData.name
                                covered: root.covered
                                PowerProfileGroup {}
                            }
                        }
                        // Privacy: the schema options, with how many apps the launch history holds and its Clear
                        // in the Launcher card.
                        Component {
                            id: privacyView
                            OptionsSection {
                                section: page.modelData.name
                                covered: root.covered
                                groupRows: ({
                                        launcher: launchHistoryRow
                                    })
                                FingerprintGroup {}
                            }
                        }
                        Component {
                            id: launchHistoryRow
                            RowLayout {
                                spacing: 14
                                Text {
                                    Layout.fillWidth: true
                                    text: Apps.remembered > 0 ? I18n.plural("settings.launchHistory.count.one", "settings.launchHistory.count.other", Apps.remembered) : I18n.tr("settings.launchHistory.none")
                                    wrapMode: Text.WordWrap
                                    color: Theme.muted
                                    font.family: Theme.font
                                    font.pixelSize: Theme.textSize(12)
                                }
                                ActionButton {
                                    outlined: true
                                    enabled: Apps.remembered > 0
                                    text: I18n.tr("settings.launchHistory.clear")
                                    onClicked: Apps.clearHistory()
                                }
                            }
                        }
                        Component {
                            id: optionsView
                            OptionsSection {
                                section: page.modelData.name
                                covered: root.covered
                            }
                        }
                    }
                    }
                }
                // The keys the panel handles on the sections that show a view with none of its own (the option pages
                // and Appearance list these with theirs). Esc goes back from the details of a network first.
                KeyHints {
                    id: hints
                    caps: false
                    anchors {
                        left: parent.left
                        right: parent.right
                        bottom: parent.bottom
                        leftMargin: 20
                        rightMargin: 20
                        bottomMargin: 14
                    }
                    visible: !Tablet.active && root.viewSections.includes(root.section)
                    hints: root.page?.inDetails ? I18n.tr("settings.pageDetailsHint") : I18n.tr("settings.pageHint")
                }
                TopFade {
                    height: 40
                    topLeftRadius: root.compact ? card.radius : 0
                    topRightRadius: card.radius
                    tone: Theme.panelBody
                }
            }
        }
        // What the glass bends: the top of the window, where the floating controls are.
        ShaderEffectSource {
            id: underTop
            visible: false
            live: root.visible && Theme.lens
            sourceItem: Theme.lens ? under : null
            sourceRect: Qt.rect(0, 0, under.width, root.covered + 40)
            textureSize: Qt.size(Math.ceil(sourceRect.width * Screen.devicePixelRatio), Math.ceil(sourceRect.height * Screen.devicePixelRatio))
            mipmap: true
        }
        Rectangle {
            anchors.fill: parent
            radius: card.radius
            color: "transparent"
            border.width: 1
            border.color: Theme.panelEdge
        }
        GlassLens {
            id: searchGlass
            under: underTop
            visible: sidePane.visible
            x: 14
            y: 14
            width: (root.compact ? closeSide.x - 12 : card.sideWidth - 14) - x
            height: Theme.hit(44)
            blur: 6
            shadow: 0.16
            SearchInput {
                id: searchField
                anchors.fill: parent
                placeholderText: I18n.tr("settings.search.placeholder")
                // Up and down pick a result; with nothing typed, down goes to the sections.
                Keys.onUpPressed: root.searchStep(-1)
                Keys.onDownPressed: {
                    if (root.searching)
                        root.searchStep(1);
                    else
                        sidebar.forceActiveFocus();
                }
                Keys.onEscapePressed: root.escapePressed()
                onAccepted: root.openResult(root.searchResults[root.searchCurrent])
            }
        }
        SettingsHeader {
            id: header
            under: underTop
            visible: pagePane.visible
            x: pagePane.x + 20
            y: 14
            width: pagePane.width - 40
            title: root.page?.headerTitle ?? I18n.tr(root.sections[root.sectionNames.indexOf(root.section)]?.labelKey ?? "settings.title")
            tabs: root.page?.headerTabs ?? []
            tab: root.page?.headerTab ?? ""
            canBack: root.canBack
            canForward: root.future.length > 0
            onBack: root.back()
            onForward: root.forward()
            onTabChosen: name => root.page?.showTab(name)
            onClosed: ShellState.close()
        }
        // Close on the sidebar alone (narrow screens), where the header of the page is hidden.
        GlassLens {
            id: closeSide
            under: underTop
            visible: root.compact && root.showingSidebar
            x: card.width - 14 - width
            y: 14
            width: Theme.hit(44)
            height: width
            blur: 6
            shadow: 0.16
            ActionButton {
                anchors.fill: parent
                leftPadding: 0
                rightPadding: 0
                corner: Theme.curve(height / 2)
                iconName: "close"
                iconSize: 18
                tooltip: I18n.tr("common.close")
                onClicked: ShellState.close()
            }
        }
    }
}

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import ".."
import "../components"
import "../services"
import "../services/LauncherRank.js" as Rank
import "launcher"

// Like the Spotlight of macOS. Home is a search field with a round button per main category beside it: opening
// spreads them from the middle. Typing takes the buttons away and the field grows down into the list of results; a
// category opens the same list, Applications a grid of its own under the field.
Overlay {
    id: root
    // The field spreads by itself: no scale from the centre as in other dialogs.
    motionScale: Scale {}
    panelName: "launcher"
    // Its own blur rule, which leaves out its shadow (LauncherShadow).
    layerName: "desktop-launcher"
    dialog: true
    // Entry whose pin menu is open; null when closed.
    property var menuEntry: null
    property point menuOrigin: Qt.point(0, 0)
    // Entries of the desktop that need a profile: shown only with it installed (services/Installed.qml).
    readonly property var appUnits: ({
            "desktop-ai": "assistant",
            "desktop-radio": "radio"
        })
    // The launch history (empty when Settings → Privacy turns it off) and the time it is scored at, both taken when
    // the launcher opens: a launch from it does not reorder the rows while it fades out.
    property var history: ({})
    property real now: 0
    // Best match first, then the apps used most lately, then by name (services/LauncherRank.js).
    readonly property var appResults: Rank.rank(DesktopEntries.applications.values.filter(e => !e.noDisplay && !Config.launcherHidden.includes(e.id) && (!appUnits[e.id] || Installed.has(appUnits[e.id]))), query, history, now)
    // What the launcher shows (services/Commands.qml, commands.json): route is the category open, "" the first
    // level; Alt held shows the stand-ins of the commands that have one.
    property string route: ""
    property bool alt: false
    readonly property var routeEntry: Commands.find(route)
    // The Apps category: the apps, as the launcher listed them before the commands.
    readonly property bool inApps: routeEntry?.rows === "apps"
    // The Files category: the names and contents of the files (LauncherSearch.contents).
    readonly property bool inFiles: routeEntry?.rows === "files"
    // The Clipboard category: the history (services/Clipboard.qml), to copy from, delete, pause and clear.
    readonly property bool inClipboard: routeEntry?.rows === "clipboard"
    property bool confirmClear: false
    Binding {
        target: Clipboard
        property: "inLauncher"
        value: root.open && root.inClipboard
    }
    readonly property bool home: route === "" && search.text === ""
    // The categories with a button, by id in commands.json; one hidden there has none. The others are found by
    // typing, and open with desktop-shell commands ID.
    readonly property var pills: ["apps", "files", "clipboard", "toggles", "system"].map(id => Commands.entriesOf("").find(entry => entry.id === id)).filter(entry => entry)
    // The button the arrows are on, -1 while the field has them.
    property int pill: -1
    property int hoveredPill: -1
    readonly property var namedPill: pills[pill] ?? pills[hoveredPill] ?? null
    // The apps used most lately, above the grid.
    readonly property var suggestedApps: query !== "" ? [] : appResults.filter(entry => Rank.score(history[entry.id], now) > 0)
    readonly property var gridApps: query !== "" ? appResults : appResults.slice().sort((a, b) => Rank.byName(a.name, b.name))
    readonly property string query: search.text.trim()
    // The categories the launcher is in, before the field: "System › Power profile".
    readonly property string crumb: route === "" ? "" : Commands.model.order.filter(id => route === id || route.startsWith(id + ".")).map(id => Commands.label(Commands.find(id))).join(" › ")
    function appItem(entry, note) {
        return {
            key: "app:" + entry?.id,
            kind: "app",
            entry: entry,
            note: note ?? ""
        };
    }
    function commandItem(entry, note) {
        const shown = Commands.variant(entry, alt);
        return {
            key: "command:" + entry.id,
            kind: "command",
            entry: shown,
            // A stand-in says what it replaces.
            note: shown !== entry ? Commands.label(entry) : note
        };
    }
    // Each row has a key, so results that arrive later (files, a calculation) are inserted around the selected
    // row instead of rebuilding the list, which moved the selection to the first row.
    readonly property var results: {
        // The grid lists the apps; home lists nothing.
        if (inApps || home)
            return [];
        if (inClipboard)
            return Clipboard.matching(query).map(clip => ({
                        key: "clip:" + clip.id,
                        kind: "clip",
                        clip: clip
                    }));
        if (inFiles)
            return LauncherSearch.contents.map(file => ({
                        key: "found:" + file.path,
                        kind: "file",
                        path: file.path,
                        folder: file.folder === true,
                        detail: file.snippet || file.path.split("/").slice(0, -1).join("/").replace(Quickshell.env("HOME"), "~")
                    }));
        if (query === "") {
            if (routeEntry && routeEntry.rows)
                return Commands.rows(routeEntry).map(entry => commandItem(entry, ""));
            // A category, the first level included: its entries in the order of commands.json, always the same.
            return Commands.entriesOf(route).map(entry => commandItem(entry, ""));
        }
        // Searching: the commands under the category; on the first level the apps too, all by how well they match
        // (an app before a command that matches as well), then a calculation first and files last.
        const found = Commands.matches(query, route).map((match, index) => ({
                    tier: match.tier,
                    kind: 1,
                    index: index,
                    item: commandItem(match.entry, Commands.path(match.entry))
                }));
        if (route === "") {
            const appsLabel = I18n.tr("commands.apps.title");
            appResults.forEach((entry, index) => found.push({
                    tier: Rank.tier(entry, query),
                    kind: 0,
                    index: index,
                    item: appItem(entry, appsLabel)
                }));
        }
        found.sort((a, b) => a.tier - b.tier || a.kind - b.kind || a.index - b.index);
        const rows = found.map(match => match.item);
        if (route !== "")
            return rows;
        return (LauncherSearch.calc !== "" ? [{
                    key: "calc",
                    kind: "calc",
                    text: LauncherSearch.calc
                }] : []).concat(rows).concat(LauncherSearch.files.map(path => ({
                    key: "file:" + path,
                    kind: "file",
                    path: path
                })));
    }
    onOpened: {
        history = Config.launcherHistory ? Apps.launches : {};
        now = Date.now();
        closeMenu();
        alt = false;
        confirmClear = false;
        showRoute(ShellState.recall("launcher/commands", ""));
        // What was typed in the overview, which opened it (services/Overview.qml).
        search.text = ShellState.recall("launcher/text", "");
        // A recreated panel starts with an empty field, so clear() emits no textChanged: reset the shared search too.
        ask();
        start();
        search.forceActiveFocus();
    }
    Connections {
        target: ShellState
        function onLauncherTyped(text) {
            search.insert(search.length, text);
        }
    }
    // What is typed goes to the search of the view: calculations and file names on the first level, names and
    // contents in Files.
    function ask() {
        LauncherSearch.query = route === "" ? search.text : "";
        LauncherSearch.contentQuery = inFiles ? search.text : "";
    }
    onRouteChanged: {
        ask();
        confirmClear = false;
        ShellState.remember("launcher/route", route);
    }
    // The selection back at the start. It stays on the first row while results come in above it (a calculation, a
    // better match), until the arrows move it.
    property bool moved: false
    onResultsChanged: Qt.callLater(settle)
    function settle() {
        if (!moved)
            apps.currentIndex = 0;
    }
    function select(index) {
        moved = true;
        apps.currentIndex = Math.max(0, Math.min(apps.count - 1, index));
    }
    function start() {
        moved = false;
        pill = -1;
        apps.currentIndex = 0;
        grid.item?.reset();
    }
    // Opens on a category (desktop-shell commands ID), the first level for "" or one that does not exist.
    function showRoute(category) {
        route = Commands.find(category) ? category : "";
        Commands.prepare(routeEntry);
    }
    // The request is read at every opening signal (a panel created open gets two) and dropped once it closes.
    onOpenChanged: if (!open) {
        ShellState.remember("launcher/commands", null);
        ShellState.remember("launcher/text", null);
    }
    Connections {
        target: ShellState
        function onCommandsRequested() {
            root.showRoute(ShellState.recall("launcher/commands", ""));
            search.clear();
            root.start();
            search.forceActiveFocus();
        }
    }
    // Into a category; the rows of a provider open on the one in use.
    function enter(entry) {
        if (!entry)
            return;
        route = entry.id;
        Commands.prepare(entry);
        search.clear();
        start();
        Qt.callLater(() => select(results.findIndex(item => item.entry?.current)));
    }
    // Esc in a category goes up a level; on the first level it closes (components/Overlay.qml).
    function goBack() {
        // First out of the question to clear the clipboard.
        if (confirmClear) {
            confirmClear = false;
            return true;
        }
        if (route === "")
            return false;
        up();
        return true;
    }
    // Up a level, with the category left behind selected (home: its button).
    function up() {
        const left = route;
        route = routeEntry?.parent ?? "";
        search.clear();
        start();
        if (route === "")
            pill = pills.findIndex(entry => entry.id === left);
        else
            Qt.callLater(() => select(results.findIndex(item => item.entry?.id === left)));
    }
    function launch(item) {
        if (!item || item.kind === "app" && !item.entry)
            return;
        if (item.kind === "command") {
            if (Commands.opens(item.entry))
                enter(item.entry);
            else
                Commands.run(item.entry);
            return;
        }
        // The launcher closes once it is copied (Clipboard).
        if (item.kind === "clip") {
            Clipboard.act("copy", item.clip.id);
            return;
        }
        if (item.kind === "calc")
            LauncherSearch.copy(item.text);
        else if (item.kind === "file")
            LauncherSearch.open(item.path);
        else
            Apps.launch(item.entry);
        ShellState.close();
    }
    function togglePin(entry) {
        if (!entry)
            return;
        if (Dock.isPinned(entry.id))
            Dock.unpin(entry.id);
        else
            Dock.pin(entry.id);
    }
    function openMenu(entry, item, position) {
        menuEntry = entry;
        menuOrigin = item.mapToItem(contentItem, position.x, position.y);
        pinMenu.forceActiveFocus();
    }
    function closeMenu() {
        menuEntry = null;
        search.forceActiveFocus();
    }
    // The keys of the search field, which keeps the focus throughout. True when the key was used here.
    function pressed(key, modifiers) {
        const control = (modifiers & Qt.ControlModifier) !== 0;
        if (control && key >= Qt.Key_1 && key < Qt.Key_1 + pills.length) {
            enter(pills[key - Qt.Key_1]);
            return true;
        }
        if (control && key === Qt.Key_P) {
            togglePin(inApps ? grid.item?.entry() : results[apps.currentIndex]?.kind === "app" ? results[apps.currentIndex].entry : null);
            return true;
        }
        if (home) {
            if (key === Qt.Key_Right || key === Qt.Key_Tab || key === Qt.Key_Down && pill < 0)
                pill = Math.min(pills.length - 1, pill + 1);
            else if (key === Qt.Key_Left || key === Qt.Key_Backtab)
                pill = Math.max(-1, pill - 1);
            else if (key === Qt.Key_Up)
                pill = -1;
            else
                return false;
            return true;
        }
        if (key === Qt.Key_Backspace && search.text === "") {
            up();
            return true;
        }
        if (inApps) {
            if (key === Qt.Key_Left || key === Qt.Key_Right)
                grid.item?.move(key === Qt.Key_Left ? -1 : 1, 0);
            else if (key === Qt.Key_Up || key === Qt.Key_Down)
                grid.item?.move(0, key === Qt.Key_Up ? -1 : 1);
            else if (key === Qt.Key_Tab || key === Qt.Key_Backtab)
                grid.item?.turn(key === Qt.Key_Tab ? 1 : -1);
            else
                return false;
            return true;
        }
        const current = results[apps.currentIndex];
        const opens = !!current && current.kind === "command" && Commands.opens(current.entry);
        if (current?.kind === "clip" && key === Qt.Key_Delete && search.cursorPosition === search.text.length)
            Clipboard.act("delete", current.clip.id);
        else if (key === Qt.Key_Down)
            select(apps.currentIndex + 1);
        else if (key === Qt.Key_Up)
            select(apps.currentIndex - 1);
        else if (key === Qt.Key_Tab || key === Qt.Key_Right && search.cursorPosition === search.text.length && opens) {
            // Into the category selected.
            if (opens)
                enter(current.entry);
        } else if (key === Qt.Key_Left && search.text === "")
            up();
        else
            return false;
        return true;
    }
    // 0: everything in a circle in the middle; 1: spread along the width. It starts at 0 and is bound once the
    // panel is there, so one created open spreads too.
    property real spread: 0
    Component.onCompleted: spread = Qt.binding(() => open ? 1 : 0)
    Behavior on spread {
        NumberAnimation {
            // Longer than the fade of the overlay and slow at first, or most of it would pass while still faint.
            duration: root.open ? Theme.motionSlow * 1.4 : Theme.motionFast
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.open ? [0.3, 0, 0.1, 1, 1, 1] : Theme.easeIn
        }
    }
    LauncherShadow {
        anchors.fill: parent
        // The buttons first: the shapes keep their order as buttons come and go.
        shapes: Array.from({
            length: buttons.count
        }, (_, index) => buttons.itemAt(index)).concat([card, gridCard])
    }
    Item {
        id: board
        anchors.fill: parent
        readonly property int size: Theme.hit(60)
        readonly property int gap: 12
        // The field stays at this height whatever opens below it.
        readonly property int fieldTop: Math.max(Theme.barReserved + 16, Math.round(height * 0.274))
        readonly property real room: Math.max(size, height - fieldTop - size - 32)
        readonly property real pillsWidth: root.pills.length * (size + gap)
        // The width of the field in each view, and whether the buttons are there: both animate between views, not
        // while the launcher spreads.
        property real fieldWidth: Math.min(root.home || root.inApps ? 560 : 660, width - 48 - (root.home ? pillsWidth : 0))
        property real pillsShown: root.home ? 1 : 0
        readonly property bool settled: root.spread > 0.5
        readonly property real pillsSpan: pillsWidth * pillsShown * root.spread
        readonly property real groupWidth: size + Math.max(0, fieldWidth - size) * root.spread + pillsSpan
        Behavior on fieldWidth {
            enabled: board.settled
            NumberAnimation {
                duration: Theme.motionNormal
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.easeOut
            }
        }
        Behavior on pillsShown {
            enabled: board.settled
            NumberAnimation {
                duration: Theme.motionNormal
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.easeOut
            }
        }
        // The buttons come out from behind the field, under it while they do.
        Repeater {
            id: buttons
            model: root.pills
            LauncherPill {
                id: button
                required property var modelData
                required property int index
                readonly property real shown: board.pillsShown * root.spread
                iconName: modelData.icon ?? ""
                label: Commands.label(modelData)
                current: root.pill === index
                width: board.size
                height: board.size
                x: card.x + card.width + board.pillsSpan * (index + 1) / root.pills.length - width
                y: board.fieldTop
                scale: 0.6 + 0.4 * shown
                opacity: shown
                visible: shown > 0.01
                enabled: root.home
                onChosen: root.enter(modelData)
                onHoveredChanged: {
                    if (hovered)
                        root.hoveredPill = index;
                    else if (root.hoveredPill === index)
                        root.hoveredPill = -1;
                }
            }
        }
        Card {
            id: card
            // The list below the field, once something is typed or a category is open.
            readonly property bool listed: !root.home && !root.inApps
            readonly property real wanted: listed ? Math.min(board.room, list.implicitHeight) : 0
            property real unfolded: wanted
            x: (board.width - board.groupWidth) / 2
            y: board.fieldTop
            width: board.groupWidth - board.pillsSpan
            height: board.size + unfolded
            radius: Theme.curve(board.size / 2)
            Behavior on unfolded {
                enabled: board.settled
                NumberAnimation {
                    duration: Theme.motionNormal
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.easeOut
                }
            }
            RowLayout {
                x: Theme.hit(22)
                width: parent.width - x - 14
                height: board.size
                opacity: root.spread
                spacing: 14
                // The view open: its icon, and the way back up.
                Icon {
                    Layout.preferredWidth: Theme.hit(22)
                    Layout.preferredHeight: Theme.hit(22)
                    name: root.route === "" ? "search" : Commands.find(root.route.split(".")[0])?.icon ?? "search"
                    color: root.route === "" ? Theme.text : Theme.accent
                    TapHandler {
                        enabled: root.route !== ""
                        onTapped: root.up()
                    }
                }
                // Deeper in a category, where that is; a click goes up a level.
                Rectangle {
                    visible: root.route.includes(".")
                    Layout.maximumWidth: 260
                    implicitWidth: crumbText.implicitWidth + 20
                    implicitHeight: Theme.hit(30)
                    radius: Theme.corner(8)
                    color: Theme.accent
                    Text {
                        id: crumbText
                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, parent.width - 20)
                        text: root.crumb
                        elide: Text.ElideLeft
                        color: Theme.accentText
                        font.family: Theme.font
                        font.pixelSize: Theme.textSize(13)
                        font.weight: Font.DemiBold
                    }
                    TapHandler {
                        onTapped: root.up()
                    }
                }
                InputField {
                    id: search
                    Layout.fillWidth: true
                    leftPadding: 0
                    rightPadding: 4
                    background: null
                    font.pixelSize: Theme.textSize(18)
                    font.weight: Font.Medium
                    // Home: the name of the button the keyboard or the pointer is on.
                    placeholderText: root.home && root.namedPill ? Commands.label(root.namedPill) : root.inFiles ? I18n.tr("launcher.filesPlaceholder") : root.inClipboard ? I18n.tr("clipboard.searchPlaceholder") : root.route.includes(".") ? I18n.tr("launcher.commandsPlaceholder") : root.route !== "" ? Commands.label(root.routeEntry) : I18n.tr("launcher.searchPlaceholder")
                    Accessible.name: placeholderText
                    onTextChanged: {
                        root.start();
                        root.ask();
                    }
                    onAccepted: {
                        if (root.home)
                            root.enter(root.pills[root.pill] ?? null);
                        else if (root.inApps)
                            root.launch(root.appItem(grid.item?.entry() ?? null));
                        else
                            root.launch(root.results[apps.currentIndex]);
                    }
                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_Alt)
                            root.alt = true;
                        else
                            event.accepted = root.pressed(event.key, event.modifiers);
                    }
                    Keys.onReleased: event => {
                        if (event.key === Qt.Key_Alt)
                            root.alt = false;
                    }
                }
                PanelIconButton {
                    visible: root.inClipboard
                    focusPolicy: Qt.NoFocus
                    iconName: Clipboard.paused ? "play" : "pause"
                    tooltip: I18n.tr(Clipboard.paused ? "clipboard.resume" : "clipboard.pause")
                    enabled: Config.clipboardEnabled
                    onClicked: Clipboard.paused = !Clipboard.paused
                }
                PanelIconButton {
                    visible: root.inClipboard
                    focusPolicy: Qt.NoFocus
                    iconName: "trash"
                    tooltip: I18n.tr("clipboard.clearHistory")
                    enabled: !Clipboard.busy && Clipboard.entries.length > 0
                    onClicked: root.confirmClear = !root.confirmClear
                }
            }
            // The list unrolls under the field: it has its full height at once, and the card uncovers it.
            Item {
                y: board.size
                width: parent.width
                height: card.unfolded
                clip: true
                visible: height > 0
                ColumnLayout {
                    id: list
                    readonly property real chrome: line.height + footer.implicitHeight + 2 * spacing + 16
                    readonly property real rows: root.results.reduce((sum, item) => sum + Theme.hit(item.detail || item.clip?.image ? 54 : 40) + apps.spacing, 0)
                    x: 14
                    width: parent.width - 2 * x
                    height: implicitHeight
                    spacing: 10
                    Rectangle {
                        id: line
                        Layout.fillWidth: true
                        implicitHeight: 1
                        color: Theme.stroke
                    }
                    ListView {
                        id: apps
                        Layout.fillWidth: true
                        // Nine rows at most, fewer on a low screen; the message when there are none.
                        Layout.preferredHeight: Math.max(0, Math.min(root.results.length > 0 ? list.rows : Theme.hit(56), 9 * Theme.hit(44), board.room - list.chrome))
                        clip: true
                        spacing: 4
                        // The selection glides between rows instead of jumping.
                        highlight: Rectangle {
                            radius: Theme.corner(11)
                            color: Theme.selection
                        }
                        highlightMoveDuration: root.moved ? Theme.motionNormal : 0
                        highlightMoveVelocity: -1
                        highlightResizeDuration: 0
                        model: ScriptModel {
                            values: root.results
                            objectProp: "key"
                        }
                        delegate: LauncherRow {
                            id: row
                            width: apps.width
                            current: apps.currentIndex === index
                            detail: modelData.detail ?? ""
                            onLaunched: root.launch(modelData)
                            onDeleted: Clipboard.act("delete", modelData.clip.id)
                            onMenuRequested: position => {
                                root.select(index);
                                root.openMenu(entry, row, position);
                            }
                        }
                        ScrollBar.vertical: ScrollBar {}
                        Text {
                            anchors.centerIn: parent
                            width: Math.min(implicitWidth, parent.width)
                            wrapMode: Text.WordWrap
                            visible: apps.count === 0 && !root.home
                            text: I18n.tr(root.inFiles && root.query.length < LauncherSearch.contentMinimum ? "launcher.filesStart" : root.inFiles && LauncherSearch.searching ? "launcher.searching" : root.inClipboard && root.query === "" ? "clipboard.empty" : root.query !== "" ? "launcher.noResults" : "launcher.noCommands")
                            color: Theme.muted
                            font.family: Theme.font
                            font.pixelSize: Theme.textSize(13)
                        }
                    }
                    ColumnLayout {
                        id: footer
                        Layout.fillWidth: true
                        Layout.bottomMargin: 16
                        RowLayout {
                            visible: root.confirmClear
                            Text {
                                Layout.fillWidth: true
                                text: I18n.tr("clipboard.confirmClear")
                                color: Theme.text
                                font.family: Theme.font
                                font.pixelSize: Theme.textSize(13)
                            }
                            ActionButton {
                                focusPolicy: Qt.NoFocus
                                text: I18n.tr("common.delete")
                                destructive: true
                                onClicked: {
                                    Clipboard.act("clear");
                                    root.confirmClear = false;
                                }
                            }
                            ActionButton {
                                focusPolicy: Qt.NoFocus
                                outlined: true
                                text: I18n.tr("common.cancel")
                                onClicked: root.confirmClear = false
                            }
                        }
                        // What went wrong with the clipboard, or why nothing is collected.
                        Text {
                            visible: root.inClipboard && text !== ""
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            text: Clipboard.error || (!Config.clipboardEnabled ? I18n.tr("clipboard.disabled") : Clipboard.paused ? I18n.tr("clipboard.paused") : "")
                            textFormat: Text.PlainText
                            color: Clipboard.error ? Theme.dangerText : Theme.muted
                            font.family: Theme.font
                            font.pixelSize: Theme.textSize(12)
                        }
                        KeyHints {
                            visible: !root.confirmClear && !(root.inClipboard && Tablet.active)
                            // Touch has no arrows, Enter or Ctrl+P: the gestures instead.
                            hints: I18n.tr(Tablet.active ? "launcher.touchHint" : root.inFiles ? "launcher.filesHint" : root.inClipboard ? "launcher.clipboardHint" : "launcher.commandsHint")
                        }
                    }
                }
            }
        }
        // Applications: a card of its own under the field, wider than it.
        Card {
            id: gridCard
            property real shown: root.inApps ? 1 : 0
            // As tall as the apps found, up to the room there is.
            property real full: Math.min(board.room - board.gap, 580, grid.item ? grid.item.wanted + gridHints.implicitHeight + 48 : 580)
            Behavior on full {
                enabled: gridCard.shown === 1
                NumberAnimation {
                    duration: Theme.motionNormal
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.easeOut
                }
            }
            anchors.horizontalCenter: parent.horizontalCenter
            y: board.fieldTop + board.size + board.gap
            width: Math.min(800, parent.width - 48)
            height: full * (0.3 + 0.7 * shown)
            radius: card.radius
            visible: shown > 0
            opacity: shown * root.spread
            Behavior on shown {
                NumberAnimation {
                    duration: Theme.motionNormal
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.easeOut
                }
            }
            Item {
                anchors {
                    fill: parent
                    margins: 18
                }
                clip: true
                ColumnLayout {
                    width: parent.width
                    height: gridCard.full - 36
                    spacing: 12
                    Loader {
                        id: grid
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        active: gridCard.visible
                        sourceComponent: AppsGrid {
                            entries: root.gridApps
                            suggested: root.suggestedApps
                            searching: root.query !== ""
                            onLaunched: entry => root.launch(root.appItem(entry))
                            onMenuRequested: (entry, item, position) => root.openMenu(entry, item, position)
                        }
                    }
                    KeyHints {
                        id: gridHints
                        hints: I18n.tr(Tablet.active ? "launcher.touchHint" : "launcher.navigationHint")
                    }
                }
            }
        }
    }
    // A click beside the pin menu closes only the menu.
    MouseArea {
        anchors.fill: parent
        visible: root.menuEntry !== null
        acceptedButtons: Qt.AllButtons
        onPressed: root.closeMenu()
    }
    PopupMenu {
        id: pinMenu
        visible: root.menuEntry !== null
        x: Math.max(6, Math.min(root.menuOrigin.x, parent.width - width - 6))
        y: Math.max(6, Math.min(root.menuOrigin.y, parent.height - height - 6))
        entries: root.menuEntry ? [
            {
                kind: "heading",
                text: root.menuEntry.name
            },
            {
                text: I18n.tr(Dock.isPinned(root.menuEntry.id) ? "dock.menu.unpin" : "dock.menu.pin"),
                action: () => root.togglePin(root.menuEntry)
            }
        ] : []
        onTriggered: root.closeMenu()
        onDismissed: root.closeMenu()
    }
}

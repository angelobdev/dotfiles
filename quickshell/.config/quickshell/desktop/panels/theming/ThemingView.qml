import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../.."
import "../../components"
import "../../services"

// Appearance: the theme, wallpaper, font, icons and cursors tabs, the glass and store pages, and the restart
// banner. Settings shows it as a section (panels/SettingsPanel.qml); its pages call back through `panel`.
ColumnLayout {
    id: root
    // The section title, shown above the tab chips.
    property string title: ""
    // What floats over the top of the page in Settings, with the title and the tabs: the theme page scrolls under it.
    property real covered: 0
    readonly property bool scrollsUnder: true
    readonly property string headerTab: shownTab
    readonly property var headerTabs: [
        {
            name: "theme",
            label: I18n.tr("theming.tabs.theme")
        },
        {
            name: "layout",
            label: I18n.tr("theming.tabs.layout")
        },
        {
            name: "wallpaper",
            label: I18n.tr("theming.tabs.wallpaper")
        },
        {
            name: "font",
            label: I18n.tr("theming.tabs.font")
        },
        {
            name: "icons",
            label: I18n.tr("theming.tabs.icons")
        },
        {
            name: "cursors",
            label: I18n.tr("theming.tabs.cursors")
        }
    ].filter(option => shown.includes(option.name))
    // The section is on screen: Ctrl+Tab and the Theming refresh are for it only.
    property bool active: false
    // The Appearance app (appearance.qml), on any desktop: no Layout tab and no glass page (Hyprland settings), no shell
    // to restart, and Custom... asks the app for an image (imageRequested) instead of opening the shell picker.
    property bool standalone: false
    signal imageRequested
    property string tab: ShellState.recall("theming/tab", "theme")
    // Tabs shown at least once: their pages are loaded and stay. Added before the tab changes (showTab), so a
    // loader depends on this list alone.
    property var seen: []
    Component.onCompleted: seen = [tab]
    onTabChanged: ShellState.remember("theming/tab", tab)
    // "glass" is a page of the Theme tab, reached from the card of a theme with liquid glass.
    // "store" is a page of the Cursors or Icons tab: the KDE Store, for cursor or icon themes (Store.kind).
    readonly property var tabs: ["theme", "layout", "wallpaper", "font", "icons", "cursors", "glass", "store"]
    readonly property var cycle: ["theme", "layout", "wallpaper", "font", "icons", "cursors"]
    // The tabs on show: the app has no Layout (Hyprland window settings).
    readonly property var shown: standalone ? cycle.filter(name => name !== "layout") : cycle
    // The tab a page belongs to: glass to Theme, the store to the kind it shows.
    readonly property string shownTab: tab === "glass" ? "theme" : tab === "store" ? (Store.kind === "cursors" ? "cursors" : "icons") : tab
    spacing: 14
    function showTab(name) {
        if (!seen.includes(name))
            seen = seen.concat([name]);
        tab = name;
        if (name === "wallpaper")
            Theming.makeThumbs();
        // The tab shown by then: a later showTab in the same turn (IPC right after opening) wins, so focus never
        // stays on a hidden page, where Enter would act on it.
        Qt.callLater(() => {
            const page = [themePage, layoutPage, wallpaperPage, fontPage, iconsPage, cursorsPage, glassPage, storePage][tabs.indexOf(root.tab)];
            page?.item?.focusItem?.forceActiveFocus();
        });
    }
    // Opening the section: fresh lists, and the remembered tab.
    function activate() {
        Theming.refresh();
        showTab(tab);
    }
    // A tab by name, or store-icons / store-cursors for the KDE Store page; anything else opens as activate().
    function open(name) {
        if (name === "store-icons" || name === "store-cursors") {
            Theming.refresh();
            openStore(name.slice(6));
        } else if (shown.includes(name)) {
            Theming.refresh();
            showTab(name);
        } else {
            activate();
        }
    }
    function openStore(kind) {
        if (Store.kind !== kind || Store.items.length === 0)
            Store.search(kind, "");
        Store.refreshInstalled();
        showTab("store");
    }
    // Custom... on the wallpaper page: the shell picker, or the file dialog of the app.
    function chooseImage() {
        if (standalone)
            imageRequested();
        else
            ShellState.toggle("wallpaper");
    }
    function cycleTab(step) {
        const from = Math.max(0, shown.indexOf(shownTab));
        showTab(shown[(from + step + shown.length) % shown.length]);
    }
    // Labels of the glass options theme.py offers (GLASS_TUNING); an unknown one shows its own name.
    function glassLabel(option) {
        const labels = {
            density: I18n.tr("theming.glassOptions.density"),
            refraction_strength: I18n.tr("theming.glassOptions.refractionStrength"),
            chromatic_aberration: I18n.tr("theming.glassOptions.chromaticAberration"),
            edge_thickness_px: I18n.tr("theming.glassOptions.edgeThicknessPx"),
            edge_height: I18n.tr("theming.glassOptions.edgeHeight"),
            fresnel_reflection: I18n.tr("theming.glassOptions.fresnelReflection"),
            specular_strength: I18n.tr("theming.glassOptions.specularStrength"),
            bevel_strength: I18n.tr("theming.glassOptions.bevelStrength"),
            noise_strength: I18n.tr("theming.glassOptions.noiseStrength")
        };
        return labels[option] ?? option;
    }
    function glassText(entry, value) {
        return entry.step >= 1 ? String(Math.round(value)) + " px" : Number(value).toFixed(2);
    }
    // A theme without liquid glass (another theme chosen meanwhile) has no glass page.
    Connections {
        target: Theming
        function onGlassChanged() {
            if (root.tab === "glass" && !Theming.glass)
                root.showTab("theme");
        }
    }
    // Ctrl+Tab and Ctrl+Shift+Tab switch tabs from any page.
    Shortcut {
        enabled: root.active
        sequences: ["Ctrl+Tab", "Ctrl+PgDown"]
        onActivated: root.cycleTab(1)
    }
    Shortcut {
        enabled: root.active
        sequences: ["Ctrl+Shift+Tab", "Ctrl+PgUp"]
        onActivated: root.cycleTab(-1)
    }
    Heading {
        visible: root.standalone
        Layout.fillWidth: true
        text: root.title
    }
    ChoiceChips {
        visible: root.standalone
        options: root.headerTabs
        current: root.shownTab
        onChosen: name => root.showTab(name)
    }
    StackLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.topMargin: root.tab === "theme" ? 0 : root.covered
        currentIndex: root.tabs.indexOf(root.tab)
        // A swipe over the page switches tab, as Ctrl+Tab does.
        TabSwipe {
            onSwiped: step => root.cycleTab(step)
        }
        // Each page is built the first time its tab shows, then kept (root.seen; the section opens on one tab).
        // Theme: a card per theme with a small mock-up of its surfaces and accent, and its colours.
        Loader {
            id: themePage
            active: root.seen.includes("theme")
            sourceComponent: ThemePage {
                panel: root
            }
        }
        // Layout: the bar style, the effects, and the window rounding, border and gaps.
        Loader {
            id: layoutPage
            active: root.seen.includes("layout")
            sourceComponent: LayoutPage {
                panel: root
            }
        }
        // Wallpaper: the set of the current theme, then "Custom…" for any image.
        Loader {
            id: wallpaperPage
            active: root.seen.includes("wallpaper")
            sourceComponent: WallpaperPage {
                panel: root
            }
        }
        // Font: interface and monospace families, each shown in itself, and the size.
        Loader {
            id: fontPage
            active: root.seen.includes("font")
            sourceComponent: FontPage {
                panel: root
            }
        }
        // Icons: each pack with its own sample icons, and where the shell glyphs come from.
        Loader {
            id: iconsPage
            active: root.seen.includes("icons")
            sourceComponent: IconsPage {
                panel: root
            }
        }
        // Cursors: each theme with five of its own shapes at the chosen size, and the size.
        Loader {
            id: cursorsPage
            active: root.seen.includes("cursors")
            sourceComponent: CursorsPage {
                panel: root
            }
        }
        // Glass: the Hyprglass options of the current theme, each saved as it is released.
        Loader {
            id: glassPage
            active: root.seen.includes("glass")
            sourceComponent: GlassPage {
                panel: root
            }
        }
        // Store: cursor or icon themes from store.kde.org, most downloaded first; each card installs one of
        // its files, and removes what it installed.
        Loader {
            id: storePage
            active: root.seen.includes("store")
            sourceComponent: StorePage {
                panel: root
            }
        }
    }
    // Fonts and icons reach the shell after a restart; the rest of the desktop has them already.
    Rectangle {
        Layout.fillWidth: true
        visible: Theming.restartTab !== "" && !root.standalone
        implicitHeight: restartRow.implicitHeight + 16
        radius: Theme.corner(12)
        color: Theme.panelCard
        RowLayout {
            id: restartRow
            anchors {
                fill: parent
                margins: 8
                leftMargin: 14
            }
            Text {
                Layout.fillWidth: true
                text: I18n.tr("theming.restartHint")
                wrapMode: Text.Wrap
                color: Theme.muted
                font.family: Theme.font
                font.pixelSize: Theme.textSize(12)
            }
            ActionButton {
                outlined: true
                text: I18n.tr("theming.restart")
                onClicked: Theming.restartShell()
            }
        }
    }
    Text {
        Layout.fillWidth: true
        visible: Theming.error !== ""
        text: Theming.error
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        color: Theme.dangerText
        font.pixelSize: Theme.textSize(12)
    }
    // While a change is applied, that in place of the keys; tablet mode shows neither.
    Text {
        visible: Theming.busy && root.tab !== "theme"
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        text: I18n.tr("theming.working")
        color: Theme.muted
        font.family: Theme.font
        font.pixelSize: Theme.textSize(12)
    }
    // At the end of the theme page, which scrolls (ThemePage.qml).
    KeyHints {
        Layout.bottomMargin: root.standalone ? 0 : 14
        caps: false
        visible: !Theming.busy && !Tablet.active && root.tab !== "theme"
        hints: I18n.tr(root.standalone ? "theming.appNavigationHint" : "theming.navigationHint")
    }
}

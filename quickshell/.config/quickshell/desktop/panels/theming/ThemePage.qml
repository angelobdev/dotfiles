import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../.."
import "../../components"
import "../../services"

// The theme page of Settings → Appearance (panels/theming/ThemingView.qml), built the first time its tab shows: the
// themes, the glass, the options of the shell and the import of a theme, in one page that scrolls under the header.
Item {
    id: page
    // The Theming panel: the tab and the actions shared by its pages.
    required property var panel
    readonly property Item focusItem: themeGrid
    // The room the header takes at rest (components/FocusReveal.qml).
    readonly property real covered: panel.covered
    // Room beside the page for the ring of a theme and the scroll bar.
    readonly property int bleed: 14
    // The theme the keyboard is on, in sight.
    function show(item) {
        const y = item.mapToItem(column, 0, 0).y;
        if (y - covered - 10 < flick.contentY)
            flick.contentY = Math.max(0, y - covered - 10);
        else if (y + item.height > flick.contentY + flick.height)
            flick.contentY = Math.min(flick.contentHeight - flick.height, y + item.height - flick.height);
    }
    Flickable {
        id: flick
        // components/FocusReveal.qml
        readonly property real covered: page.covered
        anchors {
            fill: parent
            leftMargin: -page.bleed
            rightMargin: -page.bleed
        }
        contentHeight: column.height
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        ScrollBar.vertical: ScrollBar {}
        Column {
            id: column
            x: page.bleed
            width: page.width
            topPadding: page.covered > 0 ? page.covered : 6
            bottomPadding: 14
            GridView {
                id: themeGrid
                readonly property int columns: Math.max(1, Math.floor((page.width + 14) / 211))
                width: parent.width + 14
                height: Math.ceil(count / columns) * cellHeight
                cellWidth: Math.floor((parent.width + 14) / columns)
                cellHeight: 162
                interactive: false
                model: Theming.themeItems
                keyNavigationEnabled: true
                // The keyboard starts from the theme in use.
                function locate() {
                    currentIndex = Math.max(0, Theming.themeItems.findIndex(item => item.id === Theming.current));
                }
                Component.onCompleted: locate()
                onModelChanged: Qt.callLater(locate)
                onCurrentItemChanged: if (activeFocus && currentItem)
                    page.show(currentItem)
                // The dynamic card generates from the current wallpaper, also when already active.
                function choose(item) {
                    if (item?.dynamic)
                        Theming.generate();
                    else if (item)
                        Theming.setTheme(item.id);
                }
                Keys.onReturnPressed: choose(Theming.themeItems[currentIndex])
                Keys.onEnterPressed: choose(Theming.themeItems[currentIndex])
                delegate: ThemeCell {
                    required property int index
                    width: themeGrid.cellWidth
                    height: 142
                    previewWidth: themeGrid.cellWidth - 14
                    focused: themeGrid.currentIndex === index && themeGrid.activeFocus
                    onChosen: {
                        themeGrid.currentIndex = index;
                        themeGrid.choose(modelData);
                    }
                }
            }
            Item {
                width: 1
                height: 14
            }
            GlassCard {
                width: parent.width
                visible: !!Theming.glass && (Installed.has("plugins", "desktop-hypr") || Installed.has("tablet")) && !page.panel.standalone
                onAdvanced: page.panel.showTab("glass")
            }
            Item {
                width: 1
                height: 16
                visible: !!Theming.glass && !page.panel.standalone
            }
            // Bar, effects, light or dark for the dynamic theme and the size of the text; the options of the windows are on
            // the Layout tab (LayoutPage.qml).
            Rectangle {
                width: parent.width
                height: rows.height + 2
                radius: Theme.curve(16)
                color: Theme.panelCard
                Column {
                    id: rows
                    y: 1
                    width: parent.width
                    SettingRow {
                        first: true
                        label: I18n.tr("theming.bar")
                        // Its double-click shortcut (bar/Bar.qml).
                        hint: I18n.tr("theming.barHint")
                        options: [
                            {
                                name: "shade",
                                label: I18n.tr("theming.barShaded")
                            },
                            {
                                name: "floating",
                                label: I18n.tr("theming.barFloating")
                            },
                            {
                                name: "pills",
                                label: I18n.tr("theming.barPills")
                            },
                            {
                                name: "transparent",
                                label: I18n.tr("theming.barTransparent")
                            }
                        ]
                        current: Theme.barStyle
                        onChosen: name => Theming.setBarStyle(name)
                    }
                    // Reduced: no animations, blur, shadows or glass, for less powerful machines (theme.py reduce-effects).
                    SettingRow {
                        label: I18n.tr("theming.effects")
                        options: [
                            {
                                name: "full",
                                label: I18n.tr("theming.effectsFull")
                            },
                            {
                                name: "reduced",
                                label: I18n.tr("theming.effectsReduced")
                            }
                        ]
                        current: Theme.reduceEffects ? "reduced" : "full"
                        onChosen: name => Theming.setReduceEffects(name === "reduced")
                    }
                    // Dynamic theme: light or dark (Auto lets the image decide).
                    SettingRow {
                        visible: Theming.dynamic.available
                        label: I18n.tr("theming.dynamicMode")
                        options: [
                            {
                                name: "auto",
                                label: I18n.tr("theming.dynamicModes.auto")
                            },
                            {
                                name: "dark",
                                label: I18n.tr("theming.dynamicModes.dark")
                            },
                            {
                                name: "light",
                                label: I18n.tr("theming.dynamicModes.light")
                            }
                        ]
                        current: Theming.dynamic.mode
                        onChosen: name => Theming.setDynamic("mode", name)
                    }
                    // The text of the shell (bar, panels, notifications); that of the applications is on the Font tab.
                    SettingRow {
                        label: I18n.tr("theming.textSize")
                        options: [1, 1.15, 1.3, 1.5].map(scale => ({
                                    name: String(scale),
                                    label: scale === 1 ? I18n.tr("theming.textDefault") : Math.round(scale * 100) + "%"
                                }))
                        current: String(Theme.textScale)
                        onChosen: name => Theming.setTextScale(Number(name))
                    }
                }
            }
            Item {
                width: 1
                height: 16
            }
            // Omarchy themes (theme_import.py): their colors.toml becomes a theme of this desktop, among the others above.
            RowLayout {
                width: parent.width
                spacing: 8
                InputField {
                    id: importSource
                    Layout.fillWidth: true
                    placeholderText: I18n.tr("theming.importPlaceholder")
                    Keys.onReturnPressed: importButton.clicked()
                    Keys.onEnterPressed: importButton.clicked()
                }
                ActionButton {
                    id: importButton
                    outlined: true
                    text: I18n.tr("theming.import")
                    enabled: importSource.text.trim() !== "" && !Theming.busy
                    onClicked: {
                        Theming.importTheme(importSource.text);
                        importSource.text = "";
                    }
                }
            }
            Item {
                width: 1
                height: 14
            }
            // While a change is applied, that in place of the keys; tablet mode shows neither.
            Text {
                visible: Theming.busy
                width: parent.width
                text: I18n.tr("theming.working")
                color: Theme.panelMuted
                font.family: Theme.font
                font.pixelSize: Theme.textSize(12)
            }
            KeyHints {
                width: parent.width
                caps: false
                visible: !Theming.busy && !Tablet.active
                hints: I18n.tr(page.panel.standalone ? "theming.appNavigationHint" : "theming.navigationHint")
            }
        }
    }
}

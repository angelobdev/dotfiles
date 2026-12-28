import QtQuick
import QtQuick.Layouts
import ".."

// What floats over a panel, each piece on glass (GlassLens), as in Settings: Back, the title, a search field, the
// actions of the panel with the button to Settings, and Close. SolidCard.qml draws it and passes its options on.
RowLayout {
    id: root
    // The items behind, for the glass.
    required property ShaderEffectSource under
    property string title: ""
    property bool showBack: false
    // Panels with an inner view handle Back themselves instead of returning to the Control Center.
    property bool backToControls: true
    property string backTooltip: I18n.tr("controlCenter.title")
    // The section of Settings that holds all of what this panel shows; a button opens it in place of the panel.
    property string settingsSection: ""
    property bool closable: true
    // Buttons (HeaderButton.qml).
    property alias actions: actionsRow.data
    // A SearchInput; searchable hides it.
    property alias search: searchSlot.data
    property bool searchable: true
    readonly property int size: Theme.hit(44)
    readonly property bool searches: searchable && searchSlot.children.length > 0
    signal back
    signal closed
    spacing: 8
    HeaderGlass {
        under: root.under
        visible: root.showBack
        HeaderButton {
            anchors.fill: parent
            iconName: "chevron-left"
            tooltip: root.backTooltip
            onClicked: {
                if (root.backToControls)
                    ShellState.back();
                else
                    root.back();
            }
        }
    }
    HeaderGlass {
        under: root.under
        readonly property int natural: Math.ceil(titleText.implicitWidth) + 31
        Layout.fillWidth: true
        Layout.minimumWidth: Math.min(natural, root.size)
        Layout.preferredWidth: natural
        Layout.maximumWidth: natural
        Text {
            id: titleText
            anchors.centerIn: parent
            width: Math.min(implicitWidth, parent.width - 24)
            text: root.title
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.textSize(16)
            font.weight: Font.Bold
            Accessible.role: Accessible.Heading
            Accessible.name: text
        }
    }
    HeaderGlass {
        under: root.under
        visible: root.searches
        Layout.fillWidth: true
        Layout.preferredWidth: 160
        Item {
            id: searchSlot
            anchors.fill: parent
        }
    }
    Item {
        visible: !root.searches
        Layout.fillWidth: true
    }
    HeaderGlass {
        under: root.under
        visible: actionsRow.children.length > 0 || root.settingsSection !== ""
        Layout.preferredWidth: buttons.implicitWidth + root.size - Theme.hit(36)
        Row {
            id: buttons
            anchors.centerIn: parent
            spacing: 2
            Row {
                id: actionsRow
                spacing: 2
            }
            HeaderButton {
                visible: root.settingsSection !== ""
                iconName: "controls"
                tooltip: I18n.tr("settings.open")
                onClicked: ShellState.openSection("settings", root.settingsSection, ShellState.activeScreen, false)
            }
        }
    }
    HeaderGlass {
        under: root.under
        visible: root.closable
        HeaderButton {
            anchors.fill: parent
            iconName: "close"
            iconSize: 18
            tooltip: I18n.tr("common.close")
            onClicked: root.closed()
        }
    }
}

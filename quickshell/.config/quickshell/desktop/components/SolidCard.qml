import QtQuick
import QtQuick.Effects
import QtQuick.Window
import ".."

// The window of a panel, drawn as Settings: a solid neutral background with its shadow and outline, and the header
// floating over it on glass (PanelHeader.qml). The content goes in an area below the header, inside the padding; with
// scrollsUnder it starts at the top, scrolls under the glass and leaves room for it at rest (covered).
Item {
    id: root
    // The controls on it take its colours (Panel.js).
    readonly property bool solidPanel: true
    default property alias content: body.data
    property int padding: 20
    property bool scrollsUnder: false
    property real radius: Theme.curve(26)
    property bool shadowed: true
    // Close closes the panel; one that is not a panel of ShellState handles closed itself.
    property bool closesPanel: true
    // Without a title there is no header.
    property alias title: header.title
    property alias showBack: header.showBack
    property alias backToControls: header.backToControls
    property alias backTooltip: header.backTooltip
    property alias settingsSection: header.settingsSection
    property alias closable: header.closable
    property alias actions: header.actions
    property alias search: header.search
    property alias searchable: header.searchable
    // Tabs in a row of their own under the header (FloatingTabs.qml): [{ name, label }], and the chosen one.
    property alias tabs: tabRow.options
    property alias tab: tabRow.current
    signal tabChosen(string name)
    // What the header takes of the content at rest.
    readonly property real covered: header.visible ? 14 + header.size + (tabGlass.visible ? 8 + tabGlass.height : 0) + 16 : padding
    // What is added around the content, for a panel as tall as that.
    readonly property real chrome: scrollsUnder ? 0 : covered + padding
    signal back
    // Close was pressed.
    signal closed
    RectangularShadow {
        anchors.fill: parent
        visible: root.shadowed && !Theme.reduceEffects
        radius: root.radius
        offset.y: 20
        blur: 60
        color: Theme.light ? "#4d000000" : "#80000000"
    }
    // A press on the panel is not one beside it.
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
            radius: root.radius
            color: Theme.panelBody
        }
        Item {
            id: body
            anchors {
                fill: parent
                leftMargin: root.padding
                rightMargin: root.padding
                topMargin: root.scrollsUnder ? 0 : root.covered
                bottomMargin: root.scrollsUnder ? 0 : root.padding
            }
        }
        TopFade {
            visible: root.scrollsUnder
            height: 40
            topLeftRadius: root.radius
            topRightRadius: root.radius
            tone: Theme.panelBody
        }
    }
    // What the glass bends: the top of the panel.
    ShaderEffectSource {
        id: underTop
        visible: false
        live: root.visible && header.visible && Theme.lens
        sourceItem: Theme.lens && header.visible ? under : null
        sourceRect: Qt.rect(0, 0, under.width, root.covered + 40)
        textureSize: Qt.size(Math.ceil(sourceRect.width * Screen.devicePixelRatio), Math.ceil(sourceRect.height * Screen.devicePixelRatio))
        mipmap: true
    }
    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: "transparent"
        border.width: 1
        border.color: Theme.panelEdge
    }
    PanelHeader {
        id: header
        visible: title !== ""
        under: underTop
        x: root.padding
        y: 14
        width: root.width - 2 * root.padding
        height: size
        onBack: root.back()
        onClosed: {
            root.closed();
            if (root.closesPanel)
                ShellState.close();
        }
    }
    GlassLens {
        id: tabGlass
        visible: header.visible && tabRow.options.length > 0
        under: underTop
        origin: Qt.point(x, y)
        x: root.padding
        y: 14 + header.size + 8
        width: root.width - 2 * root.padding
        height: header.size
        blur: 6
        shadow: 0.16
        FloatingTabs {
            id: tabRow
            anchors.fill: parent
            onChosen: name => root.tabChosen(name)
        }
    }
}

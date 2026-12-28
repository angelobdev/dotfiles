import QtQuick
import QtQuick.Controls
import "../.."
import "../../components"

// What floats over the pages of Settings: back and forward, the title, the tabs of the page and Close, each on glass
// (GlassLens). On a narrow panel the tabs take a second row.
Item {
    id: root
    // The items behind, for the glass.
    required property ShaderEffectSource under
    property string title: ""
    property var tabs: []
    property string tab: ""
    property bool canBack: false
    property bool canForward: false
    signal back
    signal forward
    signal tabChosen(string name)
    signal closed
    readonly property int size: Theme.hit(44)
    readonly property real room: close.x - 12 - (heading.x + heading.width + 10)
    readonly property bool twoRows: tabs.length > 0 && tabRow.minimum > width - 2 * (nav.width + 10) - Math.ceil(titleText.implicitWidth) - 31 - 12
    height: twoRows ? 2 * size + 8 : size
    component Glass: GlassLens {
        under: root.under
        origin: Qt.point(root.x + x, root.y + y)
        height: root.size
        blur: 6
        shadow: 0.16
    }
    component Step: ActionButton {
        height: root.size
        width: Math.floor(nav.width / 2) - 1
        leftPadding: 0
        rightPadding: 0
        corner: Theme.curve(height / 2)
    }
    Glass {
        id: nav
        width: Theme.hit(92)
        Step {
            iconName: "chevron-left"
            tooltip: I18n.tr("settings.back")
            enabled: root.canBack
            onClicked: root.back()
        }
        Rectangle {
            anchors.centerIn: parent
            width: 1
            height: 20
            color: Theme.groove
        }
        Step {
            anchors.right: parent.right
            iconName: "chevron-right"
            tooltip: I18n.tr("settings.forward")
            enabled: root.canForward
            onClicked: root.forward()
        }
    }
    Glass {
        id: heading
        x: nav.width + 10
        width: Math.min(Math.ceil(titleText.implicitWidth) + 31, close.x - 12 - x)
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
    Glass {
        visible: root.tabs.length > 0
        x: root.twoRows ? 0 : heading.x + heading.width + 10
        y: root.twoRows ? root.size + 8 : 0
        width: root.twoRows ? root.width : root.room
        FloatingTabs {
            id: tabRow
            anchors.fill: parent
            options: root.tabs
            current: root.tab
            onChosen: name => root.tabChosen(name)
        }
    }
    Glass {
        id: close
        anchors.right: parent.right
        width: root.size
        Step {
            width: root.size
            iconName: "close"
            iconSize: 18
            tooltip: I18n.tr("common.close")
            onClicked: root.closed()
        }
    }
}

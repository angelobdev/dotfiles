import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."

// A single choice among options in a drop-down; the same interface as ChoiceChips.
ComboBox {
    id: root
    // [{ name, label }]
    property var options: []
    property string current: ""
    signal chosen(string name)
    model: options
    textRole: "label"
    valueRole: "name"
    currentIndex: options.findIndex(option => option.name === current)
    // The choice goes out only when the user makes it; currentIndex follows `current` otherwise.
    onActivated: index => {
        const name = options[index]?.name;
        if (name !== undefined && name !== current)
            chosen(name);
    }
    implicitHeight: Theme.hit(32)
    // As wide as the choice shown; the menu under it as the longest one.
    implicitWidth: Math.ceil(shown.advanceWidth) + leftPadding + rightPadding
    Layout.minimumWidth: implicitWidth
    leftPadding: 14
    rightPadding: 10 + Theme.hit(15) + 8
    font.family: Theme.font
    font.pixelSize: Theme.textSize(13)
    font.weight: 550
    opacity: enabled ? 1 : 0.45
    TextMetrics {
        id: shown
        font: root.font
        text: root.displayText
    }
    TextMetrics {
        id: longest
        font: root.font
        text: root.options.reduce((wide, option) => String(option.label).length > wide.length ? String(option.label) : wide, "")
    }
    background: Rectangle {
        radius: Theme.curve(height / 2)
        color: Theme.panelControl
        border.width: root.visualFocus ? 2 : root.popup.visible ? 1 : 0
        border.color: root.visualFocus ? Theme.text : Theme.accent
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: Theme.selection
            opacity: root.down || root.hovered ? 0.5 : 0
        }
    }
    contentItem: Text {
        text: root.displayText
        textFormat: Text.PlainText
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        color: Theme.text
        font: root.font
    }
    indicator: Icon {
        x: root.width - width - 10
        y: (root.height - height) / 2
        width: Theme.hit(15)
        height: width
        name: "chevron-down"
        color: Theme.text
    }
    delegate: ItemDelegate {
        id: entry
        required property var modelData
        required property int index
        width: ListView.view ? ListView.view.width : root.width
        implicitHeight: Theme.hit(30)
        leftPadding: 10
        highlighted: root.highlightedIndex === index
        contentItem: Text {
            text: entry.modelData.label
            textFormat: Text.PlainText
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            color: entry.modelData.name === root.current ? Theme.accentLabel : Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.textSize(12)
            font.bold: entry.modelData.name === root.current
        }
        background: Rectangle {
            radius: Theme.corner(7)
            color: entry.down ? Theme.track : entry.highlighted ? Theme.raised : "transparent"
        }
    }
    popup: Popup {
        y: root.height + 4
        x: root.width - width
        width: Math.max(root.width, 140, longest.advanceWidth + 48)
        implicitHeight: Math.min(contentItem.implicitHeight + topPadding + bottomPadding, 320)
        padding: 4
        contentItem: ListView {
            clip: true
            implicitHeight: contentHeight
            model: root.popup.visible ? root.delegateModel : null
            currentIndex: root.highlightedIndex
            boundsBehavior: Flickable.StopAtBounds
            ScrollIndicator.vertical: ScrollIndicator {}
        }
        // The menus of the shell: the window radius, a denser fill and the active frame.
        background: Rectangle {
            radius: Theme.radius
            color: Theme.tooltip
            border.width: Theme.frameWidth
            border.color: Theme.frameActive
        }
    }
}

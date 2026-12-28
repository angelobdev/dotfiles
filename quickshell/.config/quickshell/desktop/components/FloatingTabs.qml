import QtQuick
import ".."

// The tabs of a page of Settings in one floating pill, the chosen one filled with the accent. They share the width of the
// pill, and a label longer than its share takes what it needs.
Item {
    id: root
    // [{ name, label }]
    property var options: []
    property string current: ""
    signal chosen(string name)
    // The least width that shows every label whole.
    readonly property real minimum: 8 + labels.reduce((sum, width) => sum + width + 20, 0)
    readonly property var labels: {
        const widths = [];
        for (let i = 0; i < measures.count; i++)
            widths.push(measures.itemAt(i)?.implicitWidth ?? 0);
        return widths;
    }
    readonly property var shares: {
        const room = Math.max(0, width - 8);
        const roomy = labels.map(label => label + 42);
        if (labels.length === 0)
            return [];
        // Too tight for the full padding: each label with an equal part of what is left.
        if (roomy.reduce((sum, wide) => sum + wide, 0) > room) {
            const spare = (room - labels.reduce((sum, label) => sum + label, 0)) / labels.length;
            return labels.map(label => label + spare);
        }
        const own = labels.map(() => false);
        let share = room / labels.length;
        for (let pass = 0; pass < labels.length; pass++) {
            roomy.forEach((wide, i) => own[i] = own[i] || wide > share);
            const rest = own.filter(taken => !taken).length;
            if (rest === 0)
                break;
            share = (room - roomy.reduce((sum, wide, i) => sum + (own[i] ? wide : 0), 0)) / rest;
        }
        return roomy.map((wide, i) => own[i] ? wide : share);
    }
    Accessible.role: Accessible.PageTabList
    Repeater {
        id: measures
        model: root.options
        Text {
            required property var modelData
            visible: false
            text: modelData.label
            font.family: Theme.font
            font.pixelSize: Theme.textSize(13)
            font.weight: 650
        }
    }
    Row {
        x: 4
        anchors.verticalCenter: parent.verticalCenter
        Repeater {
            model: root.options
            ActionButton {
                id: tab
                required property var modelData
                required property int index
                width: root.shares[index] ?? 0
                height: root.height - 8
                leftPadding: 0
                rightPadding: 0
                corner: Theme.curve(height / 2)
                text: modelData.label
                font.weight: highlighted ? 650 : 550
                highlighted: root.current === modelData.name
                Accessible.role: Accessible.PageTab
                onClicked: root.chosen(modelData.name)
            }
        }
    }
}

import QtQuick
import ".."
import "../components"

// A bar of buttons on glass over the frozen screen; its groups wrap on a small monitor.
Item {
    id: root
    required property ShaderEffectSource under
    property real maximumWidth: 2000
    default property alias content: flow.data
    // The width of the groups in one row.
    readonly property real wanted: {
        let sum = 0;
        for (const child of flow.children)
            sum += child.width > 0 ? child.width + flow.spacing : 0;
        return Math.max(0, sum - flow.spacing);
    }
    width: flow.width + 16
    height: flow.implicitHeight + 12
    GlassLens {
        anchors.fill: parent
        under: root.under
        origin: Qt.point(root.x, root.y)
        corner: Theme.curve(Math.min(root.height / 2, 24))
        density: 0.8
    }
    // A press between the buttons is not one on the picture.
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.ArrowCursor
    }
    Flow {
        id: flow
        x: 8
        y: 6
        width: Math.min(root.wanted + 1, root.maximumWidth - 16)
        spacing: 14
    }
}

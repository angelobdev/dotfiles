import QtQuick
import QtQuick.Layouts
import ".."
import "../components"

// What a piece has more of (the audio devices, the focus sessions), in a piece that unrolls under it.
Item {
    id: root
    property bool expanded: false
    property string title: ""
    default property alias content: column.data
    // Out of the grid, and its spacing, once rolled up.
    visible: implicitHeight > 0
    implicitHeight: expanded ? column.implicitHeight + 32 : 0
    opacity: expanded ? 1 : 0
    Accessible.role: Accessible.Grouping
    Accessible.name: title
    Behavior on implicitHeight {
        NumberAnimation {
            duration: Theme.motionNormal
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.expanded ? Theme.easeOut : Theme.easeIn
        }
    }
    Behavior on opacity {
        NumberAnimation {
            duration: root.expanded ? Theme.motionNormal : Theme.motionFast
        }
    }
    Card {
        anchors.fill: parent
        radius: Theme.curve(32)
        // Uncovered as the piece unrolls.
        Item {
            anchors.fill: parent
            clip: true
            ColumnLayout {
                id: column
                x: 20
                y: 16
                width: parent.width - 40
                spacing: 8
                Heading {
                    visible: root.title !== ""
                    Layout.fillWidth: true
                    text: root.title
                    section: true
                    elide: Text.ElideRight
                }
            }
        }
    }
}

import QtQuick
import ".."

SolidCard {
    anchors {
        top: parent.top
        right: parent.right
        // 20 px below the bar, whose height grows in tablet mode.
        topMargin: Theme.barReserved + 20
        rightMargin: 12
    }
    padding: Theme.panelPadding
    width: Math.min(Config.controlCenterWidth, parent.width - 24)
    height: Math.min(560, parent.height - Theme.panelClearance)
}

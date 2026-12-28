import QtQuick
import ".."

// A button on the glass of a panel header (PanelHeader.qml): round, so its highlight follows the glass around it.
PanelIconButton {
    corner: Theme.curve(height / 2)
}

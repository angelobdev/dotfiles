import QtQuick
import QtQuick.Layouts
import ".."

// A piece of glass of the header of a panel (PanelHeader.qml), round until it is given a width.
GlassLens {
    property int size: Theme.hit(44)
    origin: Qt.point(parent.x + x, parent.y + y)
    blur: 6
    shadow: 0.16
    Layout.preferredHeight: size
    Layout.preferredWidth: size
}

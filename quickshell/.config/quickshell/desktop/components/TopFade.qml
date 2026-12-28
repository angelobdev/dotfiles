import QtQuick

// The top of a pane, fading what scrolls under the glass.
Rectangle {
    id: fade
    property color tone
    width: parent.width
    gradient: Gradient {
        GradientStop {
            position: 0
            color: Qt.alpha(fade.tone, 0.95)
        }
        GradientStop {
            position: 0.45
            color: Qt.alpha(fade.tone, 0.7)
        }
        GradientStop {
            position: 1
            color: Qt.alpha(fade.tone, 0)
        }
    }
}

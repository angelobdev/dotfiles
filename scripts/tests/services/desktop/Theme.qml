pragma Singleton
import QtQuick

// Motion off: what is animated is there at once.
QtObject {
    property int motionSlow: 0
    readonly property int motionFast: 0
    readonly property var easeOut: [0.16, 1, 0.3, 1, 1, 1]
}

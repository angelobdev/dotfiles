pragma Singleton
import QtQuick

QtObject {
    property bool onBattery: false
    property var displayDevice: null
    property QtObject devices: QtObject {
        property var values: []
    }
}

pragma Singleton
import QtQuick

QtObject {
    property var sink: null
    property var source: null
    property int volume: 0
    property int inputVolume: 0
    property bool muted: false
    property bool inputMuted: false
}

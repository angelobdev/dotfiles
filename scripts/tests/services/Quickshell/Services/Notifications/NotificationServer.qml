import QtQuick
import StandIns

QtObject {
    id: server
    property bool bodySupported
    property bool bodyMarkupSupported
    property bool bodyHyperlinksSupported
    property bool actionsSupported
    property bool persistenceSupported
    property QtObject trackedNotifications: QtObject {
        property var values: []
    }
    signal notification(var n)
    Component.onCompleted: Stand.server = server
}

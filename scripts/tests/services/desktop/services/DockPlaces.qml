pragma Singleton
import QtQuick
import StandIns

QtObject {
    property var shown: []
    function openFolder() {
        Stand.detached.push("open the folder");
    }
    function openTrash() {
        Stand.detached.push("open the trash");
    }
}

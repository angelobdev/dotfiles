pragma Singleton
import QtQuick
import StandIns

QtObject {
    function launch(entry) {
        Stand.detached.push("launch " + entry.id);
    }
}

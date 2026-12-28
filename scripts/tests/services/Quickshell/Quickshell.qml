pragma Singleton
import QtQuick
import StandIns

QtObject {
    property var screens: []
    function env(name) {
        return ({
                HOME: "/home/test",
                XDG_STATE_HOME: "/state",
                XDG_RUNTIME_DIR: "/run/test"
            })[name] ?? "";
    }
    function execDetached(command) {
        Stand.detached.push(command.join(" "));
    }
}

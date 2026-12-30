pragma Singleton
import QtQuick

// The settings the services under test read.
QtObject {
    property string directory: "/config"
    property string primaryMonitor: "eDP-1"
    property var brightnessDevices: ({})
    property var controlCenterModules: ["brightness"]
    property bool osdEnabled: true
    property int osdTimeout: 1500
    property var calendarSources: []
    property var dockPinned: ["files"]
    property int dockIconSize: 48
    property bool dockRecents: true
    property string globalMenuFocus: "hover"
    property bool oskAutoShow: true
    property bool oskPrediction: true
    property bool oskLearning: true
    property bool oskTouchStats: true
    property string oskLayout: "test"
    property bool launcherFiles: true
    property string weatherCity: ""
    property bool weatherEnabled: true
    property int batteryLow: 20
    property int batteryCritical: 10
    property int peripheralLow: 15
    property var stylusBatteries: []
    property string aiPrimary: ""
    property var user: ({})
    function set(key, value, fallback) {
        user = Object.assign({}, user, {
            [key]: value
        });
        return true;
    }
}

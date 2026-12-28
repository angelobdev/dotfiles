pragma Singleton
import QtQuick

QtObject {
    property QtObject applications: QtObject {
        property var values: []
    }
    function byId(id) {
        return applications.values.find(entry => entry.id === id) ?? null;
    }
    function heuristicLookup(name) {
        return applications.values.find(entry => entry.id === name || entry.startupClass === name) ?? null;
    }
}

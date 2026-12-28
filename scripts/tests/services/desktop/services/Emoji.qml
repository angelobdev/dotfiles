pragma Singleton
import QtQuick

QtObject {
    property var inserted: []
    function insert(text) {
        inserted.push(text);
    }
    function remember(text) {
    }
}

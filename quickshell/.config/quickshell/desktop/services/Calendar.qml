pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import ".."
import "CalendarModel.js" as CalendarModel

Singleton {
    id: root
    property var events: []
    property var sources: []
    property string error: ""
    property real start: 0
    property real end: 0
    property bool again: false
    readonly property bool busy: process.running
    readonly property string helper: Quickshell.env("HOME") + "/.local/libexec/desktop/calendar.py"
    function load(first, last) {
        start = Math.floor(first.getTime() / 1000);
        end = Math.floor(last.getTime() / 1000);
        if (process.running) {
            again = true;
            return;
        }
        refresh();
    }
    function refresh() {
        if (!start || !end || process.running)
            return;
        error = "";
        process.command = ["python3", helper, String(start), String(end), JSON.stringify(Config.calendarSources)];
        process.running = true;
        deadline.restart();
    }
    function forDay(date) {
        return CalendarModel.forDay(events, date);
    }
    function hasEvents(date) {
        return CalendarModel.hasEvents(events, date);
    }
    function source(uid) {
        return sources.find(s => s.uid === uid);
    }
    Process {
        id: process
        stdout: StdioCollector {
            id: output
        }
        onExited: (code, status) => {
            deadline.stop();
            if (code === 0) {
                try {
                    const data = JSON.parse(output.text);
                    if (data.error)
                        root.error = data.error;
                    else {
                        const next = CalendarModel.merged(data, root.events);
                        root.events = next.events;
                        root.sources = data.sources;
                        root.error = next.error;
                    }
                } catch (e) {
                    root.error = I18n.tr("calendar.errors.unavailable");
                }
            } else if (!root.error)
                root.error = I18n.tr("calendar.errors.readFailed");
            if (root.again) {
                root.again = false;
                Qt.callLater(root.refresh);
            }
        }
    }
    Timer {
        id: deadline
        interval: 45000
        onTriggered: {
            root.error = I18n.tr("calendar.errors.timeout");
            process.running = false;
        }
    }
    Timer {
        interval: 60000
        repeat: true
        running: ShellState.panel === "calendar"
        onTriggered: root.refresh()
    }
}

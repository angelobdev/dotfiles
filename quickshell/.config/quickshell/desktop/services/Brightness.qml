pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import ".."

Singleton {
    id: root
    // filled: the segments of the OSD, -1 to take them from the percentage (see segments).
    signal brightnessChanged(string monitorName, int percent, int filled)
    // By device: the percentage with decimals, and the lowest one the brightness keys reach.
    property var backlightLevels: null
    property var monitors: []
    property var otherNames: []
    property string error: ""
    property var pending: ({})
    property var requested: ({})
    property var inFlight: null
    // Monitors changed while a read or write ran: read again once it ends.
    property bool stale: false
    readonly property bool active: ShellState.panel === "controls" && Config.controlCenterModules.includes("brightness")
    readonly property var primary: monitors.find(m => m.name === Config.primaryMonitor) || monitors[0] || null
    readonly property var others: monitors.filter(m => m !== primary)
    readonly property string helper: Quickshell.env("HOME") + "/.local/libexec/desktop/brightness.py"
    // The keys move a backlight along the curve of brightnessctl -e4 (config/binds.lua) and stop above zero: their
    // lowest level is one segment, 100% is all of them. A DDC monitor has no curve.
    function segments(monitor, percent) {
        const floor = monitor.backend?.type === "backlight" ? backlightLevels?.[monitor.backend.device]?.floor : undefined;
        if (floor === undefined || floor >= 100)
            return -1;
        const curve = level => Math.pow(level / 100, 1 / 4);
        const position = (curve(percent) - curve(floor)) / (1 - curve(floor));
        return Math.max(1, 1 + Math.round(position * (Osd.segments - 1)));
    }
    // Keep the UI at the user's latest value until the queue is confirmed by a read.
    function displayPercent(monitor) {
        return monitor ? (requested[monitor.name] ?? monitor.percent ?? 1) : 1;
    }
    function applyBacklights(levels) {
        const previous = backlightLevels;
        backlightLevels = levels;
        if (previous === null)
            return;
        monitors = monitors.map(m => {
            const device = m.backend?.type === "backlight" ? m.backend.device : "";
            if (!m.available || !(device in levels) || requested[m.name] !== undefined)
                return m;
            if (previous[device] !== undefined && previous[device].percent !== levels[device].percent)
                brightnessChanged(m.name, Math.round(levels[device].percent), segments(m, levels[device].percent));
            return Object.assign({}, m, {
                percent: Math.round(levels[device].percent)
            });
        });
    }
    function applyReading(data) {
        // A slow DDC read must not roll back newer sysfs samples on other monitors.
        if (Config.osdEnabled && backlightLevels !== null) {
            data = data.map(m => {
                const device = m.backend?.type === "backlight" ? m.backend.device : "";
                return m.available && requested[m.name] === undefined && device in backlightLevels ? Object.assign({}, m, {
                    percent: Math.round(backlightLevels[device].percent)
                }) : m;
            });
        }
        for (const monitor of data) {
            const old = monitors.find(m => m.name === monitor.name);
            if (old?.available && monitor.available && old.percent !== monitor.percent && requested[monitor.name] === undefined)
                brightnessChanged(monitor.name, monitor.percent, segments(monitor, monitor.percent));
        }
        monitors = data;
    }
    function refresh() {
        if (!reader.running && !writer.running && Object.keys(pending).length === 0) {
            stale = false;
            reader.command = ["python3", helper, "read", JSON.stringify(Quickshell.screens.map(s => s.name)), JSON.stringify(Config.brightnessDevices)];
            reader.running = true;
        }
    }
    function setBrightness(monitor, value) {
        if (!monitor?.available)
            return;
        const percent = Math.max(1, Math.min(100, Math.round(value)));
        if (percent !== displayPercent(monitor))
            brightnessChanged(monitor.name, percent, segments(monitor, percent));
        requested = Object.assign({}, requested, {
            [monitor.name]: percent
        });
        pending = Object.assign({}, pending, {
            [monitor.name]: {
                name: monitor.name,
                backend: monitor.backend,
                percent: percent
            }
        });
        settle.stop();
        // Leading-edge throttle: continuous dragging must never postpone every write.
        if (!throttle.running) {
            flush();
            throttle.start();
        }
    }
    function flush() {
        if (reader.running || writer.running)
            return;
        const names = Object.keys(pending);
        if (names.length === 0)
            return;
        const next = Object.assign({}, pending);
        inFlight = next[names[0]];
        delete next[names[0]];
        pending = next;
        error = "";
        writer.failure = "";
        writer.command = ["python3", helper, "set", JSON.stringify(inFlight.backend), String(inFlight.percent)];
        writer.running = true;
    }
    Component.onCompleted: {
        refresh();
        watcher.running = Config.osdEnabled;
    }
    // Set here, not bound: the restart below assigns running, which would drop a binding, and then turning the
    // OSD off would leave the watcher running.
    Connections {
        target: Config
        function onOsdEnabledChanged() {
            watcher.running = Config.osdEnabled;
        }
    }
    onActiveChanged: if (active)
        refresh()
    Connections {
        target: Quickshell
        function onScreensChanged() {
            // A new external monitor often answers DDC/CI only a few seconds after it appears.
            root.stale = true;
            hotplug.remaining = 3;
            hotplug.restart();
            root.refresh();
        }
    }
    Timer {
        id: hotplug
        property int remaining: 0
        interval: 3000
        repeat: true
        onTriggered: {
            root.refresh();
            if (--remaining <= 0)
                stop();
        }
    }
    // Every 3 s while the controls are shown. At rest only DDC monitors are read (for changes made with their own
    // buttons), every 30 s: each read starts python3 and ddcutil and holds the I2C bus for up to seconds.
    Timer {
        interval: root.active ? 3000 : 30000
        repeat: true
        running: root.active || (Config.osdEnabled && root.monitors.some(m => m.available && m.backend?.type === "ddc"))
        onTriggered: root.refresh()
    }
    Timer {
        id: throttle
        interval: 70
        onTriggered: root.flush()
    }
    Timer {
        id: settle
        interval: 120
        onTriggered: root.refresh()
    }
    Process {
        id: watcher
        // What a watcher that keeps failing says reaches qs log instead of nowhere.
        stderr: SplitParser {
            onRead: line => console.warn("brightness.py watch:", line)
        }
        // Ends with the shell, even a killed one (setpriv: the kernel signals it).
        command: ["setpriv", "--pdeathsig", "TERM", "--"].concat(["python3", root.helper, "watch"])
        stdout: SplitParser {
            onRead: data => {
                try {
                    const levels = JSON.parse(data);
                    if (levels && typeof levels === "object" && !Array.isArray(levels))
                        root.applyBacklights(levels);
                } catch (e) {
                    console.warn(I18n.tr("brightness.errors.invalidOsdReading"));
                }
            }
        }
        onStarted: backoff.started()
        onExited: backoff.ended()
    }
    Backoff {
        id: backoff
        base: 2000
    }
    Timer {
        id: watcherRetry
        interval: backoff.interval
        repeat: true
        running: Config.osdEnabled && !watcher.running
        onTriggered: watcher.running = true
    }
    Process {
        id: reader
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text);
                    if (Array.isArray(data)) {
                        root.applyReading(data);
                        const names = data.filter(m => m.name !== root.primary?.name).map(m => m.name);
                        if (JSON.stringify(names) !== JSON.stringify(root.otherNames))
                            root.otherNames = names;
                        // An older read must not roll back a newer user request.
                        if (!writer.running && Object.keys(root.pending).length === 0)
                            root.requested = ({});
                    } else
                        root.error = data.error || I18n.tr("brightness.errors.readingFailed");
                } catch (e) {
                    root.error = I18n.tr("brightness.errors.readFailed");
                }
            }
        }
        onExited: (code, status) => {
            if (code !== 0 && root.error === "")
                root.error = I18n.tr("brightness.errors.readingFailed");
            if (Object.keys(root.pending).length > 0 && !throttle.running)
                Qt.callLater(root.flush);
            else if (root.stale)
                Qt.callLater(root.refresh);
        }
    }
    Process {
        id: writer
        property string failure: ""
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text);
                    if (data.error)
                        writer.failure = data.error;
                } catch (e) {
                    writer.failure = I18n.tr("brightness.errors.setFailed");
                }
            }
        }
        onExited: (code, status) => {
            if (code !== 0 || failure !== "") {
                root.error = failure || I18n.tr("brightness.errors.changeFailed");
                if (root.inFlight && !root.pending[root.inFlight.name]) {
                    const next = Object.assign({}, root.requested);
                    delete next[root.inFlight.name];
                    root.requested = next;
                }
            }
            root.inFlight = null;
            if (Object.keys(root.pending).length > 0) {
                if (!throttle.running)
                    Qt.callLater(root.flush);
            } else
                settle.restart();
        }
    }
}

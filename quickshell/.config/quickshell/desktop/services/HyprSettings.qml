pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import ".."
import "BindKeys.js" as BindKeys
import "DeviceNames.js" as DeviceNames

// Hyprland settings chosen in Settings: the keyboard layout, personal shortcuts, the language of the assistant, the
// monitors and the mouse and touchpad.
// They are kept under "hyprland" in ~/.config/desktop/shell.json (Config.set) and rendered into
// ~/.config/desktop/settings.lua by hyprsettings.py; hyprland.lua loads that before hypr.lua of the user, and
// Hyprland reloads it on its own.
Singleton {
    id: root
    readonly property var current: (Config.user.hyprland && typeof Config.user.hyprland === "object" && !Array.isArray(Config.user.hyprland)) ? Config.user.hyprland : ({})
    readonly property string layout: current.keyboard?.layout ?? ""
    readonly property string variant: current.keyboard?.variant ?? ""
    readonly property string language: current.assistantLanguage ?? ""
    readonly property var binds: Array.isArray(current.binds) ? current.binds : []
    // Per monitor name: { mode, position, scale } as chosen in Settings → Displays.
    readonly property var monitors: (current.monitors && typeof current.monitors === "object" && !Array.isArray(current.monitors)) ? current.monitors : ({})
    // The options of Settings → Mouse & Touchpad that differ from config/input.lua, by SettingsSchema.js key.
    readonly property var pointer: (current.pointer && typeof current.pointer === "object" && !Array.isArray(current.pointer)) ? current.pointer : ({})
    // A touchpad is connected (hyprctl devices, read by readDevices()): Settings shows its options.
    property bool hasTouchpad: false
    // What hyprsettings.py left out as not valid, by name (keyboard, assistantLanguage, binds.N).
    property var skipped: []
    property string error: ""
    // The layout Hyprland uses now, shown when none is chosen here.
    property string active: ""
    // Every bind Hyprland has now outside submaps, as { mask, key, description }, to warn about taken keys.
    property var taken: []
    function combo(text) {
        return BindKeys.combo(text);
    }
    // The binds already on these keys, except the one this row itself put there (same description).
    function takenBy(keys, description) {
        return BindKeys.takenBy(taken, keys, description);
    }
    // The same checks as hyprsettings.py, so a field can say what is wrong before it is saved.
    function validLayout(text) {
        return /^[a-z]{2,8}(,[a-z]{2,8})*$/.test(text);
    }
    function validVariant(text) {
        return /^[a-z0-9_-]*(,[a-z0-9_-]*)*$/.test(text);
    }
    function validKeys(text) {
        return BindKeys.valid(text);
    }
    // Empty parts drop out, so a cleared setting leaves no trace in shell.json.
    function save(next) {
        const cleaned = {};
        const keyboard = next.keyboard ?? {};
        if ((keyboard.layout ?? "") !== "")
            cleaned.keyboard = {
                layout: keyboard.layout,
                variant: keyboard.variant ?? ""
            };
        if ((next.assistantLanguage ?? "") !== "")
            cleaned.assistantLanguage = next.assistantLanguage;
        if ((next.binds ?? []).length > 0)
            cleaned.binds = next.binds;
        if (Object.keys(next.monitors ?? {}).length > 0)
            cleaned.monitors = next.monitors;
        if (Object.keys(next.pointer ?? {}).length > 0)
            cleaned.pointer = next.pointer;
        if (!Config.set("hyprland", cleaned, {})) {
            error = I18n.tr("settings.unreadable", [Config.directory + "/shell.json"]);
            return;
        }
        error = "";
        renderer.command = ["python3", Quickshell.env("HOME") + "/.local/libexec/desktop/hyprsettings.py", "render", "--json", JSON.stringify(cleaned)];
        // A save while the last one still renders runs once more after it, with this command.
        renderer.request();
    }
    function setKeyboard(layout, variant) {
        save(Object.assign({}, current, {
            keyboard: {
                layout: layout.trim(),
                variant: variant.trim()
            }
        }));
    }
    function setLanguage(language) {
        save(Object.assign({}, current, {
            assistantLanguage: language
        }));
    }
    // A monitor's settings, or null to give it back to its own rules.
    function setMonitor(name, fields) {
        const monitors = Object.assign({}, current.monitors ?? {});
        if (fields)
            monitors[name] = fields;
        else
            delete monitors[name];
        save(Object.assign({}, current, {
            monitors: monitors
        }));
    }
    // All monitors at once (the revert of Settings → Displays).
    function setMonitors(monitors) {
        save(Object.assign({}, current, {
            monitors: monitors
        }));
    }
    // Every monitor Hyprland has (hyprctl monitors all: disabled ones too), listed for Settings → Displays, the
    // Displays panel and the battery panel alike: one listing, asked for again by whichever needs it.
    property var monitorList: []
    signal monitorsListed
    function listMonitors() {
        monitorLister.request();
    }
    // The internal panel of a laptop, by the names config/displays.lua looks for.
    function isPanel(name) {
        return DeviceNames.isPanel(name);
    }
    // A monitor by connector as a person would name it (DeviceNames.displayName): the model from the listing, else
    // from the screen, which every view has without asking for a listing.
    function displayName(name) {
        const model = monitorList.find(entry => entry.name === name)?.model ?? Quickshell.screens.find(screen => screen.name === name)?.model ?? "";
        return DeviceNames.displayName(name, model, (key, args) => I18n.tr(key, args));
    }
    // The names of these connectors, by connector: two monitors of the same model are told apart by it.
    function displayNames(names) {
        return DeviceNames.distinct(names.map(name => ({
                    key: name,
                    label: displayName(name),
                    detail: name
                })));
    }
    // Settings → Displays applies a monitor for 15 seconds unless kept; then, or on Revert, the monitors from before
    // come back. Kept here rather than in the panel, which can be dropped while the countdown runs.
    property var previousMonitors: null
    property int secondsLeft: 0
    readonly property bool trying: previousMonitors !== null
    signal monitorsReverted
    function tryMonitor(name, fields) {
        // A second Apply during the countdown keeps the settings from before the first one.
        if (previousMonitors === null)
            previousMonitors = JSON.parse(JSON.stringify(monitors));
        setMonitor(name, fields);
        secondsLeft = 15;
        countdown.restart();
    }
    function keepMonitors() {
        countdown.stop();
        previousMonitors = null;
        secondsLeft = 0;
    }
    function revertMonitors() {
        countdown.stop();
        if (previousMonitors !== null)
            setMonitors(previousMonitors);
        previousMonitors = null;
        secondsLeft = 0;
        monitorsReverted();
    }
    // A pointer option; its default removes it, so shell.json keeps only what was changed.
    function setPointer(key, value, fallback) {
        const next = Object.assign({}, pointer);
        if (JSON.stringify(value) === JSON.stringify(fallback))
            delete next[key];
        else
            next[key] = value;
        save(Object.assign({}, current, {
            pointer: next
        }));
    }
    // Every pointer option back to its default (Settings → System → Advanced).
    function resetPointer() {
        save(Object.assign({}, current, {
            pointer: {}
        }));
    }
    function readDevices() {
        deviceReader.request();
    }
    function setBinds(list) {
        save(Object.assign({}, current, {
            binds: list
        }));
    }
    function readActive() {
        if (!reader.running)
            reader.running = true;
        if (!bindReader.running)
            bindReader.running = true;
    }
    Process {
        id: bindReader
        command: ["hyprctl", "binds", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.taken = JSON.parse(text).filter(bind => bind.submap === "" && !bind.mouse).map(bind => ({
                                mask: bind.modmask,
                                key: String(bind.key).toLowerCase(),
                                description: bind.description || bind.key
                            }));
                } catch (failure) {
                    root.taken = [];
                }
            }
        }
    }
    CoalescedProcess {
        id: renderer
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.skipped = JSON.parse(text).skipped ?? [];
                } catch (failure) {
                    root.skipped = [];
                }
            }
        }
        stderr: StdioCollector {
            onStreamFinished: if (text.trim() !== "")
                root.error = text.trim()
        }
        // Hyprland reloads settings.lua by itself; the layout it then uses is read again.
        onExited: activeLater.restart()
    }
    CoalescedProcess {
        id: deviceReader
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.hasTouchpad = (JSON.parse(text).mice ?? []).some(mouse => String(mouse.name).includes("touchpad"));
                } catch (failure) {
                    root.hasTouchpad = false;
                }
            }
        }
    }
    CoalescedProcess {
        id: monitorLister
        command: ["hyprctl", "monitors", "all", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.monitorList = JSON.parse(text);
                } catch (failure) {}
                root.monitorsListed();
            }
        }
    }
    Timer {
        id: countdown
        interval: 1000
        repeat: true
        onTriggered: {
            root.secondsLeft -= 1;
            if (root.secondsLeft <= 0)
                root.revertMonitors();
        }
    }
    Timer {
        id: activeLater
        interval: 700
        onTriggered: root.readActive()
    }
    Process {
        id: reader
        command: ["hyprctl", "getoption", "input:kb_layout", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.active = JSON.parse(text).str ?? "";
                } catch (failure) {
                    root.active = "";
                }
            }
        }
    }
}

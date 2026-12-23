pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import ".."

Singleton {
    id: root
    // The network views on screen (the panel and Settings → Network can both be): Wi-Fi scans while there is one.
    // One owner for scannerEnabled, which each view used to write, the last one winning.
    property var watchers: []
    readonly property bool scanning: watchers.length > 0 && Networking.wifiEnabled
    function watch(view, on) {
        const others = watchers.filter(entry => entry !== view);
        if (on)
            others.push(view);
        if (others.length !== watchers.length)
            watchers = others;
    }
    Variants {
        model: Networking.devices.values.filter(device => device.type === DeviceType.Wifi)
        delegate: QtObject {
            required property var modelData
            property var scanBinding: Binding {
                target: modelData
                property: "scannerEnabled"
                value: root.scanning
            }
        }
    }
    // Keyed by interface name: addresses, router, DNS, MAC and Wi-Fi band from network.py.
    property var details: ({})
    property var profile: null
    property string secret: ""
    property var qr: null
    property bool copied: false
    property string error: ""
    property string pendingDevice: ""
    property string pendingProfile: ""
    property var vpns: []
    property var hotspot: ({})
    property var tailscale: ({})
    // The speed test installed (network.py SPEED_TESTS), "" for none, and its last result {down, up, ping, server}.
    property string speedTestTool: ""
    property var speed: null
    readonly property bool testingSpeed: speedTester.running
    function speedTest() {
        if (speedTester.running)
            return;
        error = "";
        speed = null;
        speedTester.running = true;
    }
    // The interface asked to search again for networks, "" for none: a scan now, besides the regular ones.
    readonly property string rescanning: rescanner.running ? rescanner.device : ""
    function rescan(device) {
        if (rescanner.running)
            return;
        error = "";
        rescanner.device = device;
        rescanner.running = true;
    }
    // Seconds until network.py clears a copied password; reported by the helper.
    property int clearAfter: 0
    readonly property bool busy: operation.running || profileLoader.running || joiner.running
    readonly property bool joining: joiner.running
    readonly property string helper: Quickshell.env("HOME") + "/.local/libexec/desktop/network.py"
    signal joined
    function icon(network) {
        if (network?.device?.type === DeviceType.Wired)
            return "ethernet";
        const strength = network?.signalStrength ?? 1;
        return strength < 0.34 ? "wifi-1" : strength < 0.67 ? "wifi-2" : "wifi";
    }
    function refreshDetails(device) {
        if (!device)
            return;
        if (detailsLoader.running) {
            pendingDevice = device;
            return;
        }
        detailsLoader.command = ["python3", helper, "details", device];
        detailsLoader.running = true;
    }
    // Callers match profile.uuid, so a stale profile is never shown and need not be cleared here.
    function loadProfile(uuid) {
        // A request during a run waits for it, as a running process keeps its old command.
        if (profileLoader.running) {
            pendingProfile = uuid;
            return;
        }
        profileLoader.command = ["python3", helper, "profile", uuid];
        profileLoader.running = true;
    }
    function run(action, args) {
        if (operation.running)
            return;
        error = "";
        operation.action = action;
        operation.command = ["python3", helper, action].concat(args);
        operation.running = true;
    }
    function refreshExtras() {
        if (!extrasLoader.running)
            extrasLoader.running = true;
    }
    function joinHidden(device, ssid, psk) {
        if (joiner.running)
            return;
        error = "";
        joiner.psk = psk;
        joiner.stdinEnabled = true;
        joiner.command = ["python3", helper, "add-hidden", device, ssid].concat(psk !== "" ? ["--secure"] : []);
        joiner.running = true;
    }
    function forgetSensitive() {
        secret = "";
        qr = null;
        copied = false;
        error = "";
    }
    Process {
        id: detailsLoader
        stdout: StdioCollector {
            id: detailsData
        }
        onExited: (code, status) => {
            if (code === 0) {
                try {
                    const data = JSON.parse(detailsData.text);
                    root.details = Object.assign({}, root.details, {
                        [data.device]: data
                    });
                } catch (e) {}
            }
            if (root.pendingDevice !== "") {
                const device = root.pendingDevice;
                root.pendingDevice = "";
                root.refreshDetails(device);
            }
        }
    }
    Process {
        id: profileLoader
        stdout: StdioCollector {
            id: profileData
        }
        stderr: StdioCollector {
            id: profileErrors
        }
        onExited: (code, status) => {
            try {
                root.profile = code === 0 ? JSON.parse(profileData.text) : null;
            } catch (e) {
                root.profile = null;
            }
            if (code !== 0)
                root.error = profileErrors.text.trim();
            if (root.pendingProfile !== "") {
                const uuid = root.pendingProfile;
                root.pendingProfile = "";
                root.loadProfile(uuid);
            }
        }
    }
    Process {
        id: operation
        property string action: ""
        stdout: StdioCollector {
            id: result
        }
        stderr: StdioCollector {
            id: errors
        }
        onExited: (code, status) => {
            if (code !== 0) {
                root.error = errors.text.trim() || I18n.tr("network.errors.commandFailed", [code]);
                return;
            }
            try {
                const data = JSON.parse(result.text);
                if (operation.action === "secret")
                    root.secret = data.secret;
                else if (operation.action === "qr")
                    root.qr = data;
                else if (operation.action === "vpn-up" || operation.action === "vpn-down")
                    root.vpns = data.vpn;
                else if (operation.action === "hotspot-on" || operation.action === "hotspot-off")
                    root.hotspot = data;
                else if (operation.action === "tailscale-up" || operation.action === "tailscale-down")
                    root.tailscale = data;
                else if (operation.action === "copy-secret") {
                    root.clearAfter = data.clearAfter;
                    root.copied = true;
                    copiedTimer.restart();
                } else
                    root.profile = data;
            } catch (e) {
                root.error = I18n.tr("network.errors.commandFailed", [result.text.trim()]);
            }
        }
    }
    // A minute or so of traffic: apart from the operations, which it would hold up.
    Process {
        id: speedTester
        command: ["python3", root.helper, "speedtest"]
        stdout: StdioCollector {
            id: speedData
        }
        stderr: StdioCollector {
            id: speedErrors
        }
        onExited: (code, status) => {
            if (code !== 0) {
                root.error = speedErrors.text.trim() || I18n.tr("network.errors.commandFailed", [code]);
                return;
            }
            try {
                root.speed = JSON.parse(speedData.text);
            } catch (e) {
                root.error = I18n.tr("network.errors.commandFailed", [speedData.text.trim()]);
            }
        }
    }
    // Runs until the scan ends; the networks found arrive through Quickshell.Networking.
    Process {
        id: rescanner
        property string device: ""
        command: ["python3", root.helper, "rescan", device]
        stderr: StdioCollector {
            id: rescanErrors
        }
        onExited: (code, status) => {
            if (code !== 0)
                root.error = rescanErrors.text.trim() || I18n.tr("network.errors.commandFailed", [code]);
        }
    }
    Process {
        id: extrasLoader
        command: ["python3", root.helper, "extras"]
        stdout: StdioCollector {
            id: extrasData
        }
        onExited: (code, status) => {
            if (code !== 0)
                return;
            try {
                const data = JSON.parse(extrasData.text);
                root.vpns = data.vpn;
                root.hotspot = data.hotspot;
                root.tailscale = data.tailscale;
                root.speedTestTool = data.speedTest ?? "";
            } catch (e) {}
        }
    }
    Process {
        id: joiner
        // Handed to network.py on stdin so the password never appears in a command line.
        property string psk: ""
        stderr: StdioCollector {
            id: joinErrors
        }
        onStarted: {
            write(psk);
            psk = "";
            stdinEnabled = false;
        }
        onExited: (code, status) => {
            if (code === 0)
                root.joined();
            else
                root.error = joinErrors.text.trim() || I18n.tr("network.errors.commandFailed", [code]);
        }
    }
    Timer {
        id: copiedTimer
        interval: root.clearAfter * 1000
        onTriggered: root.copied = false
    }
}

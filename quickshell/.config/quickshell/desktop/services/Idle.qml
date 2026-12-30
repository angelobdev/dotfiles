pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import ".."

Singleton {
    id: root
    // The choice is saved, so it survives shell restarts and logins until changed.
    readonly property bool keepAwake: SessionState.keepAwake
    // On for a set time (Control Center), then off with a notification.
    readonly property real until: keepAwake ? SessionState.keepAwakeUntil : 0
    readonly property bool timed: until > 0
    property real now: Date.now()
    readonly property int minutesLeft: timed ? Math.max(1, Math.ceil((until - now) / 60000)) : 0
    readonly property string timeLeft: minutesLeft < 60 ? I18n.tr("idle.minutesLeft", [minutesLeft]) : I18n.tr("idle.hoursLeft", [Math.floor(minutesLeft / 60), minutesLeft % 60])
    // Without a limit.
    function setKeepAwake(value) {
        SessionState.setMany({
            keepAwakeUntil: 0,
            keepAwake: value
        });
    }
    function start(minutes) {
        now = Date.now();
        SessionState.setMany({
            keepAwakeMinutes: minutes,
            keepAwakeUntil: now + minutes * 60000,
            keepAwake: true
        });
    }
    Timer {
        // One that ended while the shell was off, or the computer asleep, ends at the first tick.
        running: root.timed
        interval: 1000
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            root.now = Date.now();
            if (root.until > root.now)
                return;
            root.setKeepAwake(false);
            Quickshell.execDetached(["notify-send", "--app-name=" + I18n.tr("idle.keepAwake"), "--app-icon=alarm-symbolic", I18n.tr("idle.finished"), I18n.tr("idle.finishedBody")]);
        }
    }
    // IPC and the shortcut: "toggle", "on" or "off", with an OSD of the new state.
    function request(action) {
        if (!["toggle", "on", "off"].includes(action))
            return false;
        setKeepAwake(action === "toggle" ? !keepAwake : action === "on");
        Osd.showState("coffee", I18n.tr("idle.keepAwake"), I18n.tr(keepAwake ? "common.on" : "common.off"));
        return true;
    }
    // A logind idle inhibitor, which hypridle honours (ignore_systemd_inhibit is off). The Wayland IdleInhibitor
    // of Quickshell crashed the shell whenever it closed with one active (the inhibitor is destroyed after its
    // window). cat reads a pipe from the shell, so the inhibitor goes with the shell even if it is killed.
    // Started and stopped here, not bound: one that exits while Keep awake is on (logind restarted, the inhibit
    // refused) starts again, later after each quick failure, instead of the switch saying On with nothing behind it.
    Process {
        id: inhibitor
        stdinEnabled: true
        // Ends with the shell, even a killed one (setpriv: the kernel signals it).
        command: ["setpriv", "--pdeathsig", "TERM", "--"].concat(["systemd-inhibit", "--what=idle", "--who=Desktop", "--why=" + I18n.tr("idle.keepAwake"), "--mode=block", "cat"])
        stderr: SplitParser {
            onRead: line => console.warn("systemd-inhibit:", line)
        }
        onStarted: backoff.started()
        onExited: {
            backoff.ended();
            if (root.keepAwake)
                retry.restart();
        }
    }
    onKeepAwakeChanged: {
        retry.stop();
        inhibitor.running = keepAwake;
    }
    Component.onCompleted: inhibitor.running = keepAwake
    Backoff {
        id: backoff
    }
    Timer {
        id: retry
        interval: backoff.interval
        onTriggered: if (root.keepAwake)
            inhibitor.running = true
    }
}

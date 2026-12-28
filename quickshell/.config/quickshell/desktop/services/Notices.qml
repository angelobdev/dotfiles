pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import ".."
import "../notifications/NotificationDeck.js" as NotificationDeck
import "NoticesModel.js" as NoticesModel

Singleton {
    id: root
    readonly property bool quiet: SessionState.quiet
    // Decks show only a few of these; the oldest give way, and stay in the center.
    readonly property int popupLimit: 20
    property var popupIds: []
    // With Do Not Disturb on, only reminders (services/Reminders.qml) pop up.
    readonly property var popups: server.trackedNotifications.values.filter(n => popupIds.includes(n.id) && (!quiet || reminder(n)))
    function reminder(n) {
        return n.hints?.["x-desktop-reminder"] !== undefined;
    }
    readonly property var notifications: server.trackedNotifications
    // The history outlives shell restarts as archived entries: readable and removable, but without
    // actions, since the sending app bound those to the server that has gone.
    readonly property int historyLimit: 50
    readonly property real historyAge: 7 * 24 * 3600 * 1000
    property var archived: []
    property bool historyLoaded: false
    // Arrival times of live notifications, by id; the server keeps none.
    property var arrived: ({})
    readonly property int liveCount: server.trackedNotifications.values.length
    // Live notifications newest first, then the archive; ids keep delegates when the list changes.
    readonly property var entries: server.trackedNotifications.values.slice().reverse().concat(archived).slice(0, historyLimit)
    function setQuiet(value) {
        SessionState.set("quiet", value);
    }
    // IPC and the shortcut: "toggle", "on" or "off", with an OSD of the new state.
    function request(action) {
        if (!["toggle", "on", "off"].includes(action))
            return false;
        setQuiet(action === "toggle" ? !quiet : action === "on");
        Osd.showState(quiet ? "bell-off" : "bell", I18n.tr("notifications.doNotDisturb"), I18n.tr(quiet ? "common.on" : "common.off"));
        return true;
    }
    // When an entry of entries arrived (ms), or undefined for a live one restored without a saved copy.
    function arrivalOf(entry) {
        return entry?.archived ? entry.time : arrived[entry?.id];
    }
    function hidePopup(id) {
        popupIds = popupIds.filter(value => value !== id);
    }
    function forget(id) {
        archived = archived.filter(entry => entry.id !== id);
        saveHistory.restart();
    }
    function clear() {
        const items = server.trackedNotifications.values.slice();
        for (const n of items)
            n.dismiss();
        archived = [];
        saveHistory.restart();
    }
    // Saved copies of live notifications, held until reconcile().
    property var pendingCopies: []
    // A copy still live after a config reload is dropped and gives back its arrival time; one that is not
    // was live in a Quickshell process that has gone (a restart) and joins the archive. Saving waits for this, or it
    // would drop the copies still held.
    function reconcile() {
        const next = NoticesModel.reconciled(pendingCopies, server.trackedNotifications.values, arrived, archived, historyLimit);
        arrived = next.arrived;
        archived = next.archived;
        pendingCopies = [];
        historyLoaded = true;
        saveHistory.restart();
    }
    Timer {
        id: reconcileTimer
        interval: 1500
        onTriggered: root.reconcile()
    }
    onLiveCountChanged: saveHistory.restart()
    Timer {
        id: saveHistory
        interval: 500
        onTriggered: {
            const live = server.trackedNotifications.values;
            const arrived = NoticesModel.arrivals(root.arrived, live);
            if (arrived !== root.arrived)
                root.arrived = arrived;
            // Until the file has been read, saving would replace the history with an empty one.
            if (!root.historyLoaded)
                return;
            history.entries = NoticesModel.saved(live, root.arrived, root.archived, Date.now(), root.historyLimit);
            historyFile.writeAdapter();
        }
    }
    FileView {
        id: historyFile
        path: SessionState.stateDir + "/notifications.json"
        atomicWrites: true
        printErrors: false
        adapter: JsonAdapter {
            id: history
            property var entries: []
        }
        onLoaded: {
            // Saved copies of live notifications wait until the server has restored those (a config reload
            // keeps them, but they arrive after this file): see reconcile().
            const saved = NoticesModel.restored(Array.from(history.entries ?? []), Date.now(), root.historyAge);
            root.pendingCopies = saved.copies;
            root.archived = saved.archived;
            reconcileTimer.start();
        }
        onLoadFailed: {
            root.pendingCopies = [];
            root.reconcile();
        }
    }
    NotificationServer {
        id: server
        bodySupported: true
        bodyMarkupSupported: true
        // Links in bodies are kept when NotificationText.safeUrl takes them, and opened on a click.
        bodyHyperlinksSupported: true
        actionsSupported: true
        persistenceSupported: true
        onNotification: n => {
            // Not tracked, a repeat is let go without a card or an entry in the history.
            if (NotificationDeck.duplicates(n, server.trackedNotifications.values, root.arrived, Date.now()))
                return;
            n.tracked = true;
            root.arrived = Object.assign({}, root.arrived, {
                [n.id]: Date.now()
            });
            if (!n.lastGeneration)
                root.popupIds = root.popupIds.filter(id => id !== n.id).concat(n.id).slice(-root.popupLimit);
        }
    }
}

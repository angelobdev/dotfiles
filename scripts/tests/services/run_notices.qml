import QtQuick
import QtTest
import StandIns
import "../services"

// The history over a restart and a config reload, and what pops up.
TestCase {
    name: "Notices"

    function notice(id, summary, changes) {
        return Object.assign({
            id: id,
            appName: "app",
            appIcon: "",
            desktopEntry: "app",
            summary: summary,
            body: "",
            hints: {},
            actions: [],
            lastGeneration: false,
            tracked: false
        }, changes);
    }
    function copy(source, summary, time, live) {
        return {
            live: live,
            source: source,
            appName: "app",
            appIcon: "",
            desktopEntry: "app",
            summary: summary,
            body: "",
            time: time
        };
    }

    function test_theHistory() {
        Notices.quiet;
        const server = Stand.server.trackedNotifications;
        const file = Stand.file("notifications.json");
        const now = Date.now();
        // 1 is still live (a reload) and was archived by an earlier one, 2 went with the last process, 3 is archived
        // twice, 4 is too old.
        server.values = [notice(1, "Still here")];
        file.load({
            entries: [copy(1, "Still here", now - 1000, true), copy(1, "Still here", now - 1000, false), copy(2, "Gone", now - 2000, true), copy(3, "Old", now - 3000, false), copy(3, "Old", now - 3000, false), copy(4, "Too old", now - 8 * 24 * 3600 * 1000, false), null]
        });
        compare(Notices.archived.map(entry => entry.summary), ["Still here", "Old"]);
        compare(file.writes, 0);
        tryVerify(() => Notices.historyLoaded, 3000);
        compare(Notices.archived.map(entry => [entry.summary, entry.archived, entry.live]), [["Gone", true, false], ["Old", true, false]]);
        compare(Notices.arrivalOf(server.values[0]), now - 1000);
        compare(Notices.entries.map(entry => entry.summary), ["Still here", "Gone", "Old"]);
        tryCompare(file, "writes", 1, 2000);
        compare(file.adapter.entries.map(entry => [entry.summary, entry.live, entry.time]), [["Still here", true, now - 1000], ["Gone", false, now - 2000], ["Old", false, now - 3000]]);

        Notices.forget(Notices.archived[0].id);
        compare(Notices.archived.map(entry => entry.summary), ["Old"]);

        // A new one: tracked, on screen, and its arrival time forgotten once it has gone.
        const fresh = notice(7, "New", {
            appIcon: "image://served"
        });
        Stand.server.notification(fresh);
        verify(fresh.tracked);
        server.values = server.values.concat(fresh);
        compare(Notices.popups.map(n => n.id), [7]);
        // The same again at once is let go.
        const twin = notice(8, "New");
        Stand.server.notification(twin);
        verify(!twin.tracked);
        SessionState.quiet = true;
        compare(Notices.popups.length, 0);
        SessionState.quiet = false;
        verify(Notices.arrivalOf(fresh) >= now);
        tryVerify(() => file.adapter.entries[0].summary === "New", 2000);
        compare(file.adapter.entries[0].appIcon, "");
        server.values = [server.values[0]];
        tryVerify(() => Notices.arrived[7] === undefined, 2000);
        compare(Object.keys(Notices.arrived), ["1"]);
    }
}

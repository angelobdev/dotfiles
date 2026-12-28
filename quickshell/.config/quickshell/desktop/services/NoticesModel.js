.pragma library

// The history of the notifications, which outlives the shell: Notices.qml has the server and the file.
// A live notification is saved as a copy with live: true. After a config reload the server gives it back; after a
// restart it does not, and the copy joins the archive. Ids restart at 1 in every process, so a copy matches on
// content as well.

function key(entry) {
    return [entry.time, entry.appName, entry.summary, entry.body].join("\u0001");
}

// Older files (and the reloads before reconciled()) hold the same notification more than once.
function unique(entries) {
    const seen = {};
    return entries.filter(entry => {
        if (seen[key(entry)])
            return false;
        seen[key(entry)] = true;
        return true;
    });
}

// The entry of the archive for a notification that arrived at time.
function archive(n, time) {
    // Icons served by the notification itself (image://) do not survive the server.
    const icon = n.appIcon && !n.appIcon.startsWith("image:") ? n.appIcon : "";
    return {
        id: "archived-" + time + "-" + n.id,
        source: n.id,
        archived: true,
        appName: n.appName ?? "",
        appIcon: icon,
        desktopEntry: n.desktopEntry ?? "",
        summary: n.summary ?? "",
        body: n.body ?? "",
        time: time,
        actions: []
    };
}

// What the file held: { copies: of live notifications, for reconciled(), archived }.
function restored(saved, now, age) {
    const entries = saved.filter(entry => entry && typeof entry.time === "number" && now - entry.time < age);
    return {
        copies: entries.filter(entry => entry.live === true),
        archived: unique(entries.filter(entry => entry.live !== true)).map((entry, index) => Object.assign({}, entry, {
                id: "archived-" + entry.time + "-" + index,
                live: false,
                archived: true,
                actions: []
            }))
    };
}

// The copies against the notifications the server has: one still live gives back its arrival time and goes, the
// others are archived. { arrived, archived }, the archive newest first.
function reconciled(copies, live, arrived, archived, limit) {
    const times = Object.assign({}, arrived);
    const gone = [];
    const kept = {};
    for (const copy of copies) {
        const n = live.find(item => item.id === copy.source && (item.appName ?? "") === copy.appName && (item.summary ?? "") === copy.summary && (item.body ?? "") === copy.body);
        if (n) {
            if (times[n.id] === undefined)
                times[n.id] = copy.time;
            kept[key(copy)] = true;
        } else {
            gone.push(Object.assign({}, copy, {
                id: "archived-" + copy.time + "-" + copy.source,
                live: false,
                archived: true,
                actions: []
            }));
        }
    }
    return {
        arrived: times,
        // Earlier reloads archived copies of notifications that are still live; those go too.
        archived: unique(gone.concat(archived)).filter(entry => !kept[key(entry)]).sort((a, b) => b.time - a.time).slice(0, limit)
    };
}

// The arrival times of the live notifications alone: the map is copied at every arrival, and would grow for the whole
// session. The same object when nothing goes.
function arrivals(arrived, live) {
    const kept = {};
    for (const n of live)
        if (arrived[n.id] !== undefined)
            kept[n.id] = arrived[n.id];
    return Object.keys(kept).length === Object.keys(arrived).length ? arrived : kept;
}

// What the file keeps: the live ones newest first, then the archive.
function saved(live, arrived, archived, now, limit) {
    const copies = live.slice().reverse().map(n => Object.assign(archive(n, arrived[n.id] ?? now), {
            live: true
        }));
    return copies.concat(archived).slice(0, limit).map(entry => ({
                live: entry.live === true,
                source: entry.source,
                appName: entry.appName,
                appIcon: entry.appIcon,
                desktopEntry: entry.desktopEntry,
                summary: entry.summary,
                body: entry.body,
                time: entry.time
            }));
}

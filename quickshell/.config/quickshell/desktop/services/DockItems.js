.pragma library

// The apps of the dock and their pins, from the desktop entries and the windows Dock.qml gives. The layout maths is
// dock/DockModel.js.

// Minimized windows wait in this special workspace, never shown (hypr/.config/hypr/config/windows.lua).
function isMinimized(toplevel) {
    return toplevel?.workspace?.name === "special:minimized";
}

function appIdOf(toplevel) {
    return toplevel.wayland?.appId || toplevel.lastIpcObject?.class || "";
}

// The apps closed last that the dock shows, and how many are kept: some may be pinned or open again meanwhile.
var RECENTS = 3;
var KEPT = 10;

// Pinned entries in their saved order, then running apps that are not pinned, in window creation order, then the
// recent ones, last closed first, and at the end the places (DockPlaces.shown), after a separator of their own.
// byId and lookup find a desktop entry by its id and by a window class; hidden: apps the dock leaves out.
function items(pinned, toplevels, hidden, byId, lookup, recents, places) {
    const result = [];
    const byKey = {};
    for (const id of pinned) {
        const entry = byId(id);
        if (!entry || byKey[entry.id] || hidden.includes(entry.id))
            continue;
        byKey[entry.id] = {
            key: entry.id,
            entry: entry,
            appId: entry.id,
            pinned: true,
            toplevels: []
        };
        result.push(byKey[entry.id]);
    }
    for (const toplevel of toplevels) {
        const appId = appIdOf(toplevel);
        if (appId === "" || hidden.includes(appId))
            continue;
        // Window classes rarely equal desktop-entry IDs (zen → zen-browser).
        const entry = lookup(appId);
        const key = entry?.id ?? appId;
        if (!byKey[key]) {
            byKey[key] = {
                key: key,
                entry: entry,
                appId: appId,
                pinned: false,
                toplevels: []
            };
            result.push(byKey[key]);
        }
        byKey[key].toplevels.push(toplevel);
    }
    let closed = 0;
    for (const id of recents ?? []) {
        const entry = byId(id);
        if (closed === RECENTS || !entry || byKey[entry.id] || hidden.includes(entry.id))
            continue;
        closed++;
        byKey[entry.id] = {
            key: entry.id,
            entry: entry,
            appId: entry.id,
            pinned: false,
            recent: true,
            toplevels: []
        };
        result.push(byKey[entry.id]);
    }
    const firstPlace = result.length;
    for (const place of places ?? [])
        result.push({
            key: "place:" + place.kind,
            place: place,
            entry: null,
            appId: "",
            pinned: false,
            toplevels: []
        });
    const firstRunning = result.findIndex(item => !item.pinned);
    return result.map((item, index) => Object.assign(item, {
            separatorBefore: index > 0 && (index === firstRunning || index === firstPlace),
            running: item.toplevels.length > 0,
            minimized: item.toplevels.length > 0 && item.toplevels.every(t => isMinimized(t)),
            active: item.toplevels.some(t => t.activated),
            urgent: item.toplevels.some(t => t.urgent)
        }));
}

// The recent apps once those of before that are not in now have closed: the last closed first.
function closed(recents, before, now) {
    const gone = before.filter(id => !now.includes(id));
    return gone.length === 0 ? recents : gone.concat(recents.filter(id => !gone.includes(id))).slice(0, KEPT);
}

// The pins with id moved to slot, or null when nothing moves. slot counts the pins shown in the dock; pins whose app
// is not installed keep their order at the end.
function movedPin(pinned, shown, id, slot) {
    const from = shown.indexOf(id);
    if (from === -1 || from === slot)
        return null;
    const next = shown.filter(key => key !== id);
    next.splice(Math.max(0, Math.min(slot, next.length)), 0, id);
    return next.concat(pinned.filter(p => !next.includes(p)));
}

// The window a click on a running app goes to. A second click on the focused app cycles through its windows. Else one
// already visible on the focused monitor, so focusing does not switch workspaces, then one that is not minimized: a
// minimized window comes back only when the app has nothing else open.
function target(windows, workspace) {
    const current = windows.findIndex(t => t.activated);
    if (current !== -1)
        return windows[(current + 1) % windows.length];
    return windows.find(t => t.workspace === workspace) ?? windows.find(t => !isMinimized(t)) ?? windows[0];
}

// A state by monitor name, with one value set (undefined: without it).
function assigned(map, name, value) {
    const copy = Object.assign({}, map);
    if (value === undefined)
        delete copy[name];
    else
        copy[name] = value;
    return copy;
}

// The state of the monitors in names alone; the same object when none goes.
function kept(map, names) {
    const copy = {};
    for (const name in map)
        if (names.includes(name))
            copy[name] = map[name];
    return Object.keys(copy).length === Object.keys(map).length ? map : copy;
}

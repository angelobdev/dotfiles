.pragma library

// How Hints orders the shortcuts: a few tabs, each with its sections, and the shortcuts in the order they are listed
// here. A shortcut is known by the description of its bind (hypr/config/binds.lua); one that is not here, such as those
// of the user, goes in "own". Without QML, for tst_hints_model.qml.

// Section -> its tab and its binds.
const SECTIONS = {
    open: { tab: "apps", binds: ["Applications", "Terminal", "Terminal in the current folder", "Browser", "File manager", "Files in the current folder", "Password manager", "AI assistant", "Radio & music", "Calculator"] },
    dock: { tab: "apps", binds: ["Dock", "Dock item"] },
    capture: { tab: "apps", binds: ["Screenshot · Area with editor", "Screenshot · Display with editor", "Screen recording", "Text from screen area", "QR code from screen area", "Ask the assistant about a screen area", "Color picker"] },
    tools: { tab: "apps", binds: ["Clipboard", "Emoji", "Reminders", "Zoom in", "Zoom out", "Reset zoom"] },
    own: { tab: "apps", binds: [] },
    reach: { tab: "windows", binds: ["Switch windows", "Switch windows backwards", "App windows", "Focus"] },
    arrange: { tab: "windows", binds: ["Move", "Drag window", "Window", "Resize window", "Toggle floating window", "Toggle split orientation", "Toggle pseudotiling"] },
    state: { tab: "windows", binds: ["Close window", "Minimize window", "Maximize window", "Fullscreen", "Tiled fullscreen", "Pop window out", "Window transparency"] },
    workspaces: { tab: "workspaces", binds: ["Overview", "Workspace", "Move to workspace", "Workspace layout", "Gaps on this workspace"] },
    desktop: { tab: "workspaces", binds: ["Show desktop", "Full-screen desktop", "Shelf", "Shelf · move window in or out"] },
    panels: { tab: "system", binds: ["Control Center", "Settings", "Notifications", "Calendar", "Network & Wi-Fi", "Sound & audio devices", "Battery & power", "Displays", "Hints · Keyboard shortcuts"] },
    session: { tab: "system", binds: ["Lock screen", "Suspend", "Log out", "Session menu", "Restart Quickshell"] },
    focus: { tab: "system", binds: ["Do Not Disturb", "Focus session", "Keep awake"] },
    appearance: { tab: "system", binds: ["Switch theme", "Theming", "Switch wallpaper", "Next wallpaper", "Choose wallpaper", "Show or hide the bar"] },
    media: { tab: "system", binds: ["Volume up", "Volume down", "Mute", "Microphone", "Play / pause", "Pause", "Stop", "Next", "Previous", "Brightness up", "Brightness down"] },
    gestures: { tab: "gestures", binds: [] }
};
const TABS = ["apps", "windows", "workspaces", "system", "gestures"];
const WAYS = ["left", "up", "down", "right"];
const SIZES = { narrower: "left", shorter: "up", taller: "down", wider: "right" };

// A bind that is one of a series (the numbers, the four directions): the series and its place in it.
function series(description) {
    let match = description.match(/^(Workspace|Move to workspace|Dock item) (\d+)$/);
    if (match)
        return { name: match[1], number: Number(match[2]) };
    match = description.match(/^(Focus|Move) (left|right|up|down)$/);
    if (match)
        return { name: match[1], way: match[2] };
    match = description.match(/^Window (narrower|shorter|taller|wider)$/);
    return match ? { name: "Window", way: SIZES[match[1]] } : null;
}

function sectionOf(bind) {
    const name = series(bind.description)?.name ?? bind.description;
    for (const id in SECTIONS)
        if (SECTIONS[id].binds.includes(name))
            return id;
    return /^XF86(Audio|MonBrightness)/.test(bind.key || "") ? "media" : "own";
}

// The rows, in order: { section, tab, binds, series }. One row for a series on the same modifiers, and one for what
// several keys do alike. The binds of a submap without a description are its own keys, not shortcuts.
function rows(binds) {
    const found = [];
    const byKey = {};
    for (const bind of binds) {
        if ((bind.key || "").startsWith("switch:") || bind.submap && !bind.description)
            continue;
        const described = Object.assign({}, bind, { description: bind.description || "" });
        const of = series(described.description);
        const key = of ? "series " + of.name + " " + bind.modmask : "bind " + (described.description || bind.dispatcher + " " + bind.modmask + " " + bind.key) + " " + (bind.submap || "");
        if (byKey[key]) {
            byKey[key].binds.push(described);
            continue;
        }
        const section = sectionOf(described);
        byKey[key] = { section: section, tab: SECTIONS[section].tab, binds: [described], series: of ? of.name : "" };
        found.push(byKey[key]);
    }
    const order = Object.keys(SECTIONS);
    const place = row => {
        const at = SECTIONS[row.section].binds.indexOf(row.series || row.binds[0].description);
        return order.indexOf(row.section) * 1000 + (at < 0 ? 999 : at);
    };
    for (const row of found) {
        if (row.series === "")
            continue;
        const rank = bind => {
            const of = series(bind.description);
            return of.number ?? WAYS.indexOf(of.way);
        };
        row.binds.sort((a, b) => rank(a) - rank(b));
        // Alone it reads better by its own name.
        if (row.binds.length === 1)
            row.series = "";
    }
    return found.map((row, i) => ({ row: row, at: place(row), i: i })).sort((a, b) => a.at - b.at || a.i - b.i).map(entry => entry.row);
}

// The numbers of a series, "1–10".
function span(binds) {
    const numbers = binds.map(bind => series(bind.description).number);
    return numbers[0] + "–" + numbers[numbers.length - 1];
}

function tabKey(name) {
    return "hints.tabs." + name;
}

function sectionKey(name) {
    return "hints.sections." + name;
}

// The text of a series; that of the numbers takes their span.
const SERIES = {
    "Workspace": "bindings.workspace",
    "Move to workspace": "bindings.moveToWorkspace",
    "Dock item": "bindings.dockItem",
    "Focus": "hints.series.focus",
    "Move": "hints.series.move",
    "Window": "hints.series.window"
};
function numbered(name) {
    return ["Workspace", "Move to workspace", "Dock item"].includes(name);
}

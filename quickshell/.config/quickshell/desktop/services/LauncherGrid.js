.pragma library

// The grid of the Applications view of the launcher (panels/launcher/AppsGrid.qml): the categories of the apps, the
// rows the grid draws and moving between them with the arrows. Tested by scripts/tests/tst_launcher_grid.qml.

// Each category shown and the main categories of the Desktop Menu Specification it stands for.
const categories = [
    { name: "office", of: ["Office"] },
    { name: "internet", of: ["Network"] },
    { name: "development", of: ["Development"] },
    { name: "graphics", of: ["Graphics"] },
    { name: "multimedia", of: ["AudioVideo", "Audio", "Video"] },
    { name: "games", of: ["Game"] },
    { name: "education", of: ["Education", "Science"] },
    { name: "utilities", of: ["Utility"] },
    { name: "system", of: ["System", "Settings"] }
];

// Whether an app is in a category; "" is every app.
function belongs(entry, name) {
    if (name === "")
        return true;
    const wanted = categories.find(category => category.name === name)?.of ?? [];
    return Array.from(entry.categories ?? []).some(category => wanted.includes(category));
}

// The names of the categories that hold at least one of the apps.
function used(entries) {
    return categories.map(category => category.name).filter(name => entries.some(entry => belongs(entry, name)));
}

// The rows, top to bottom: the suggested apps, a line, then the others. Each row of apps holds the position of its
// first one in the whole grid, which is what a selection counts.
function rows(suggested, entries, columns) {
    const result = [];
    let first = 0;
    function add(list) {
        for (let at = 0; at < list.length; at += columns) {
            const part = list.slice(at, at + columns);
            result.push({ first: first, entries: part });
            first += part.length;
        }
    }
    add(suggested);
    if (suggested.length > 0 && entries.length > 0)
        result.push({ first: -1, entries: [] });
    add(entries);
    return result;
}

function rowOf(grid, index) {
    return grid.findIndex(row => row.first >= 0 && index >= row.first && index < row.first + row.entries.length);
}

function at(grid, index) {
    const row = grid[rowOf(grid, index)];
    return row ? row.entries[index - row.first] : null;
}

// Where an arrow leads: across runs on to the next row, down keeps the column or takes the last app of a short row.
function move(grid, index, across, down) {
    const filled = grid.filter(row => row.first >= 0);
    if (filled.length === 0)
        return 0;
    const last = filled[filled.length - 1];
    const total = last.first + last.entries.length;
    if (across !== 0)
        return Math.max(0, Math.min(total - 1, index + across));
    const from = Math.max(0, rowOf(filled, index));
    const to = filled[from + down];
    return to ? to.first + Math.min(index - filled[from].first, to.entries.length - 1) : index;
}

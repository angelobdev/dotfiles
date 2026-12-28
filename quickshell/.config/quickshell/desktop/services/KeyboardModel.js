.pragma library

// What a key of the on-screen keyboard does: the modifiers it goes out with, the word it leaves, the page a field
// opens. Keyboard.qml keeps the state and writes to osk.py. shift: 0 off, 1 for the next key, 2 locked.

// The modifier bits of osk.py: 1 Shift, 4 Ctrl, 8 Alt. A key with modifiers of its own takes no Shift.
function mods(key, shift, ctrl, alt) {
    let value = key.mods ?? 0;
    if (!key.mods && shift > 0 && (key.shift || /^[a-z]$/.test(key.label ?? "")))
        value |= 1;
    if (ctrl)
        value |= 4;
    if (alt)
        value |= 8;
    return value;
}

// A word counts once it is finished. Moving away with an arrow or a shortcut says nothing about it.
function finishes(key) {
    return key.action === "enter" || /^[.,;:!?)]$/.test(key.label ?? "");
}

// The word being typed after this key: it starts again at anything but a letter.
function word(before, key, ctrl, alt) {
    if (key.action === "backspace")
        return before.slice(0, -1);
    return !ctrl && !alt && /^[a-zàèéìòù]$/.test(key.label ?? "") ? before + key.label : "";
}

// A second tap while shift is on for one key locks it; a tap on a lock releases it.
function tappedShift(shift, soon) {
    return shift === 0 ? 1 : shift === 1 && soon ? 2 : 0;
}

// Whether the keyboard is up after an IPC action, or undefined for an unknown one.
function shown(action, now) {
    if (!["show", "hide", "toggle", "float", "dock"].includes(action))
        return undefined;
    return action !== "hide" && (action !== "toggle" || !now);
}

// Never a password, a terminal, a URL: the fields the prediction may look at.
function predictable(purpose) {
    return ["", "normal", "alpha", "name"].includes(purpose);
}

function pageFor(purpose) {
    return ["digits", "number", "phone", "pin"].includes(purpose) ? "symbols" : "letters";
}

// Every letter by its label, the accented ones too, with Backspace and Space by their action.
function letterKeys(layout) {
    const found = {};
    for (const row of layout.pages.letters ?? []) {
        for (const key of row.keys)
            found[key.label ?? key.action] = key;
    }
    for (const variants of Object.values(layout.accents ?? {})) {
        for (const key of variants)
            found[key.label] = key;
    }
    return found;
}

// Offsets of touches from the centre of their letter, as running totals.
function touched(totals, dx, dy) {
    return {
        count: totals.count + 1,
        x: totals.x + dx,
        y: totals.y + dy,
        xx: totals.xx + dx * dx,
        yy: totals.yy + dy * dy
    };
}

// Pixels: the mean offset of a touch and how far touches spread around it.
function spread(totals) {
    if (totals.count === 0)
        return {
            count: 0
        };
    const deviation = (sum, squares) => Math.sqrt(Math.max(0, squares / totals.count - (sum / totals.count) ** 2));
    return {
        count: totals.count,
        meanX: totals.x / totals.count,
        meanY: totals.y / totals.count,
        spreadX: deviation(totals.x, totals.xx),
        spreadY: deviation(totals.y, totals.yy)
    };
}

.pragma library

// What Settings writes under "hyprland" in shell.json, and the checks of its fields: the same ones as hyprsettings.py,
// so a field can say what is wrong before it is saved. HyprSettings.qml saves and renders.

function object(value) {
    return value && typeof value === "object" && !Array.isArray(value) ? value : {};
}

function validLayout(text) {
    return /^[a-z]{2,8}(,[a-z]{2,8})*$/.test(text);
}

function validVariant(text) {
    return /^[a-z0-9_-]*(,[a-z0-9_-]*)*$/.test(text);
}

// Empty parts drop out, so a cleared setting leaves no trace in shell.json.
function cleaned(next) {
    const result = {};
    const keyboard = next.keyboard ?? {};
    if ((keyboard.layout ?? "") !== "")
        result.keyboard = {
            layout: keyboard.layout,
            variant: keyboard.variant ?? ""
        };
    if ((next.assistantLanguage ?? "") !== "")
        result.assistantLanguage = next.assistantLanguage;
    if ((next.binds ?? []).length > 0)
        result.binds = next.binds;
    if (Object.keys(next.monitors ?? {}).length > 0)
        result.monitors = next.monitors;
    if (Object.keys(next.pointer ?? {}).length > 0)
        result.pointer = next.pointer;
    return result;
}

// A monitor's settings, or null to give it back to its own rules.
function withMonitor(monitors, name, fields) {
    const next = Object.assign({}, monitors);
    if (fields)
        next[name] = fields;
    else
        delete next[name];
    return next;
}

// A pointer option; its default removes it, so shell.json keeps only what was changed.
function withPointer(pointer, key, value, fallback) {
    const next = Object.assign({}, pointer);
    if (JSON.stringify(value) === JSON.stringify(fallback))
        delete next[key];
    else
        next[key] = value;
    return next;
}

// The binds of `hyprctl binds` outside submaps, as { mask, key, description }.
function taken(binds) {
    return binds.filter(bind => bind.submap === "" && !bind.mouse).map(bind => ({
                mask: bind.modmask,
                key: String(bind.key).toLowerCase(),
                description: bind.description || bind.key
            }));
}

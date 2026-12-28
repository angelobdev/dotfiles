.pragma library

// What updates.json says (updates.py check), read so that a malformed file never stops the shell: Updates.qml watches
// the file, notifies and applies.

function parse(text) {
    try {
        const value = JSON.parse(text);
        return value && typeof value === "object" ? value : {};
    } catch (failure) {
        return {};
    }
}

function objects(items) {
    return Array.isArray(items) ? items.filter(item => item && typeof item === "object") : [];
}

// The repository against its upstream branch: { upstream, head, behind, ahead, dirty, commits, refused }, or {}.
function repository(data) {
    const value = data.repository;
    return value && typeof value === "object" && !Array.isArray(value) ? value : {};
}

function behind(repository) {
    return Number.isInteger(repository.behind) && repository.behind > 0 ? repository.behind : 0;
}

// Why the new release may not be installed (channel.py verify): "unsigned", "verifier", or "" when it may.
function refused(repository) {
    return behind(repository) > 0 && typeof repository.refused === "string" ? repository.refused : "";
}

// It can be fast-forwarded: behind its upstream, with nothing of its own and no local changes.
function pullable(repository) {
    return behind(repository) > 0 && !(repository.ahead > 0) && repository.dirty !== true && refused(repository) === "";
}

// Each update with its version, to tell the new ones. The repository by the commit its upstream is at: new commits
// are a new update.
function names(data) {
    const value = repository(data);
    const pull = behind(value) > 0 ? ["repository " + value.head] : [];
    return objects(data.packages).map(p => p.name + " " + p.version).concat(objects(data.flatpaks).map(f => f.id + " " + f.version), objects(data.firmware).map(f => "firmware " + f.name + " " + f.version), pull);
}

function added(before, next) {
    const known = names(before);
    return names(next).filter(name => !known.includes(name));
}

// Whether the restart it asks for was found in this boot ("" until read): one saved before a reboot is done with.
function restartCurrent(data, boot) {
    return !!data.restart && typeof data.restart.boot === "string" && boot !== "" && data.restart.boot === boot;
}

function restartReasons(data, boot) {
    return restartCurrent(data, boot) && Array.isArray(data.restart.reasons) ? data.restart.reasons.filter(reason => typeof reason === "string") : [];
}

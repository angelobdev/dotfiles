.pragma library

// What the state of radio.py says and which items are pinned. Radio.qml runs it and opens the picture.

// The state of the radio, stopped for anything that is not one. item: what mpv plays now, of a playlist too.
function state(value) {
    const s = value && typeof value === "object" ? value : {};
    return {
        active: Boolean(s.active),
        playing: Boolean(s.playing),
        paused: Boolean(s.paused),
        stationId: s.stationId || "",
        title: s.title || "",
        stationTitle: s.stationTitle || "",
        subtitle: s.subtitle || "",
        url: s.url || "",
        kind: s.kind || "",
        position: Number(s.position) || 0,
        item: s.item || s.url || ""
    };
}

// The state in the text of the file or of status, null when there is none to read.
function parse(text) {
    try {
        const value = JSON.parse(text);
        return value && typeof value === "object" ? value : null;
    } catch (failure) {
        return null;
    }
}

// By id or by address, with or without a slash at the end.
function isSaved(saved, target) {
    if (!target)
        return false;
    const plain = text => text.replace(/\/+$/, "");
    return saved.some(item => item.url === target || item.id === target || !!item.url && plain(item.url) === plain(target));
}

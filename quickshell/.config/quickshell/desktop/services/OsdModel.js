.pragma library

// What the on-screen display draws for a level. Osd.qml decides when it shows.

// The segments to fill. Any level above zero shows at least one. level: the segments of a backlight, -1 to count
// them from percent.
function filled(muted, level, percent, segments) {
    if (muted)
        return 0;
    if (level >= 0)
        return level;
    return percent <= 0 ? 0 : Math.max(1, Math.round(Math.min(100, percent) * segments / 100));
}

function icon(type, percent, muted) {
    if (type === "brightness")
        return "sun";
    if (type === "microphone")
        return muted ? "microphone-muted" : "microphone";
    return muted || percent === 0 ? "volume-muted" : percent < 35 ? "volume-low" : "volume-high";
}

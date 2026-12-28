.pragma library

// What the readings of the monitors change: Brightness.qml runs brightness.py, keeps the requests and signals the OSD.
// levels: by backlight device, { percent (with decimals), floor (the lowest one the keys reach) }.
// requested: by monitor name, what the user asked for and no read has confirmed yet.

function clamp(value) {
    return Math.max(1, Math.min(100, Math.round(value)));
}

function device(monitor) {
    return monitor.backend?.type === "backlight" ? monitor.backend.device : "";
}

// The keys move a backlight along the curve of brightnessctl -e4 (config/binds.lua) and stop above zero: their
// lowest level is one segment, 100% is all of them. A DDC monitor has no curve: -1.
function segments(monitor, percent, levels, count) {
    const floor = levels?.[device(monitor)]?.floor;
    if (floor === undefined || floor >= 100)
        return -1;
    const curve = level => Math.pow(level / 100, 1 / 4);
    const position = (curve(percent) - curve(floor)) / (1 - curve(floor));
    return Math.max(1, 1 + Math.round(position * (count - 1)));
}

// New levels of the backlights: { monitors, changes: [{ monitor, percent }] }. A monitor with a request keeps its own.
function sampled(monitors, previous, levels, requested) {
    const changes = [];
    const next = monitors.map(monitor => {
        const name = device(monitor);
        if (!monitor.available || !(name in levels) || requested[monitor.name] !== undefined)
            return monitor;
        if (previous[name] !== undefined && previous[name].percent !== levels[name].percent)
            changes.push({
                monitor: monitor,
                percent: levels[name].percent
            });
        return Object.assign({}, monitor, {
            percent: Math.round(levels[name].percent)
        });
    });
    return {
        monitors: next,
        changes: changes
    };
}

// A slow DDC read must not roll back newer sysfs samples on other monitors.
function overSamples(data, levels, requested) {
    return data.map(monitor => {
        const name = device(monitor);
        return monitor.available && requested[monitor.name] === undefined && name in levels ? Object.assign({}, monitor, {
            percent: Math.round(levels[name].percent)
        }) : monitor;
    });
}

// The monitors of a read whose level moved, but for what the user asked for.
function moved(data, monitors, requested) {
    return data.filter(monitor => {
        const old = monitors.find(m => m.name === monitor.name);
        return old?.available && monitor.available && old.percent !== monitor.percent && requested[monitor.name] === undefined;
    });
}

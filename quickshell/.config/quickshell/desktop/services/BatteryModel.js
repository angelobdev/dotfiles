.pragma library

// When the battery warns: the level it is at, what a change of level or power source asks for, and which devices
// with a battery of their own are low. Battery.qml reads UPower, keeps the state and acts.

function percent(fraction) {
    return Math.round((fraction ?? 0) * 100);
}

// 0 fine, 1 low, 2 critical.
function level(discharging, percent, low, critical) {
    return !discharging ? 0 : percent <= critical ? 2 : percent <= low ? 1 : 0;
}

// "reset" on the charger, "warn" at a level this discharge has not announced yet, "" for nothing to do.
function action(state) {
    // Only on the charger: a battery not yet read is not a charger.
    if (!state.discharging)
        return state.present && !state.onBattery ? "reset" : "";
    return state.level > state.announced ? "warn" : "";
}

// Whether a warning also turns Power Saver on. Once per discharge: a profile chosen after the switch stays.
function saves(announced, autoSaver) {
    return announced === 0 && autoSaver;
}

// { warn: the devices to warn about now, warned: the native paths warned about, until they charge again }. A device
// stays warned until 10 points over the limit, so a level that wobbles around it warns once.
function peripherals(devices, warned, low) {
    // A stylus comes and goes with the pen near the screen: one away keeps its warning.
    const kept = warned.filter(path => !devices.some(d => d.nativePath === path));
    const warn = [];
    for (const device of devices) {
        const value = percent(device.percentage);
        const path = device.nativePath;
        if (value > low + 10 || !warned.includes(path) && value > low)
            continue;
        kept.push(path);
        if (!warned.includes(path) && value > 0)
            warn.push(device);
    }
    return {
        warn: warn,
        warned: kept
    };
}

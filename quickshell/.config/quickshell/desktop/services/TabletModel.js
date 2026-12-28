.pragma library

// The saved rotation and which screens turned. Tablet.qml reads the posture and the sensor.

// The rotation in rotation.lua, which config/displays.lua applied at startup.
function saved(text) {
    const match = /transform\s*=\s*([0-3])/.exec(text);
    return match ? Number(match[1]) : 0;
}

// { transforms: by monitor name, turned: the names whose transform is not the known one }. A monitor seen for the
// first time has not turned.
function turned(known, monitors) {
    const transforms = {};
    for (const monitor of monitors)
        transforms[monitor.name] = monitor.transform;
    return {
        transforms: transforms,
        turned: monitors.filter(monitor => known[monitor.name] !== undefined && known[monitor.name] !== monitor.transform).map(monitor => monitor.name)
    };
}

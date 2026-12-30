.pragma library

// The saved rotation. Tablet.qml reads the posture and the sensor.

// The rotation in rotation.lua, which config/displays.lua applied at startup.
function saved(text) {
    const match = /transform\s*=\s*([0-3])/.exec(text);
    return match ? Number(match[1]) : 0;
}

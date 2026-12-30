.pragma library

// The shape of the fan a folder of the dock opens in (DockFan.qml), kept apart so scripts/tests can exercise it: the
// files stand one above the other on a circle that leans to the right, the more the higher.

var RADIUS = 2000;

// How many files fit in height above the dock, with a row left for the folder itself.
function capacity(height, step, most) {
    return Math.max(0, Math.min(most, Math.floor(height / step) - 1));
}

// Where a row stands, from the dock up: its icon is x to the right and y above the folder, turned by angle degrees.
// room: how far right an icon can go.
function place(index, step, room) {
    const y = (index + 0.5) * step;
    const x = RADIUS - Math.sqrt(RADIUS * RADIUS - y * y);
    return {
        x: Math.min(x, Math.max(0, room)),
        y: y,
        angle: x <= room ? Math.asin(y / RADIUS) * 180 / Math.PI : 0
    };
}

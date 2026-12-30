.pragma library

// The look of liquid glass at a density, 0 (clear) to 1 (dense), for the glass the shell draws itself (GlassLens.qml):
// the same table as GLASS_LOOKS in theme_core.py, which gives desktop-hypr its own (scripts/tests/test_theme.py compares
// them). blur is a radius here, in logical pixels, for the blur_strength at the same place.
var LOOKS = {
    "dark": {
        "blur": [2, 7, 20],
        "tint": [0.16, 0.32, 0.62],
        "brightness": [0.95, 0.94, 0.92],
        "adaptive_dim": [0.38, 0.5, 0.5],
        "adaptive_boost": [0.08, 0.14, 0.14],
        "saturation": [1.2, 1.2, 1.2]
    },
    "light": {
        "blur": [2, 7, 20],
        "tint": [0.3, 0.5, 0.74],
        "brightness": [1.0, 1.0, 1.0],
        "adaptive_dim": [0.0, 0.0, 0.0],
        "adaptive_boost": [0.75, 0.75, 0.75],
        "saturation": [1.3, 1.3, 1.3]
    }
};

function look(light, density) {
    const at = Math.min(1, Math.max(0, density)) * 2;
    const first = Math.min(1, Math.floor(at));
    const values = {};
    for (const [key, steps] of Object.entries(LOOKS[light ? "light" : "dark"]))
        values[key] = steps[first] + (steps[first + 1] - steps[first]) * (at - first);
    return values;
}

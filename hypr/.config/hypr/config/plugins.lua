-- Loaded plugins expose these APIs after hyprpm reload; guards also allow recovery
-- and --verify-config without loading native code.
local plugins = hl.plugin or {}
local theme = require("config.theme")

-- Hyprspace left the bundle, but a session started before that still has it loaded: its own gestures stay off.
if plugins.overview then
    hl.config({ plugin = { overview = { disableGestures = true } } })
end

-- The same for hyprgrass, whose touchscreen desktop-hypr has (input.lua): without gestures it lets every touch through.
if plugins.hyprgrass then
    hl.config({ plugin = { hyprgrass = { resize_on_border_long_press = false, hold_touches = false, touch_as_pointer = false, debug = { send_cancel = false } } } })
end

-- And for hyprglass, whose glass desktop-hypr draws (below).
if plugins.hyprglass then
    plugins.hyprglass.config({ enabled = false, layers = { enabled = false } })
end

-- Every shell surface of glass (the panels are solid, components/SolidCard.qml), the same list as the desktop-glass
-- blur rule (rules.lua). The bar has none: it is left out rather than glassing its glyphs.
local surfaces = { "desktop-dock", "desktop-overlay", "desktop-launcher", "desktop-notifications", "desktop-osd",
    "desktop-tray-menu", "desktop-osk", "desktop-authentication" }

-- The glass of desktop-hypr (native/desktop-hypr/glass.cpp); an older one, loaded until the next login, has not this lens.
if plugins.desktop and plugins.desktop.version() >= 4 then
    local tuning = theme.glassStyle == "liquid" and theme.glassTuning or {}
    local dark = theme.mode ~= "light"
    -- A restrained glass for most themes; the liquid one is that of Glass, whose density brings its numbers
    -- (theme_core.py glass_look).
    local look = theme.glassStyle == "liquid" and {
        blur = 0.75, refraction = 0.8, chroma = 0.3, brightness = 0.94, contrast = 1, saturation = 1.2, dim = 0.5, boost = 0.14,
        glow = 0.397, shine = 0.985, angle = 326, bevel = 0.5,
    } or {
        blur = 1.5, refraction = 0.15, chroma = 0, brightness = dark and 0.82 or 1.12, contrast = dark and 0.9 or 0.92,
        saturation = dark and 0.85 or 0.9, dim = dark and 0.4 or 0, boost = dark and 0 or 0.4, glow = 0.12, shine = 0.15, angle = 0,
        bevel = 0,
    }
    -- A wide edge, sharper than the middle of the glass.
    look.rim = 40
    look.clarity = theme.glassStyle == "liquid" and 0.75 or 0
    look.reflection = theme.glassStyle == "liquid" and 0.25 or 0
    for name, option in pairs({ blur = "blur_strength", refraction = "refraction_strength", chroma = "chromatic_aberration",
        rim = "edge_thickness_px", brightness = "brightness", dim = "adaptive_dim", boost = "adaptive_boost",
        saturation = "saturation", glow = "fresnel_strength", shine = "specular_strength", bevel = "bevel_strength",
        grain = "noise_strength" }) do
        if type(tuning[option]) == "number" then
            look[name] = tuning[option]
        end
    end
    look.height = (tuning.edge_height or 40) / 40
    look.reflection = tuning.fresnel_reflection or look.reflection
    local options = {
        glass = theme.reduceEffects and 0 or 1,
        glass_layers = table.concat(surfaces, ","),
        -- The shadow around the pieces of liquid glass stays under this (assets/shaders/edge.frag), as that of the
        -- launcher does with other themes (rules.lua).
        glass_threshold = theme.glassStyle == "liquid" and 0.26 or 0.28,
        -- RRGGBBAA to AARRGGBB.
        glass_tint = (theme.glassTint >> 8) | ((theme.glassTint & 0xff) << 24),
    }
    for name, value in pairs(look) do
        options["glass_" .. name] = value
    end
    hl.config({ plugin = { desktop = options } })
end

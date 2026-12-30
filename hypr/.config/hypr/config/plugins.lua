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

-- Every shell surface of glass (the panels are solid, components/SolidCard.qml), the same list as the desktop-glass
-- blur rule (rules.lua). The bar has none: it is left out rather than glassing its glyphs.
local surfaces = { "desktop-dock", "desktop-overlay", "desktop-launcher", "desktop-notifications", "desktop-osd",
    "desktop-tray-menu", "desktop-osk", "desktop-authentication" }

-- The glass of desktop-hypr (native/desktop-hypr/glass.cpp), from its version 3 on. It takes the place of hyprglass;
-- while both are loaded, hyprctl eval 'desktop_glass("hyprglass")' shows the other one until the next reload, and
-- desktop_glass("desktop") goes back.
local desktop = plugins.desktop
local own = desktop ~= nil and desktop.version() >= 3
if own then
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
    -- The lens of version 4: a wide edge, sharper than the middle of the glass. Before it, the edge of hyprglass.
    local lens = desktop.version() >= 4
    look.rim = 40
    if lens then
        look.clarity = theme.glassStyle == "liquid" and 0.75 or 0
        look.reflection = theme.glassStyle == "liquid" and 0.25 or 0
    end
    for name, option in pairs({ blur = "blur_strength", refraction = "refraction_strength", chroma = "chromatic_aberration",
        rim = "edge_thickness_px", brightness = "brightness", dim = "adaptive_dim", boost = "adaptive_boost",
        saturation = "saturation", glow = "fresnel_strength", shine = "specular_strength", bevel = "bevel_strength",
        grain = "noise_strength" }) do
        if type(tuning[option]) == "number" then
            look[name] = tuning[option]
        end
    end
    if lens then
        look.height = (tuning.edge_height or 40) / 40
        look.reflection = tuning.fresnel_reflection or look.reflection
    else
        look.rim = 13
    end
    local options = {
        glass = theme.reduceEffects and 0 or 1,
        glass_layers = table.concat(surfaces, ","),
        -- The shadow around the pieces of liquid glass stays under this (assets/shaders/edge.frag), as that of the
        -- launcher does with other themes (rules.lua).
        glass_threshold = theme.glassStyle == "liquid" and 0.26 or 0.28,
        -- RRGGBBAA, as hyprglass takes it, to AARRGGBB.
        glass_tint = (theme.glassTint >> 8) | ((theme.glassTint & 0xff) << 24),
    }
    for name, value in pairs(look) do
        options["glass_" .. name] = value
    end
    hl.config({ plugin = { desktop = options } })
end

function desktop_glass(name)
    local ours = own and name ~= "hyprglass"
    if own then
        hl.config({ plugin = { desktop = { glass = ours and not theme.reduceEffects and 1 or 0 } } })
    end
    if plugins.hyprglass then
        local on = not ours and not theme.reduceEffects
        plugins.hyprglass.config({ enabled = on, layers = { enabled = on } })
    end
end

if plugins.hyprglass then
    local glass = plugins.hyprglass
    -- The glass brightness follows the theme: the dynamic theme can be light.
    -- The theme picks the look (glassStyle): "desktop" is restrained, "liquid" refracts like macOS glass.
    local style = theme.glassStyle == "liquid" and "liquid" or "desktop"
    -- On 0.57.1 the glass caches never notice a window changing behind them: an open panel, the assistant
    -- console or a translucent terminal showed a frozen copy of what was behind (verification log,
    -- 2026-11-03). Layers re-render every frame (force_live_resample) and windows re-sample every frame
    -- (no background_cache), at some GPU cost while glass is on screen.
    -- Reduce effects (Theming panel) turns the glass off on windows and shell surfaces alike; the plugin stays
    -- loaded, since swapping it in a running session is not safe.
    glass.config({
        enabled = not own and not theme.reduceEffects,
        default_theme = theme.mode == "light" and "light" or "dark",
        default_preset = style,
        layers = { enabled = not own and not theme.reduceEffects, force_live_resample = true },
        windows = { background_cache = false },
    })
    glass.preset("desktop", {
        inherits = "subtle",
        blur_strength = 1.5,
        blur_iterations = 3,
        refraction_strength = 0.15,
        chromatic_aberration = 0.0,
        lens_distortion = 0.0,
        fresnel_strength = 0.12,
        specular_strength = 0.15,
        tint_color = theme.glassTint,
    })
    -- Frosted glass: the edge bends what is behind it, with a touch of dispersion, around a flat center. How frosted
    -- (blur, brightness, light on the edge) is the density of the theme: theme.glassTuning brings those, for its mode
    -- (theme_core.py glass_look); the ones here are the default density of a dark theme.
    local liquid = {
        inherits = "subtle",
        blur_strength = 0.75,
        blur_iterations = 3,
        noise_strength = 0.0,
        refraction_strength = 0.8,
        refraction_flow = 1.0,
        refraction_spread = 0.0,
        chromatic_aberration = 0.3,
        lens_distortion = 0.0,
        edge_thickness_px = 13,
        edge_height = 0,
        fresnel_strength = 0.397,
        fresnel_reflection = 0.0,
        specular_strength = 0.985,
        specular_angle = 326.0,
        bevel_strength = 0.5,
        bevel_size = 1.5,
        bevel_shadow = 0.25,
        brightness = 0.94,
        contrast = 1.0,
        saturation = 1.2,
        vibrancy = 0.0,
        adaptive_dim = 0.5,
        adaptive_boost = 0.14,
        tint_color = theme.glassTint,
    }
    -- The values changed in the Theming panel for this theme; those of the edge are for the lens of desktop-hypr.
    local edge = { edge_thickness_px = true, edge_height = true, fresnel_reflection = true }
    for option, value in pairs(theme.glassTuning) do
        if type(option) == "string" and type(value) == "number" and not edge[option] then
            liquid[option] = value
        end
    end
    glass.preset("liquid", liquid)
    -- Shell surfaces draw their own lit edge at their radius (components/GlassEdge.qml) and lay their own colour over
    -- the glass. The bevel of contour glass rounds its corners differently (the contour is smoothed), which drew a
    -- second border inside them; there the bevel is off. Windows keep it: their glass follows decoration.rounding
    -- exactly.
    glass.preset("liquid-surface", { inherits = "liquid", bevel_strength = 0.0, tint_color = 0x00000000 })
    -- 0.2 excludes the almost transparent fullscreen overlay dismissal area.
    for _, namespace in ipairs(surfaces) do
        -- Liquid glass follows each shape a surface draws (every card and toast gets its own rim);
        -- the desktop look keeps the alpha mask.
        glass.layer(namespace, {
            preset = style == "liquid" and "liquid-surface" or "desktop",
            -- The shadow around the pieces of liquid glass stays under this (assets/shaders/edge.frag), as that of the
            -- launcher does with other themes (rules.lua).
            mask_threshold = namespace == "desktop-launcher" and style ~= "liquid" and 0.28 or style == "liquid" and 0.26 or 0.2,
            mask_mode = style == "liquid" and "contour" or "auto",
        })
    end
end

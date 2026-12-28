-- Loaded plugins expose these APIs after hyprpm reload; guards also allow recovery
-- and --verify-config without loading native code.
local plugins = hl.plugin or {}
local theme = require("config.theme")
local shell = require("config.util").shell

if plugins.overview then
    hl.config({
        plugin = {
            overview = {
                disableGestures = true, -- The gestures are in input.lua.
                panelHeight = 200,
                -- Do not reserve the overview strip or render shell bars in previews.
                affectStrut = false,
                hideTopLayers = true,
                hideOverlayLayers = true,
                hideRealLayers = true,
                showNewWorkspace = true,
                showSpecialWorkspace = false,
                exitOnSwitch = true,
            }
        }
    })
end

if plugins.overview then
    -- Nothing calls it: the shell has its own overview (services/Overview.qml). To compare the two while the plugin is
    -- still installed: hyprctl eval 'desktop_overview("eDP-1")'.
    function desktop_overview(monitor)
        hl.dispatch(hl.dsp.focus({ monitor = monitor }))
        plugins.overview.toggle()
    end
end

if plugins.hyprgrass then
    local touch = plugins.hyprgrass
    hl.config({
        plugin = {
            hyprgrass = {
                sensitivity = 4.0,
                long_press_delay = 400,
                resize_on_border_long_press = true,
                -- Gesture touches never reach the window under them (upstream, on by default).
                hold_touches = true,
                -- One finger is the pointer on clients without touch, such as Kitty (local patch).
                touch_as_pointer = true,
            }
        }
    })
    -- No edge swipes: they are not always recognised. Not those of the touchpad, which
    -- are of macOS (input.lua): four fingers act on windows and the overview. The rest is in the assist button.
    local function swipe(fingers, direction, action)
        touch.bind({
            pattern = {
                kind = "swipe",
                fingers = fingers,
                direction = direction
            },
            action = action,
        })
    end
    -- Workspaces switch as soon as the swipe is recognised (about 40 px), not along with the fingers: the
    -- live workspace gesture commits only past workspace_swipe_cancel_ratio of the screen width, half of it,
    -- while the app under the fingers scrolls. As on the touchpad, fingers left bring the next workspace.
    swipe(3, "left", hl.dsp.focus({ workspace = "r+1" }))
    swipe(3, "right", hl.dsp.focus({ workspace = "r-1" }))
    swipe(3, "up", hl.dsp.exec_cmd(shell .. " toggle launcher"))
    swipe(3, "down", hl.dsp.exec_cmd(shell .. " toggle controls"))
    touch.bind({
        pattern = {
            kind = "longpress",
            fingers = 3
        },
        action = hl.dsp.exec_cmd(shell .. " assist toggle"),
    })
    -- Two fingers held, then moved, drag the window under them like Super and the mouse (a two-finger
    -- scroll moves at once, so it never becomes a long press).
    touch.bind({
        pattern = {
            kind = "longpress",
            fingers = 2
        },
        action = hl.dsp.window.drag(),
        mouse = true,
    })
    -- Three fingers pinched zoom the screen: apart zooms in, together zooms out (Hyprland names the directions
    -- the other way round, input.lua).
    for direction, action in pairs({ pinchin = "in", pinchout = "out" }) do
        touch.bind({
            pattern = {
                kind = "pinch",
                fingers = 3,
                direction = direction
            },
            action = hl.dsp.exec_cmd(shell .. " zoom " .. action),
        })
    end
    -- The window follows to the workspace beside it, empty ones included.
    swipe(4, "left", hl.dsp.window.move({ workspace = "r-1" }))
    swipe(4, "right", hl.dsp.window.move({ workspace = "r+1" }))
    swipe(4, "down", hl.dsp.exec_cmd(shell .. " toggle notifications"))
    swipe(4, "up", function()
        hl.dispatch(hl.dsp.event("desktop-overview toggle"))
    end)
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
        enabled = not theme.reduceEffects,
        default_theme = theme.mode == "light" and "light" or "dark",
        default_preset = style,
        layers = { enabled = not theme.reduceEffects, force_live_resample = true },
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
    -- The values changed in the Theming panel for this theme (theme.py keeps the same defaults).
    for option, value in pairs(theme.glassTuning) do
        if type(option) == "string" and type(value) == "number" then
            liquid[option] = value
        end
    end
    glass.preset("liquid", liquid)
    -- Shell surfaces draw their own lit edge at their radius (components/GlassEdge.qml) and lay their own colour over
    -- the glass. The bevel of contour glass rounds its corners differently (the contour is smoothed), which drew a
    -- second border inside them; there the bevel is off. Windows keep it: their glass follows decoration.rounding
    -- exactly.
    glass.preset("liquid-surface", { inherits = "liquid", bevel_strength = 0.0, tint_color = 0x00000000 })
    -- Every shell surface of glass (the panels are solid, components/SolidCard.qml), the same list as the desktop-glass blur rule (rules.lua). The bar
    -- has none: it is left out rather than glassing its glyphs. 0.2 excludes the almost transparent
    -- fullscreen overlay dismissal area.
    for _, namespace in ipairs({ "desktop-dock", "desktop-overlay", "desktop-launcher", "desktop-notifications", "desktop-osd",
        "desktop-tray-menu", "desktop-osk", "desktop-authentication" }) do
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

if plugins.hyprcapture then
    hl.config({
        plugin = {
            hyprcapture = {
                default_mode = "region",
                fullscreen_scope = "current",
                overlay_scope = "focus",
                allow_quick = true,
                save = true,
                clipboard = true,
                notification_backend = "system",
                save_dir = "$XDG_PICTURES_DIR/Screenshots",
            }
        }
    })
end

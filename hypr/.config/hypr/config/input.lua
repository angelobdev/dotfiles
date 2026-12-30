local shell = require("config.util").shell

local M = {}

-- The keyboard layout the system has (localectl set-x11-keymap writes it for X11 and Wayland sessions alike), else
-- the console's keymap, else us. ~/.config/desktop/hypr.lua can set another one.
local function system_layout()
    local file = io.open("/etc/X11/xorg.conf.d/00-keyboard.conf")
    if file then
        local text = file:read("*a") or ""
        file:close()
        local layout = text:match('Option%s+"XkbLayout"%s+"([^"]+)"')
        if layout then
            return layout, text:match('Option%s+"XkbVariant"%s+"([^"]*)"') or ""
        end
    end
    file = io.open("/etc/vconsole.conf")
    if file then
        local text = file:read("*a") or ""
        file:close()
        -- Console keymaps add a suffix to the XKB name: de-latin1, fr-latin9.
        local keymap = text:match('KEYMAP="?([%w_]+)')
        if keymap then
            return keymap, ""
        end
    end
    return "us", ""
end

local layout, variant = system_layout()

-- The pointer defaults of Settings → Mouse & Touchpad (SettingsSchema.js) are these values: change both together.
hl.config({
    input = {
        kb_layout = layout,
        kb_variant = variant,
        follow_mouse = 1,
        sensitivity = 0,
        touchpad = {
            natural_scroll = true,
            tap_to_click = false,
            disable_while_typing = true,
            clickfinger_behavior = true,
            scroll_factor = 1
        },
    },
    misc = {
        middle_click_paste = false
    }
})

-- The touchpad's own settings from Settings → Mouse & Touchpad (settings.lua, written by hyprsettings.py): its
-- speed, acceleration, switch and scroll method, which input would give every pointer. Set on each touchpad by
-- name: those Hyprland lists now, and those connected when the settings were saved (known), as Hyprland may not
-- list devices yet when it loads its configuration at login.
function M.touchpads(fields, known)
    local names = {}
    for _, name in ipairs(known or {}) do
        names[name] = true
    end
    for _, device in ipairs(hl.get_devices and hl.get_devices() or {}) do
        local name = device.name
        if device.type == "pointer" and type(name) == "string" and name:find("touchpad", 1, true) then
            names[name] = true
        end
    end
    local sorted = {}
    for name in pairs(names) do
        sorted[#sorted + 1] = name
    end
    table.sort(sorted)
    for _, name in ipairs(sorted) do
        local spec = { name = name }
        for key, value in pairs(fields) do
            spec[key] = value
        end
        hl.device(spec)
    end
end

-- The gestures of macOS, with three or four fingers alike, on the touchpad and on the touchscreen: left and right the
-- workspaces, up the overview (Mission Control), down the windows of the active app (App Exposé; out of the overview
-- while it is open), thumb and three fingers together the apps, apart the desktop (showdesktop.lua).
-- desktop-hypr (native/desktop-hypr/gestures.cpp) reads all of those of the touchscreen, and up on the touchpad, so
-- that the workspaces and the overview follow the fingers; what it only recognises it asks for here, by name.
local gestures = {
    down = function() hl.exec_cmd(shell .. " switcher app") end,
    together = function(fingers) hl.exec_cmd(shell .. (fingers >= 4 and " toggle launcher apps" or " zoom out")) end,
    apart = function(fingers)
        if fingers >= 4 then
            desktop_show()
        else
            hl.exec_cmd(shell .. " zoom in")
        end
    end,
    -- Three fingers held.
    hold = function() hl.exec_cmd(shell .. " assist toggle") end,
}
-- A finger held on the border of a window resizes it; the windows are farther apart meanwhile, to show that it took.
local gaps
function gestures.resizing()
    gaps = hl.get_config("general.gaps_in")
    if type(gaps) == "table" then
        local wider = {}
        for side, size in pairs(gaps) do
            wider[side] = size + 10
        end
        hl.config({ general = { gaps_in = wider } })
    elseif type(gaps) == "number" then
        hl.config({ general = { gaps_in = gaps + 10 } })
    end
end
function gestures.resized()
    if gaps then
        hl.config({ general = { gaps_in = gaps } })
        gaps = nil
    end
end
function desktop_gesture(name, fingers)
    if gestures[name] then
        gestures[name](fingers)
    end
end

local desktop = (hl.plugin or {}).desktop
local overview_follows = desktop and desktop.version() >= 2
for _, fingers in ipairs({ 3, 4 }) do
    hl.gesture({ fingers = fingers, direction = "horizontal", action = "workspace" })
    if not overview_follows then
        hl.gesture({
            fingers = fingers,
            direction = "up",
            action = function() hl.dispatch(hl.dsp.event("desktop-overview open")) end
        })
    end
    hl.gesture({ fingers = fingers, direction = "down", action = gestures.down })
end
-- Hyprland names the directions the other way round from how they feel: pinchin is the fingers moving apart.
hl.gesture({ fingers = 4, direction = "pinchout", action = function() gestures.together(4) end })
hl.gesture({ fingers = 4, direction = "pinchin", action = function() gestures.apart(4) end })

-- Settings → Tablet and touch: one finger from the edges of the touchscreen (gestures.cpp), on unless turned off there.
function M.edge_swipes(enabled)
    if desktop and desktop.version() >= 5 then
        hl.config({ plugin = { desktop = { edge_swipes = enabled and 1 or 0 } } })
    end
end

return M

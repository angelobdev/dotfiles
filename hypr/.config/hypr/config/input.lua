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

-- The touchpad gestures of macOS, with three or four fingers alike: left and right the workspaces, up the overview
-- (Mission Control), down the windows of the active app (App Exposé; out of the overview while it is open).
for _, fingers in ipairs({ 3, 4 }) do
    hl.gesture({ fingers = fingers, direction = "horizontal", action = "workspace" })
    hl.gesture({
        fingers = fingers,
        direction = "up",
        action = function()
            -- Recognised, then played: a gesture that follows the fingers would send "track VALUE" as they move and
            -- "commit" or "cancel" when they leave (services/Overview.qml), which hl.gesture cannot do.
            hl.dispatch(hl.dsp.event("desktop-overview open"))
        end
    })
    hl.gesture({
        fingers = fingers,
        direction = "down",
        action = function()
            hl.exec_cmd(shell .. " switcher app")
        end
    })
end

-- Thumb and three fingers, which a touchpad reports as four: together the apps, apart the desktop (showdesktop.lua).
-- Hyprland names the directions the other way round from how they feel: pinchin is the fingers moving apart.
hl.gesture({
    fingers = 4,
    direction = "pinchout",
    action = function()
        hl.exec_cmd(shell .. " toggle launcher apps")
    end
})

hl.gesture({
    fingers = 4,
    direction = "pinchin",
    action = function()
        desktop_show()
    end
})

return M

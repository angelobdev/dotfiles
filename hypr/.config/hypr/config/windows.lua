-- Floating windows behave as on other desktops: a title bar with minimize, maximize and close that drags the window
-- and resizes it from its edges (hyprbars, loaded with the other plugins), maximize that fills the screen between the
-- bar and the dock and gives the size back, and minimize, which hides a window in special:minimized until the dock,
-- its menu or Alt + Tab brings it back (services/Dock.qml). Tiled windows have no bar: their place is their tile.
-- Applications that draw their own title bar (GTK, browsers, Electron) keep it: the local hyprbars patch gives a bar
-- only to those that ask the compositor for one. Their own minimize and maximize buttons reach here through it too.
local theme = require("config.theme")
local util = require("config.util")

local SPECIAL = "special:minimized"
-- Window address -> the workspace it was minimized from: an id, or the name of a special workspace. Lua state does
-- not survive a reload, so the old config writes it down as it unloads and the new one reads it back (console.lua).
local FILE = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/desktop-minimized"
local origins = {}

local saved = io.open(FILE, "r")
if saved then
    for line in saved:lines() do
        local address, origin = line:match("^(0x%x+) (.+)$")
        if address then
            origins[address] = tonumber(origin) or origin
        end
    end
    saved:close()
    os.remove(FILE)
end

hl.on("config.unload", function()
    if next(origins) == nil then
        return
    end
    local file = io.open(FILE, "w")
    if not file then
        return
    end
    for address, origin in pairs(origins) do
        file:write(address, " ", tostring(origin), "\n")
    end
    file:close()
end)

-- The shell knows Hyprland addresses without 0x, Lua with it.
local function find(address)
    if type(address) ~= "string" or address == "" then
        return nil
    end
    if address:sub(1, 2) ~= "0x" then
        address = "0x" .. address
    end
    return hl.get_window("address:" .. address)
end

local function selector(window)
    return "address:" .. window.address
end

local function minimized(window)
    return window.workspace ~= nil and window.workspace.name == SPECIAL
end

-- The focused window, or the one at that address. Called by the minimize button of the title bar, the dock and
-- the window menus with `hyprctl eval`.
function desktop_window_minimize(address)
    local window = address and find(address) or util.active_window()
    if not window or not window.workspace or minimized(window) then
        return
    end
    local workspace = window.workspace
    origins[window.address] = workspace.name:sub(1, 8) == "special:" and workspace.name or workspace.id
    hl.dispatch(hl.dsp.window.move({ workspace = SPECIAL, follow = false, window = selector(window) }))
end

-- Back on the workspace it left, which comes to the front, and focused. A window that is not minimized is focused.
function desktop_window_restore(address)
    local window = find(address)
    if not window then
        return
    end
    if minimized(window) then
        local origin = origins[window.address] or hl.get_active_workspace().id
        origins[window.address] = nil
        hl.dispatch(hl.dsp.window.move({ workspace = origin, follow = false, window = selector(window) }))
    end
    hl.dispatch(hl.dsp.focus({ window = selector(window) }))
end

-- A minimize asked for by the application (its own button, forwarded by the patched hyprbars) or by a taskbar
-- through wlr-foreign-toplevel; the taskbar can also ask to restore.
hl.on("window.minimize", function(window, minimize)
    if not window then
        return
    end
    if minimize then
        desktop_window_minimize(window.address)
    elseif minimized(window) then
        desktop_window_restore(window.address)
    end
end)

hl.on("window.close", function(window)
    if window then
        origins[window.address] = nil
    end
end)

local bars = (hl.plugin or {}).hyprbars
if not bars then
    return
end

local maximize = [[hyprctl dispatch 'hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" })']]
hl.config({
    plugin = {
        hyprbars = {
            bar_height = 32,
            bar_color = theme.titleBar,
            ["col.text"] = theme.titleText,
            bar_text_font = theme.titleFont,
            bar_text_size = 10,
            bar_text_weight = "semibold",
            bar_padding = 10,
            bar_button_padding = 8,
            -- Part of the window: its border and shadow go around the bar, and the rounding is the window's.
            bar_part_of_window = true,
            bar_precedence_over_border = true,
            bar_blur = false,
            on_double_click = maximize,
        }
    }
})
-- Right to left: the first button is the rightmost. A click focuses the window before the action runs.
for _, button in ipairs({
    { icon = "✕", action = [[hyprctl dispatch 'hl.dsp.window.close()']] },
    { icon = "□", action = maximize },
    { icon = "–", action = [[hyprctl eval 'desktop_window_minimize()']] },
}) do
    bars.add_button({
        bg_color = theme.titleButton,
        fg_color = theme.titleText,
        size = 18,
        icon = button.icon,
        action = button.action,
    })
end

-- Tiled windows have no bar (the rule follows the window when it floats or tiles again), and neither have the empty
-- helper windows X11 apps use while dragging (rules.lua).
hl.window_rule({
    name = "desktop-title-bar-tiled",
    match = { float = false },
    ["hyprbars:no_bar"] = true,
})
hl.window_rule({
    name = "desktop-title-bar-xwayland-helpers",
    match = { class = "^$", title = "^$", xwayland = true },
    ["hyprbars:no_bar"] = true,
})

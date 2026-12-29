-- Floating windows behave as on other desktops: a title bar with minimize, maximize and close that drags the window
-- and resizes it from its edges (desktop-hypr, the plugin of native/), maximize that fills the screen between the
-- bar and the dock and gives the size back, and minimize, which hides a window in special:minimized until the dock,
-- its menu or Alt + Tab brings it back (services/Dock.qml). Tiled windows have no bar: their place is their tile.
-- Applications that draw their own title bar (GTK, browsers, Electron, Qt 6) keep it, the others get the one of the
-- plugin. Their own minimize and maximize buttons reach here through it too.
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

-- A minimize asked for by the application (its own button, forwarded by desktop-hypr) or by a taskbar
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

local plugins = hl.plugin or {}
-- The plugin before desktop-hypr, still loaded until the next login after the update that replaced it.
if plugins.hyprbars then
    hl.config({ plugin = { hyprbars = { enabled = false } } })
end
if not plugins.desktop then
    return
end

-- The bar of the desktop, in the colours, the font and the icons of a GTK header bar: the one Qt applications draw has
-- the same, from title-bar.conf. Which windows get one is the plugin's: a window rule corrects it for an application
-- (["desktop:title_bar"] = "app", "desktop" or "none").
hl.config({
    plugin = {
        desktop = {
            title_bar = theme.titleBar,
            title_bar_inactive = theme.titleBarInactive,
            title_text = theme.titleText,
            title_font = theme.titleFont,
            title_font_size = theme.titleFontSize,
            icon_close = theme.titleClose,
            icon_maximize = theme.titleMaximize,
            icon_minimize = theme.titleMinimize,
        }
    }
})

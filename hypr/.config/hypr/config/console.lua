-- The two workspaces that drop down under the bar over a dimmed desktop, after the Omarchy 4.5 Quake console: the
-- assistant console, the special workspace "ai" (Super + C or the Copilot key run Claude Code there through
-- desktop-ai), and the shelf, the special workspace "shelf" (Super + A), which holds only the windows the user put
-- there (#300). Their windows are tiled by the "console" layout below in one box at the top of the usable area, 60%
-- of the height and twice as wide, side by side when there are several, and always above the docked on-screen
-- keyboard. They close on a workspace change, on a click or tap outside (the shell's catcher layer, ConsoleCatcher),
-- and when an app opens while one is shown: the app goes to the normal workspace instead.

local share = 0.6
local gap = 8
-- The console windows: Claude Code in Kitty (desktop-ai), or the Herdr app when herdr is installed.
local SHELF = "special:shelf"
local CONSOLE = { ["desktop-ai"] = true, ["herdr-app"] = true }

-- The logical height of a monitor below the bar, whatever the docked keyboard reserves at the bottom.
local function screen_height(monitor)
    local height = monitor.height / monitor.scale
    if monitor.transform % 2 == 1 then
        height = monitor.width / monitor.scale
    end
    local reserved = type(monitor.reserved) == "table" and monitor.reserved or {}
    return height - (reserved.top or 0)
end

hl.layout.register("console", {
    recalculate = function(ctx)
        local count = #ctx.targets
        if count == 0 then
            return
        end
        local area = ctx.area
        local monitor = ctx.targets[1].window and ctx.targets[1].window.monitor
        local height = area.h
        if monitor then
            height = math.min(math.floor(screen_height(monitor) * share), area.h)
        end
        local width = count == 1 and math.min(height * 2, area.w * 0.92) or area.w * 0.96
        local x = area.x + (area.w - width) / 2
        local column = (width - gap * (count - 1)) / count
        for index, target in ipairs(ctx.targets) do
            target:place({ x = x + (index - 1) * (column + gap), y = area.y, w = column, h = height })
        end
    end
})

-- Layouts registered from Lua are named with the "lua:" prefix.
hl.workspace_rule({ workspace = "special:ai", layout = "lua:console", no_border = true })
hl.workspace_rule({ workspace = SHELF, layout = "lua:console", no_border = true })

hl.config({
    decoration = { dim_special = 0.45 },
    binds = { hide_special_on_workspace_change = true },
})

local function console_on(monitor)
    local special = monitor and monitor.active_special_workspace
    return special ~= nil and special.name == "special:ai"
end

local function is_dropdown(workspace)
    return workspace ~= nil and (workspace.name == "special:ai" or workspace.name == SHELF)
end

-- Hides the console or the shelf, whichever a monitor shows. Also run by the shell (Agent.hideConsole, through
-- `hyprctl eval`) when its catcher layer is clicked or tapped.
function desktop_console_hide(name)
    for _, monitor in ipairs(hl.get_monitors()) do
        if (name == nil or monitor.name == name) and is_dropdown(monitor.active_special_workspace) then
            -- nil hides it: 0.57 refuses an empty table ("expected a workspace object or selector", #14).
            monitor:set_special_workspace(nil)
        end
    end
end

-- A reload (hyprctl reload: a theme switch, a settings change) gives the focus back to the last focused window, and
-- a hidden console or shelf window keeps it (with no window on the workspace below nothing else takes it): it would
-- show again. The old config notes the monitors where it is hidden as it unloads (the Lua state does not survive the
-- reload), and the new one hides it there again.
local HIDDEN = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/desktop-console-hidden"

hl.on("config.unload", function()
    local file = io.open(HIDDEN, "w")
    if not file then
        return
    end
    for _, monitor in ipairs(hl.get_monitors()) do
        if not is_dropdown(monitor.active_special_workspace) then
            file:write(monitor.name, "\n")
        end
    end
    file:close()
end)

hl.on("config.reloaded", function()
    local file = io.open(HIDDEN, "r")
    if not file then
        return
    end
    local hidden = {}
    for line in file:lines() do
        hidden[line] = true
    end
    file:close()
    os.remove(HIDDEN)
    -- The focus comes back just after this event: a moment later.
    hl.timer(function()
        for _, monitor in ipairs(hl.get_monitors()) do
            if hidden[monitor.name] and is_dropdown(monitor.active_special_workspace) then
                monitor:set_special_workspace(nil)
            end
        end
    end, { timeout = 50, type = "oneshot" })
end)

-- desktop-ai, when the console window was moved out of it: back in, tiled again, and the console shown on
-- the focused monitor.
function desktop_console_show()
    for _, window in ipairs(hl.get_windows()) do
        if CONSOLE[window.class] and window.workspace and window.workspace.name ~= "special:ai" then
            hl.dispatch(hl.dsp.window.move({ workspace = "special:ai", follow = false, window = window }))
            if window.floating then
                hl.dispatch(hl.dsp.window.float({ action = "unset", window = window }))
            end
        end
    end
    if not console_on(hl.get_active_monitor()) then
        hl.dispatch(hl.dsp.workspace.toggle_special("ai"))
    end
end

local function shelf_windows()
    local found = {}
    for _, window in ipairs(hl.get_windows()) do
        if window.workspace and window.workspace.name == SHELF then
            table.insert(found, window)
        end
    end
    return found
end

-- Super + A: the shelf on the focused monitor, or away. Empty it does not open: the OSD says how to fill it
-- (services/Osd.qml).
function desktop_shelf_toggle()
    local monitor = hl.get_active_monitor()
    local special = monitor and monitor.active_special_workspace
    if not (special and special.name == SHELF) and #shelf_windows() == 0 then
        hl.dispatch(hl.dsp.event("desktop-osd shelfEmpty"))
        return
    end
    hl.dispatch(hl.dsp.workspace.toggle_special("shelf"))
end

-- Super + Shift + A: the active window goes onto the shelf without showing it, or from the shelf or the console back
-- to the normal workspace of its monitor, which is then uncovered.
function desktop_shelf_move()
    local window = require("config.util").active_window()
    if not window or not window.workspace then
        return
    end
    local monitor = window.monitor
    if is_dropdown(window.workspace) then
        local target = monitor and monitor.active_workspace
        if target then
            hl.dispatch(hl.dsp.window.move({ workspace = target.id, window = window }))
            desktop_console_hide(monitor.name)
        end
    else
        hl.dispatch(hl.dsp.window.move({ workspace = SHELF, follow = false, window = window }))
    end
end

-- Whether a window born on the shelf stays there: a dialog, or another window of an app already on it.
local function belongs_on_shelf(window)
    if window.floating then
        return true
    end
    for _, other in ipairs(shelf_windows()) do
        if other.address ~= window.address and other.pid == window.pid then
            return true
        end
    end
    return false
end

-- A window born in the open console or shelf (Super + Return, the launcher, the dock) belongs on the workspace
-- under it. The console windows themselves, and windows moved in on purpose, stay.
hl.on("window.open", function(window)
    if not window or not is_dropdown(window.workspace) then
        return
    end
    if window.workspace.name == SHELF and belongs_on_shelf(window)
        or window.workspace.name == "special:ai" and CONSOLE[window.class] then
        return
    end
    local monitor = window.monitor
    local target = monitor and monitor.active_workspace
    if target then
        hl.dispatch(hl.dsp.window.move({ workspace = target.id, window = window }))
        desktop_console_hide(monitor.name)
    end
end)

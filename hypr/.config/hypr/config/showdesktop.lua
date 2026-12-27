-- Show desktop: every monitor goes to an empty workspace of its own (desktop-<monitor>, a name, so the bar gives it
-- no pill), with the icons of the Desktop folder on it (components/DesktopIcons.qml), and back to the one it showed.
-- The windows never move, so tiles, sizes and fullscreen are as they were left. Asked again it goes back; a window
-- that opens meanwhile goes to the workspace that was left, which comes back with it.
local PREFIX = "desktop-"
-- Monitor name -> the workspace it left: its number, or name:<name>. Lua state does not survive a reload, so the old config writes
-- it down as it unloads and the new one reads it back (windows.lua does the same).
local FILE = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/desktop-shown"
local left = {}

local saved = io.open(FILE, "r")
if saved then
    for line in saved:lines() do
        local name, workspace = line:match("^(%S+) (.+)$")
        if name then
            left[name] = workspace
        end
    end
    saved:close()
    os.remove(FILE)
end

hl.on("config.unload", function()
    if next(left) == nil then
        return
    end
    local file = io.open(FILE, "w")
    if not file then
        return
    end
    for name, workspace in pairs(left) do
        file:write(name, " ", workspace, "\n")
    end
    file:close()
end)

local function is_desktop(workspace)
    return workspace ~= nil and workspace.name:sub(1, #PREFIX) == PREFIX
end

-- The monitors showing their desktop go back to what they showed; one that was left another way is forgotten.
local function restore(monitors)
    for _, monitor in ipairs(monitors) do
        if is_desktop(monitor.active_workspace) then
            monitor:set_workspace(left[monitor.name] or "1")
        end
    end
    left = {}
end

function desktop_show()
    local monitors = hl.get_monitors()
    for _, monitor in ipairs(monitors) do
        if is_desktop(monitor.active_workspace) then
            restore(monitors)
            return
        end
    end
    left = {}
    for _, monitor in ipairs(monitors) do
        if monitor.active_special_workspace then
            monitor:set_special_workspace(nil)
        end
        local workspace = monitor.active_workspace
        -- A monitor without windows already shows its desktop.
        if workspace and workspace.windows > 0 then
            -- A named workspace has no number.
            left[monitor.name] = workspace.id and workspace.id > 0 and tostring(workspace.id) or "name:" .. workspace.name
            monitor:set_workspace("name:" .. PREFIX .. monitor.name)
        end
    end
end

hl.on("window.open", function(window)
    if not window or not is_desktop(window.workspace) then
        return
    end
    local target = window.monitor and left[window.monitor.name] or "1"
    local selector = "address:" .. window.address
    hl.dispatch(hl.dsp.window.move({ workspace = target, follow = false, window = selector }))
    restore(hl.get_monitors())
    hl.dispatch(hl.dsp.focus({ window = selector }))
end)

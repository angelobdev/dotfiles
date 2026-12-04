-- What several modules need: the quoted path of a desktop wrapper, the bind every shortcut goes through (its
-- description is the Hints key, and the key test_binds.py checks in the catalogs), and the state folder.
local M = {}

-- A wrapper in ~/.local/bin, quoted for a command line.
function M.bin(name)
    return '"' .. os.getenv("HOME") .. "/.local/bin/" .. name .. '"'
end

M.shell = M.bin("desktop-shell")

-- What each described bind does, by its description: the commands of the launcher run a shortcut through
-- desktop_run_bind (services/Commands.qml). Kept by hl.bind itself, so the binds of ~/.config/desktop/hypr.lua
-- count too; the first bind of a description is kept (Print and Super + Shift + S do the same).
local actions = {}
-- Outside Hyprland (the installer's tests read state_home) there is no hl.
if hl and hl.bind then
    local hyprland_bind = hl.bind
    hl.bind = function(keys, dispatcher, flags)
        local description = type(flags) == "table" and flags.description or nil
        if description and actions[description] == nil and not flags.mouse then
            actions[description] = dispatcher
        end
        return hyprland_bind(keys, dispatcher, flags)
    end
end
function M.bind(keys, dispatcher, description, flags)
    flags = flags or {}
    flags.description = description
    return hl.bind(keys, dispatcher, flags)
end
-- The focused window, or nil when it sits on a special workspace that is not shown: the console closed over an
-- empty workspace leaves Hyprland's focus on its hidden window (0.57 has no way to clear it), and a window shortcut
-- would act on a window out of sight.
function M.active_window()
    local window = hl.get_active_window()
    local name = window and window.workspace and window.workspace.name or ""
    if name:sub(1, 8) == "special:" then
        local special = window.monitor and window.monitor.active_special_workspace
        if not special or special.name ~= name then
            return nil
        end
    end
    return window
end
-- A dispatcher on the focused window, which does nothing then.
function M.on_window(dispatcher)
    return function()
        if M.active_window() then
            hl.dispatch(dispatcher)
        end
    end
end
function desktop_run_bind(description)
    local action = actions[description]
    if type(action) == "function" then
        action()
    elseif action ~= nil then
        hl.dispatch(action)
    end
end

-- $XDG_STATE_HOME, an empty value counted as unset, as the installer and the shell do.
function M.state_home()
    local state = os.getenv("XDG_STATE_HOME")
    if not state or state == "" then
        state = (os.getenv("HOME") or "") .. "/.local/state"
    end
    return state
end

return M

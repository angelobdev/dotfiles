-- config/console.lua with a stub of Hyprland's hl table: desktop_console_hide, which the shell runs through
-- `hyprctl eval` when the catcher layer is pressed and --verify-config never reaches. Hyprland 0.57 hides a
-- special workspace with set_special_workspace(nil) and refuses an empty table (#14). Then the shelf (Super + A).
local here = arg[0]:match("(.*/)") or "./"
local base = here .. "../../hypr/.config/hypr"
package.path = base .. "/?.lua;" .. base .. "/?/init.lua;" .. package.path

local calls = {}
local function monitor(name, special)
    return {
        name = name,
        active_special_workspace = special and { name = special } or nil,
        set_special_workspace = function(self, value)
            if value ~= nil and type(value) ~= "string" then
                error("HLMonitor.set_special_workspace: expected a workspace object or selector")
            end
            table.insert(calls, { name = self.name, value = value })
            self.active_special_workspace = nil
        end,
    }
end
local monitors = { monitor("eDP-1", "special:ai"), monitor("DP-1", "special:other"), monitor("HDMI-A-1", nil) }
local windows, active, dispatched, opened = {}, nil, {}, nil
hl = {
    layout = { register = function() end },
    workspace_rule = function() end,
    config = function() end,
    on = function(name, handler)
        if name == "window.open" then
            opened = handler
        end
    end,
    dispatch = function(action) table.insert(dispatched, action) end,
    get_monitors = function() return monitors end,
    get_windows = function() return windows end,
    get_active_monitor = function() return monitors[1] end,
    get_active_window = function() return active end,
    dsp = {
        window = {
            move = function(options) return { move = options.workspace, window = options.window } end,
            float = function() end,
        },
        workspace = { toggle_special = function(name) return { toggle = name } end },
        event = function(data) return { event = data } end,
    },
}
require("config.console")

local checks = 0
local function check(condition, message)
    checks = checks + 1
    if not condition then
        error("console.lua: " .. message, 2)
    end
end

desktop_console_hide("DP-1")
check(#calls == 0, "a monitor showing another special workspace is left alone")
desktop_console_hide("eDP-1")
check(#calls == 1 and calls[1].name == "eDP-1" and calls[1].value == nil, "the console's monitor is cleared with nil")
monitors[1].active_special_workspace = { name = "special:ai" }
calls = {}
desktop_console_hide()
check(#calls == 1 and calls[1].name == "eDP-1", "without a name, every monitor showing the console")

monitors[1].active_special_workspace = { name = "special:shelf" }
calls = {}
desktop_console_hide("eDP-1")
check(#calls == 1, "the catcher closes the shelf too")

local function last()
    local action = dispatched[#dispatched]
    dispatched = {}
    return action or {}
end
local function window(address, workspace, pid)
    return { address = address, pid = pid, class = address, floating = false, monitor = monitors[1],
        workspace = { name = workspace } }
end
monitors[1].active_workspace = { id = 3, name = "3" }
last()
desktop_shelf_toggle()
check(last().event == "desktop-osd shelfEmpty", "an empty shelf only says so")
local notes = window("notes", "3", 10)
windows, active = { notes }, notes
desktop_shelf_move()
check(last().move == "special:shelf", "a window goes onto the shelf")
notes.workspace = { name = "special:shelf" }
desktop_shelf_toggle()
check(last().toggle == "shelf", "a shelf with windows opens")
desktop_shelf_move()
check(#dispatched == 0, "a window on the hidden shelf is left alone")
monitors[1].active_special_workspace = { name = "special:shelf" }
desktop_shelf_move()
check(last().move == 3 and monitors[1].active_special_workspace == nil, "back to the workspace, the shelf hidden")
monitors[1].active_special_workspace = { name = "special:ai" }
active = window("herdr-app", "special:ai", 20)
desktop_shelf_move()
check(last().move == 3, "the console window goes out to the workspace, not onto the shelf")

monitors[1].active_special_workspace = { name = "special:shelf" }
opened(window("editor", "special:shelf", 30))
check(last().move == 3 and monitors[1].active_special_workspace == nil, "an app opened over the shelf goes below it")
opened(window("notes-2", "special:shelf", 10))
check(#dispatched == 0, "another window of an app on the shelf stays")
local dialog = window("portal", "special:shelf", 40)
dialog.floating = true
opened(dialog)
check(#dispatched == 0, "a dialog stays")
opened(window("herdr-app", "special:ai", 20))
check(#dispatched == 0, "the console window stays in the console")
opened(window("editor", "special:ai", 30))
check(last().move == 3, "an app opened over the console goes below it")

print("console.lua: " .. checks .. " checks passed")

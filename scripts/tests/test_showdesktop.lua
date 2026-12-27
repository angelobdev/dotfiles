-- config/showdesktop.lua with a stub of Hyprland's hl table: every monitor with windows goes to its own empty
-- workspace and back, a reload in between keeps where back is, and a window that opens meanwhile brings the rest back.
local here = arg[0]:match("(.*/)") or "./"
package.path = here .. "../../hypr/.config/hypr/?.lua;" .. package.path

local runtime = assert(os.getenv("XDG_RUNTIME_DIR"), "check.sh sets a temporary one")
local handlers, dispatched = {}, {}
local function monitor(name, workspace, special)
    return {
        name = name,
        active_workspace = workspace,
        active_special_workspace = special and { name = special } or nil,
        set_special_workspace = function(self, value)
            assert(value == nil)
            self.active_special_workspace = nil
        end,
        set_workspace = function(self, selector)
            local named = selector:match("^name:(.+)$")
            self.active_workspace = { id = not named and tonumber(selector) or nil, name = named or selector, windows = selector:find("desktop-", 1, true) and 0 or 1 }
        end,
    }
end
local monitors = {
    monitor("eDP-1", { id = 3, name = "3", windows = 2 }, "special:ai"),
    monitor("DP-1", { name = "mail", windows = 1 }),
    monitor("HDMI-A-1", { id = 5, name = "5", windows = 0 }),
}
hl = {
    on = function(name, handler) handlers[name] = handler end,
    get_monitors = function() return monitors end,
    dispatch = function(action) dispatched[#dispatched + 1] = action end,
    dsp = {
        window = { move = function(options) return options end },
        focus = function(options) return options end,
    },
}
local function shown(expected, message)
    for index, name in ipairs(expected) do
        assert(monitors[index].active_workspace.name == name, message .. ": " .. monitors[index].active_workspace.name)
    end
end
dofile(here .. "../../hypr/.config/hypr/config/showdesktop.lua")

desktop_show()
shown({ "desktop-eDP-1", "desktop-DP-1", "5" }, "a monitor without windows stays")
assert(monitors[1].active_special_workspace == nil, "the console closes")
desktop_show()
shown({ "3", "mail", "5" }, "back, a named workspace too")

desktop_show()
handlers["config.unload"]()
dofile(here .. "../../hypr/.config/hypr/config/showdesktop.lua")
assert(io.open(runtime .. "/desktop-shown") == nil, "read once")
desktop_show()
shown({ "3", "mail", "5" }, "back after a reload")

handlers["window.open"]({ address = "0x1", workspace = monitors[1].active_workspace, monitor = monitors[1] })
assert(#dispatched == 0, "a window that opens elsewhere is left alone")
desktop_show()
handlers["window.open"]({ address = "0x1", workspace = monitors[2].active_workspace, monitor = monitors[2] })
assert(dispatched[1].workspace == "name:mail" and dispatched[1].window == "address:0x1", "it goes where the monitor was")
assert(dispatched[2].window == "address:0x1", "and is focused")
shown({ "3", "mail", "5" }, "with the windows back")
print("showdesktop.lua: ok")

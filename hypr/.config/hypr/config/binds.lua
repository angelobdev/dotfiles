local util = require("config.util")
local shell = util.shell
local installed = require("config.installed")

-- *** Utilities *** --

local bind = util.bind

local function screenshot(mode)
    return function()
        local capture = (hl.plugin or {}).hyprcapture
        if not capture then
            hl.exec_cmd('python3 "' .. os.getenv("HOME") .. '/.local/libexec/desktop/i18n.py" --notify "capture.title" "capture.errors.pluginMissing"')
            return
        end
        capture.open_editor(mode)
    end
end

-- *** BINDS *** --

-- Window switcher (panels/WindowSwitcher.qml). Alt + Tab opens it on the previous window and enters a submap
-- that holds the keys while it is open; the app keeps the keyboard. Tab / Shift + Tab or the arrows move,
-- releasing Alt or Return picks, Escape cancels, and any other key closes it too, so the submap can never stay.
-- A release bind on Alt_L never fired (Alt is no longer a modifier by then), so the release is read from the
-- key events: keycode 64 is the left Alt (XKB keycodes are evdev + 8; the right one is AltGr here).
local switching = false
local function switcher(action)
    return hl.dsp.exec_cmd(shell .. " switcher " .. action)
end
local function switcher_end(action)
    return function()
        switching = false
        hl.dispatch(hl.dsp.submap("reset"))
        hl.dispatch(switcher(action))
    end
end
local commit_on_release = switcher_end("commit")
hl.on("input.keyboard.key", function(keycode, _, state)
    if switching and keycode == 64 and state == 0 then
        commit_on_release()
    end
end)
hl.define_submap("switcher", function()
    hl.bind("ALT + Tab", switcher("next"), { repeating = true })
    hl.bind("ALT + SHIFT + Tab", switcher("previous"), { repeating = true })
    hl.bind("Right", switcher("next"), { repeating = true, ignore_mods = true })
    hl.bind("Left", switcher("previous"), { repeating = true, ignore_mods = true })
    hl.bind("Return", switcher_end("commit"), { ignore_mods = true })
    hl.bind("Escape", switcher_end("cancel"), { ignore_mods = true })
    -- Modifiers pressed on the way (Shift for Shift + Tab) are not "any other key".
    for _, key in ipairs({ "Shift_L", "Shift_R", "Alt_L", "Control_L", "Control_R", "Super_L" }) do
        hl.bind(key, hl.dsp.no_op(), { ignore_mods = true })
    end
    hl.bind("catchall", switcher_end("cancel"))
end)
bind("ALT + Tab", function()
    switching = true
    hl.dispatch(switcher("next"))
    hl.dispatch(hl.dsp.submap("switcher"))
end, "Switch windows")
bind("ALT + SHIFT + Tab", function()
    switching = true
    hl.dispatch(switcher("previous"))
    hl.dispatch(hl.dsp.submap("switcher"))
end, "Switch windows backwards")

-- The desktops and the windows of the current one (services/Overview.qml), as a custom event: no process started.
bind("SUPER + Tab", function()
    hl.dispatch(hl.dsp.event("desktop-overview toggle"))
end, "Overview")

-- Applications
-- The apps chosen in Settings → Apps (desktop-app, apps.py): kitty, Firefox, 1Password Quick Access and Files by default.
bind("SUPER + Return", hl.dsp.exec_cmd(util.bin("desktop-app") .. " terminal"), "Terminal")
bind("SUPER + SHIFT + Return", hl.dsp.exec_cmd(util.bin("desktop-app") .. " browser"), "Browser")
bind("SUPER + SHIFT + Space", hl.dsp.exec_cmd(util.bin("desktop-app") .. " passwords"), "Password manager")
bind("SUPER + SHIFT + F", hl.dsp.exec_cmd(util.bin("desktop-app") .. " files"), "File manager")
-- In the folder of the focused terminal.
bind("SUPER + ALT + Return", hl.dsp.exec_cmd(util.bin("desktop-app") .. " terminal --here"), "Terminal in the current folder")
bind("SUPER + ALT + SHIFT + F", hl.dsp.exec_cmd(util.bin("desktop-app") .. " files --here"), "Files in the current folder")
bind("XF86Calculator", hl.dsp.exec_cmd("gnome-calculator"), "Calculator")
-- The AI assistant, only with its profile installed.
if installed("assistant") then
    bind("SUPER + C", hl.dsp.exec_cmd(util.bin("desktop-ai")), "AI assistant")
    -- The Copilot key: its firmware sends Super + Shift + F23. Bound everywhere, as no keyboard says whether it has one.
    bind("SUPER + SHIFT + F23", hl.dsp.exec_cmd(util.bin("desktop-ai")), "AI assistant")
end
-- The shelf (console.lua): the windows put there, over any workspace, and the active window onto it or back.
bind("SUPER + A", function() desktop_shelf_toggle() end, "Shelf")
bind("SUPER + SHIFT + A", function() desktop_shelf_move() end, "Shelf · move window in or out")

-- System (Hyprland)
-- The window ones go through util.on_window: nothing when the focus is on the hidden console.
local on_window = util.on_window
bind("SUPER + Q", on_window(hl.dsp.window.close()), "Close window")
bind("SUPER + V", on_window(hl.dsp.window.float({ action = "toggle" })), "Toggle floating window")
bind("SUPER + CTRL + P", on_window(hl.dsp.window.pseudo()), "Toggle pseudotiling")
bind("SUPER + J", hl.dsp.layout("togglesplit"), "Toggle split orientation")
-- Tiling, scrolling or floating for the focused workspace (config/workspace_layouts.lua).
local workspace_layouts = require("config.workspace_layouts")
bind("SUPER + CTRL + L", workspace_layouts.cycle, "Workspace layout")
bind("SUPER + F", on_window(hl.dsp.window.fullscreen()), "Fullscreen")

-- Window tricks: a window popped out over the others on every workspace, a see-through one, no gaps on one
-- workspace, maximized and tiled-fullscreen windows, and a full-screen desktop without the bar or any gaps.
-- What they changed is kept here, so a second press undoes it, until Hyprland reloads its config.
local theme = require("config.theme")
local popped = {} -- window address -> whether it floated before
local see_through = {} -- window address -> true
local gapless = {} -- workspace id -> its rule
local full_desktop = false
-- The OSD confirms each (services/Osd.qml, by the name of its bind), without a process started for it.
local function confirm(name, on)
    hl.dispatch(hl.dsp.event("desktop-osd " .. name .. " " .. (on and "on" or "off")))
end
local function pop_out()
    local window = util.active_window()
    if not window then
        return
    end
    local target = "address:" .. window.address
    local floated = popped[window.address]
    if floated ~= nil then
        popped[window.address] = nil
        if window.pinned then
            hl.dispatch(hl.dsp.window.pin({ window = target }))
        end
        if not floated and window.floating then
            hl.dispatch(hl.dsp.window.float({ window = target, action = "toggle" }))
        end
        confirm("popOut", false)
        return
    end
    popped[window.address] = window.floating
    if not window.floating then
        hl.dispatch(hl.dsp.window.float({ window = target, action = "toggle" }))
    end
    -- Monitor sizes are physical pixels; the window's are logical.
    local monitor = hl.get_active_monitor()
    if monitor and monitor.scale > 0 then
        hl.dispatch(hl.dsp.window.resize({ window = target, x = math.floor(monitor.width / monitor.scale * 0.6),
            y = math.floor(monitor.height / monitor.scale * 0.65) }))
    end
    hl.dispatch(hl.dsp.window.center({ window = target }))
    if not window.pinned then
        hl.dispatch(hl.dsp.window.pin({ window = target }))
    end
    hl.dispatch(hl.dsp.window.alter_zorder({ window = target, mode = "top" }))
    confirm("popOut", true)
end
local function transparency()
    local window = util.active_window()
    if not window then
        return
    end
    -- Both multiply the opacity of appearance.lua, the inactive one included.
    local value = see_through[window.address] and "1" or "0.85"
    see_through[window.address] = not see_through[window.address] or nil
    for _, prop in ipairs({ "opacity", "opacity_inactive" }) do
        hl.dispatch(hl.dsp.window.set_prop({ window = "address:" .. window.address, prop = prop, value = value }))
    end
    confirm("transparency", see_through[window.address] == true)
end
local function workspace_gaps()
    local workspace = hl.get_active_workspace()
    if not workspace then
        return
    end
    local id = tostring(workspace.id)
    if gapless[id] then
        gapless[id]:set_enabled(not gapless[id]:is_enabled())
    else
        gapless[id] = hl.workspace_rule({ workspace = id, gaps_in = 0, gaps_out = 0 })
    end
    -- On: the workspace has its gaps.
    confirm("workspaceGaps", not gapless[id]:is_enabled())
end
local function tiled_fullscreen()
    local window = util.active_window()
    if window then
        -- The app is told it is fullscreen (client 2) while the window keeps its tile (internal 0).
        hl.dispatch(hl.dsp.window.fullscreen_state({ internal = 0, client = window.fullscreen_client == 2 and 0 or 2 }))
        confirm("tiledFullscreen", window.fullscreen_client ~= 2)
    end
end
local function fullscreen_desktop()
    full_desktop = not full_desktop
    hl.config({ general = { gaps_in = full_desktop and 0 or theme.gapsIn, gaps_out = full_desktop and 0 or theme.gapsOut } })
    hl.dispatch(hl.dsp.event("desktop-bar " .. (full_desktop and "hide" or "show")))
    confirm("fullscreenDesktop", full_desktop)
end
-- The same for the commands of the launcher (commands.json), through hyprctl eval.
local tricks = {
    popOut = pop_out,
    transparency = transparency,
    workspaceGaps = workspace_gaps,
    tiledFullscreen = tiled_fullscreen,
    fullscreenDesktop = fullscreen_desktop,
}
function desktop_window_trick(name)
    if tricks[name] then
        tricks[name]()
    end
end
bind("SUPER + O", pop_out, "Pop window out")
bind("SUPER + BackSpace", transparency, "Window transparency")
bind("SUPER + SHIFT + BackSpace", workspace_gaps, "Gaps on this workspace")
bind("SUPER + ALT + F", on_window(hl.dsp.window.fullscreen({ mode = "maximized" })), "Maximize window")
-- As on GNOME; the dock, its menu or Alt + Tab bring the window back (windows.lua).
bind("SUPER + H", function()
    if desktop_window_minimize then
        desktop_window_minimize()
    end
end, "Minimize window")
-- As with F11 on macOS (showdesktop.lua), and the windows of one app (panels/WindowSwitcher.qml).
bind("SUPER + F11", function()
    desktop_show()
end, "Show desktop")
bind("SUPER + SHIFT + F11", switcher("app"), "App windows")
bind("SUPER + CTRL + SHIFT + F", tiled_fullscreen, "Tiled fullscreen")
bind("SUPER + CTRL + ALT + F", fullscreen_desktop, "Full-screen desktop")
-- The bar (services/BarVisibility.qml) hears it as a custom event: no process started for it.
bind("SUPER + B", function()
    hl.dispatch(hl.dsp.event("desktop-bar toggle"))
end, "Show or hide the bar")

-- Only with the plugin's part installed; installed but not loaded (a rebuild pending), they say so when pressed.
if installed("plugins.hyprcapture") then
    bind("SUPER + SHIFT + S", screenshot("region"), "Screenshot · Area with editor")
    bind("SUPER + SHIFT + ALT + S", screenshot("fullscreen"), "Screenshot · Display with editor")

    bind("Print", screenshot("region"), "Screenshot · Area with editor")
    bind("ALT + Print", screenshot("fullscreen"), "Screenshot · Display with editor")
end

-- System (Quickshell)
bind("SUPER + SHIFT + R", hl.dsp.exec_cmd(shell .. " restart"), "Restart Quickshell")
bind("SUPER + Space", hl.dsp.exec_cmd(shell .. " toggle launcher"), "Applications")
bind("SUPER + SHIFT + C", hl.dsp.exec_cmd(shell .. " toggle controls"), "Control Center")
bind("SUPER + SHIFT + N", hl.dsp.exec_cmd(shell .. " toggle notifications"), "Notifications")
bind("SUPER + SHIFT + E", hl.dsp.exec_cmd(shell .. " toggle network"), "Network & Wi-Fi")
bind("SUPER + SHIFT + V", hl.dsp.exec_cmd(shell .. " toggle audio"), "Sound & audio devices")
bind("SUPER + SHIFT + B", hl.dsp.exec_cmd(shell .. " toggle battery"), "Battery & power")
bind("SUPER + SHIFT + D", hl.dsp.exec_cmd(shell .. " toggle calendar"), "Calendar")
bind("SUPER + SHIFT + H", hl.dsp.exec_cmd(shell .. " toggle hints"), "Hints · Keyboard shortcuts")
bind("SUPER + CTRL + M", hl.dsp.exec_cmd(shell .. " toggle reminders"), "Reminders")
bind("SUPER + SHIFT + T", hl.dsp.exec_cmd(util.bin("desktop-area") .. " text"), "Text from screen area")
bind("SUPER + CTRL + SHIFT + T", hl.dsp.exec_cmd(util.bin("desktop-area") .. " qr"), "QR code from screen area")
if installed("assistant") then
    bind("SUPER + CTRL + A", hl.dsp.exec_cmd(util.bin("desktop-area") .. " ask"), "Ask the assistant about a screen area")
end
bind("SUPER + ALT + plus", hl.dsp.exec_cmd(shell .. " zoom in"), "Zoom in", { repeating = true })
bind("SUPER + ALT + minus", hl.dsp.exec_cmd(shell .. " zoom out"), "Zoom out", { repeating = true })
bind("SUPER + ALT + 0", hl.dsp.exec_cmd(shell .. " zoom reset"), "Reset zoom")
bind("SUPER + period", hl.dsp.exec_cmd(shell .. " toggle emoji"), "Emoji")
bind("SUPER + SHIFT + P", hl.dsp.exec_cmd(util.bin("desktop-color")), "Color picker")
bind("SUPER + SHIFT + W", hl.dsp.exec_cmd(util.bin("desktop-wallpaper")), "Choose wallpaper")
bind("SUPER + CTRL + W", hl.dsp.exec_cmd(shell .. " toggle wallpapers"), "Switch wallpaper")
bind("SUPER + CTRL + SHIFT + W", hl.dsp.exec_cmd(util.bin("desktop-wallpaper") .. " --next"), "Next wallpaper")
bind("SUPER + CTRL + Space", hl.dsp.exec_cmd(shell .. " toggle settings"), "Settings")
bind("SUPER + CTRL + T", hl.dsp.exec_cmd(shell .. " toggle themes"), "Switch theme")
bind("SUPER + CTRL + N", hl.dsp.exec_cmd(shell .. " dnd toggle"), "Do Not Disturb")
bind("SUPER + CTRL + F", hl.dsp.exec_cmd(shell .. " focus toggle"), "Focus session")
bind("SUPER + CTRL + K", hl.dsp.exec_cmd(shell .. " keep-awake toggle"), "Keep awake")
bind("SUPER + SHIFT + Q", hl.dsp.exec_cmd(shell .. " toggle power"), "Session menu")
bind("SUPER + D", hl.dsp.exec_cmd(shell .. " dock toggle"), "Dock")
for i = 1, 9 do
    bind("SUPER + ALT + " .. i, hl.dsp.exec_cmd(shell .. " dock launch " .. i), "Dock item " .. i)
end

-- System (Extensions)
bind("SUPER + CTRL + C", hl.dsp.exec_cmd(shell .. " toggle clipboard"), "Clipboard · History")
bind("SUPER + ALT + Space", hl.dsp.exec_cmd(shell .. " toggle launcher clipboard"), "Clipboard · Launcher")
bind("SUPER + CTRL + R", hl.dsp.exec_cmd(shell .. " toggle recording"), "Screen recording")
if installed("radio") then
    bind("SUPER + M", hl.dsp.exec_cmd(shell .. " toggle radio"), "Radio & music")
end

-- Directional Binds
for _, direction in ipairs({ "left", "right", "up", "down" }) do
    bind("SUPER + " .. direction, hl.dsp.focus({ direction = direction }), "Focus " .. direction)
    bind("SUPER + SHIFT + " .. direction, on_window(hl.dsp.window.move({ direction = direction })), "Move " .. direction)
end
-- Resize the focused window 40 px at a time, held down to keep going: wider and narrower on the sides, taller
-- and shorter below and above (a tiled one moves its split).
for _, step in ipairs({
    { key = "right", x = 40, y = 0, description = "Window wider" },
    { key = "left", x = -40, y = 0, description = "Window narrower" },
    { key = "down", x = 0, y = 40, description = "Window taller" },
    { key = "up", x = 0, y = -40, description = "Window shorter" },
}) do
    bind("SUPER + CTRL + " .. step.key, on_window(hl.dsp.window.resize({ x = step.x, y = step.y, relative = true })), step.description, { repeating = true })
end

-- Workspaces
for i = 1, 10 do
    local key = i % 10
    bind("SUPER + " .. key, hl.dsp.focus({ workspace = i }), "Workspace " .. i)
    bind("SUPER + SHIFT + " .. key, on_window(hl.dsp.window.move({ workspace = i })), "Move to workspace " .. i)
end

-- Window Management (Cursor)
local window_drag = bind("SUPER + mouse:272", hl.dsp.window.drag(), "Drag window", { mouse = true })
local window_resize = bind("SUPER + mouse:273", hl.dsp.window.resize(), "Resize window", { mouse = true })

-- Editing the bar (bar/Bar.qml, services/BarLayout.qml): Super held for 200 ms with the pointer on a bar, and
-- no other key meanwhile, makes that bar editable until Super is released; Escape drops the changes. The shell
-- hears it through custom events ("desktop-bar edit MONITOR", "desktop-bar release", "desktop-bar cancel").
-- The two mouse binds above would take the presses on the bar, so they are off meanwhile.
-- Keycodes are XKB ones (evdev + 8): 133 and 134 the Super keys, 9 Escape.
local bar_edit = { monitor = nil, timer = nil, held = false }
local function bar_event(text)
    hl.dispatch(hl.dsp.event("desktop-bar " .. text))
end
local function bar_under_cursor()
    local cursor = hl.get_cursor_pos()
    if not cursor then
        return nil
    end
    for _, layer in ipairs(hl.get_layers({ namespace = "desktop-bar" })) do
        -- The strip at the top of the surface: it grows down the screen only while edited.
        if layer.mapped and layer.monitor and cursor.x >= layer.x and cursor.x < layer.x + layer.w
            and cursor.y >= layer.y and cursor.y < layer.y + math.min(layer.h, 56) then
            return layer.monitor.name
        end
    end
    return nil
end
local function bar_wait_stop()
    if bar_edit.timer then
        bar_edit.timer:set_enabled(false)
        bar_edit.timer = nil
    end
end
local function bar_edit_end(action)
    bar_edit.monitor = nil
    window_drag:set_enabled(true)
    window_resize:set_enabled(true)
    bar_event(action)
end
hl.on("input.keyboard.key", function(keycode, _, state)
    if keycode == 133 or keycode == 134 then
        if state == 1 and not bar_edit.held then
            bar_edit.held = true
            local monitor = bar_under_cursor()
            if monitor and not bar_edit.monitor then
                bar_wait_stop()
                bar_edit.timer = hl.timer(function()
                    bar_edit.timer = nil
                    if bar_edit.held and bar_under_cursor() == monitor then
                        bar_edit.monitor = monitor
                        window_drag:set_enabled(false)
                        window_resize:set_enabled(false)
                        bar_event("edit " .. monitor)
                    end
                end, { timeout = 200, type = "oneshot" })
            end
        elseif state == 0 then
            bar_edit.held = false
            bar_wait_stop()
            if bar_edit.monitor then
                bar_edit_end("release")
            end
        end
    elseif state == 1 then
        -- Another key: a shortcut, not a hold.
        bar_wait_stop()
        if bar_edit.monitor and keycode == 9 then
            bar_edit_end("cancel")
        end
    end
end)

-- Keyboard Controls
-- Use the same selected MPRIS player as the Quickshell Control Center.
bind("XF86AudioPlay", hl.dsp.exec_cmd(shell .. " media play-pause"), "Play / pause", { locked = true })
bind("XF86AudioPause", hl.dsp.exec_cmd(shell .. " media pause"), "Pause", { locked = true })
bind("XF86AudioNext", hl.dsp.exec_cmd(shell .. " media next"), "Next", { locked = true })
bind("XF86AudioPrev", hl.dsp.exec_cmd(shell .. " media previous"), "Previous", { locked = true })
bind("XF86AudioStop", hl.dsp.exec_cmd(shell .. " media stop"), "Stop", { locked = true })
-- The OSD has 16 segments (services/Osd.qml) and every press moves one: 100/16% of the volume, and 5% of the
-- brightness (brightnessctl drops decimals) along the curve of -e4, where 15 presses go from the full level to
-- 1/256 of it, the lowest (never under 2).
local brightness = "brightnessctl -e4 -n$(m=$(brightnessctl m); echo $((m > 512 ? m / 256 : 2))) set 5%"
bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 6.25%+"), "Volume up",
    { locked = true, repeating = true })
bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 6.25%-"), "Volume down",
    { locked = true, repeating = true })
bind("XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), "Mute", { locked = true })
bind("XF86AudioMicMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), "Microphone", { locked = true })
bind("XF86MonBrightnessUp", hl.dsp.exec_cmd(brightness .. "+"), "Brightness up",
    { locked = true, repeating = true })
bind("XF86MonBrightnessDown", hl.dsp.exec_cmd(brightness .. "-"), "Brightness down",
    { locked = true, repeating = true })

-- Power Management
local power = util.bin("desktop-power")
bind("SUPER + L", hl.dsp.exec_cmd(power .. " lock"), "Lock screen")
bind("XF86Sleep", hl.dsp.exec_cmd(power .. " suspend"), "Suspend")

# Tablet and touch

[← Docs](../README.md)

The desktop is built for a 2-in-1: fold the laptop and the shell follows, with larger targets, rotation, gestures and an on-screen keyboard. Target hardware is the HP OmniBook Ultra Flip.

## Gestures

| Touchscreen gesture | Action |
| --- | --- |
| Three or four fingers left / right | Next / previous workspace, following the fingers |
| Three or four fingers up | [Overview](../guide/interface.md#overview), following the fingers; down takes it away the same way |
| Three or four fingers down | The windows of the active app, from every workspace |
| Thumb and three fingers together | The apps, in the launcher |
| Thumb and three fingers apart | [Show desktop](../guide/interface.md#desktop-icons); again brings the windows back |
| Three-finger long press | Assist button: show / hide |
| Two-finger long press, then drag | Move the window (as `Super` and the mouse) |
| Long press on window border | Resize |
| One finger from the bottom edge | The dock; past a fifth of the screen, the [overview](../guide/interface.md#overview), following the finger |
| One finger from the top edge, right third | The Control Center, following the finger |
| One finger from the top edge, elsewhere | The notifications, following the finger |
| One finger up beside one of those two panels | Takes it away |
| One finger sideways over the Theming panel or the assist menu | Next / previous tab or page (to the left for the next); lists still scroll and sliders keep the finger |

They are [those of the touchpad](../guide/interface.md#touchpad-gestures). Let go, a workspace or the overview goes on when the fingers were past the middle, or were still going that way; a flick back takes it back, wherever it was. The Control Center and the notifications are in the bar and in the assist button, and a window goes to another workspace from the overview or the assist button.

<a id="edges"></a>**From the edges:** the finger has to land within 16 px of the edge and move inwards. A tap there, or a finger that moves along the edge, is for what is under it, the bar included. Let go, a panel stays when it was past the middle or going down, and the dock stays for 6 s when it was up by 50 px or going up. Over a fullscreen window the first swipe only shows a handle at that edge, and a second one within 3 s counts; the dock stays under such a window, so the bottom brings the overview. A finger that lands on the on-screen keyboard, a screenshot or a password dialog never starts one. They work in laptop and tablet mode alike; Settings → Tablet and touch → **Swipes from the edges** turns them off.

Three fingers moving apart zoom the screen in around the pointer and moving together zoom it out, in the steps of `Super + Alt + plus / minus`. Apps that ignore touch altogether, Kitty among them, still respond to one finger: a drag scrolls and a tap clicks. Gestures stay away from the window under them: three or more fingers never reach an app, even when no gesture follows, and two fingers held still wait for the long press, so an app gets them once they move or lift, or when the long press delay (400 ms) passes without one. A single finger reaches an app within 40 ms. Everything else is in the assist button. In tablet mode, Hints lists these gestures first (title "Gestures and shortcuts"), after the shortcuts in laptop mode, and not at all on a computer without a touchscreen; and the launcher, Session menu and Theming panel drop their keyboard-only hints. The actions are in `hypr/.config/hypr/config/input.lua`; the gestures themselves are read by [desktop-hypr](../guide/plugins.md) (`native/desktop-hypr/touch.hpp` has their distances and times).

**Window menu:** Fullscreen, Floating, Move to the previous / next workspace and Close window for the active window. In tablet mode (and on a bar too narrow for the title) the icon of the active app sits after the workspaces and opens it with a tap; the Window action of the assist button and `desktop-shell window-menu` open it too. With a mouse, a right click or a long press on the title does the same.

## Tablet mode and rotation

Folding the OmniBook screen back into tablet posture turns tablet mode on; unfolding it turns it off. In tablet mode the built-in display follows the accelerometer in quarter turns, with touch and stylus input rotated along with it; back in laptop mode it returns upright. Lying flat keeps the last orientation.

**Larger for fingers:** in tablet mode the shell hit targets grow by a quarter (`Config.touchScale`): the bar (38 → 48 px), its buttons and workspace pills, buttons, switches, sliders, chips, menu and launcher rows, input fields and dock icons. Text keeps its size, and laptop mode keeps every design size.

**Long press** does what a right click does: the dock menu, the pin menu in the launcher, tray menus, and hiding a notification popup. A tap on a stacked deck of popups opens it, and it closes after 6 s without a touch. Dock icons do not magnify in tablet mode, and a finger that slides off an icon neither taps nor drags it. **Swipe** a notification sideways past a third of its width: a popup goes away (it stays in the center), an entry in the center is deleted; a shorter swipe springs back.

The OmniBook's accelerometer sits behind the Intel Sensor Hub (ISH), which needs HP's firmware: linux-firmware carries the HP blob for another SKU only, and HP does not allow redistributing it, so the repository cannot ship it. Extract HP SoftPaq sp158489 (or keep a copy of `ish_lnlm_12128606.bin`) and point the installer at it:

```sh
./scripts/install-desktop.py apply --firmware /path/to/sp158489
```

It looks for the file by its sha256 (in the SoftPaq it is `Driver/IshHeciExtension/FWImage/0003/ishC_0207.bin`), installs it as `/usr/lib/firmware/intel/ish/ish_lnlm_12128606.bin`, and rebuilds every initramfs with dracut, since the ISH loader runs from the initramfs before the root file system is mounted. Without `--firmware` the installer only warns that rotation will be missing. After a reboot, `journalctl -k -b | grep 'ISH loader'` shows `load firmware: intel/ish/ish_lnlm_12128606.bin`; with the generic `ish_lnlm.bin` and `cmd 2 failed 10` there is no accelerometer and no rotation lock.

**Rotation lock** in the Control Center (shown only in tablet mode on machines with an accelerometer) keeps the current orientation; `desktop-shell rotation-lock toggle|on|off` sets it with an OSD. It is remembered across restarts and logins. `desktop-shell tablet on|off|toggle` sets the posture by hand, for instance to try it without folding the screen.

## Assist button

A round floating button on the built-in display, for reaching the shell by touch. It appears with tablet mode and goes away in laptop mode; a three-finger long press (or `desktop-shell assist show|hide|toggle`) shows or hides it at any time, until the posture changes again.
- **Drag** it with a finger or the mouse: it snaps to the nearer side edge, and the place is remembered for each monitor and orientation. After 3 seconds untouched it fades and slides halfway into the edge.
- **Tap** opens a menu of large buttons beside it, in three pages chosen at its top, so that what laptop mode reaches with shortcuts is a tap away:
  - **Apps:** Keyboard, AI assistant (as `Super + C`), Apps, Dock, Overview, Notifications, Control Center, Previous / Next workspace (one step along the bar's workspaces, empty ones included).
  - **Window** (the active window): Close, Fullscreen, Floating, Split direction, Move left / right, To previous / next workspace.
  - **System:** Screenshot of an area or of the display (with the editor), Record screen, Clipboard, Theming, Wallpaper, Next wallpaper, Shortcuts and gestures, Lock, Session, Rotation lock (only where there is an accelerometer).
  A tap outside closes it; `desktop-shell assist menu [apps|window|system]` opens it from scripts.
- **Long press** runs a quick action, the on-screen keyboard by default.
- It never takes keyboard focus, so the window underneath keeps typing.

`Config.qml` sets `assistPages` (pages and their actions, in order; the names are in `services/Assist.qml`) and `assistLongPress`. Positions live in `~/.local/state/desktop-shell/assist.json`.

## Sign-in

[Tablet mode sign-in](../guide/installation.md#tablet-mode-sign-in-without-the-fingerprint-reader) explains how to skip the fingerprint reader while the laptop is folded.

## Configuration

- **Touch scale:** `Theme.hit(n)` is `n × Theme.touchScale`, which is `Config.touchScale` (1.25) in tablet mode and 1 otherwise; `Theme.barHeight` is `hit(38)`. Components size their hit targets through it.
- **Posture:** `hypr/.config/hypr/config/tablet.lua` binds `switch:on/off` of the tablet mode switch to `desktop-shell tablet on|off`. The switch is named in the machine profile (`config/machines/omnibook_ultra_flip.lua`: `require("config.tablet").switch("Intel HID switches")`, as `hyprctl devices` lists it); another 2-in-1 names its own in a profile of its own or in `~/.config/desktop/hypr.lua`. `services/Tablet.qml` keeps the posture in `$XDG_RUNTIME_DIR/desktop-shell/tablet.json`, so a shell restart keeps it and a new session starts in laptop mode until the switch reports. The switch binds are left out of Hints.
- **Sensor:** `libexec/desktop/rotation.py watch` claims the iio-sensor-proxy accelerometer over D-Bus only while tablet mode is on and rotation is unlocked, and prints its orientation as a Hyprland transform (normal 0, left-up 1, bottom-up 2, right-up 3; flat keeps the last one). `rotation.py probe` tells the shell whether there is an accelerometer.
- **Rotation:** `rotation.py apply N` writes `~/.local/state/desktop-session/rotation.lua` and runs `hyprctl eval 'desktop_rotate(N)'`. The machine profile declares the built-in display through `require("config.tablet").monitor({...})`, and `config/displays.lua` applies the saved transform, so a config reload (a theme change, for one) keeps the rotation. The touchscreen and stylus named in that call (`elan2513:00-04f3:4302` and its `-stylus`) get the same transform through `hl.device` and are mapped to that output, so an external touch monitor or drawing tablet is left alone; without names, `input.touchdevice` and `input.tablet` follow it instead.

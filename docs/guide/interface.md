# Interface and shortcuts

[← README](../../README.md)

## Interface

- Bar height: 38 logical pixels. By default: distribution logo/app menu (the icon `/etc/os-release` names, else the icon pack's `distributor-logo-<ID>`) → occupied/active workspaces and at least two pills per monitor → window title → spacer → tray (items marked passive stay hidden) → battery (percentage + icon) → Hints → notifications → Control Center → date/time → session. Controls are 30 px, centered status icons 16 px, and the logo 18 px. The bar is made of widgets in five sections that can be moved, removed and added by holding Super over it, with four backgrounds (shaded, floating, pills, transparent): see [Bar](../features/bar.md).
- QML tray menus with rounded corners, neutral backgrounds/borders, hover, submenus, checkboxes, and disabled actions; Esc or an outside click closes the menu.
- Panels open with a short slide from the bar (side panels: the Control Center with its Network, Bluetooth and Sound panels, Battery, notifications, updates, recording and the assistant) or a scale from the centre (dialogs, in three widths, Settings wider) and close with a quicker fade; Control Center sub-panels and the network details view push sideways; notification toasts slide in and out from the right; expandable sections grow open, pressed buttons sink slightly, the launcher selection glides, and icons cross-fade when their state changes; windows pop in and out, tiling reflow glides on a spring, and workspaces slide with a fade. See [Motion](configuration.md#motion).
- Vector icons in a filled, macOS-like style (solid shapes with knockouts, 1.8 px round lines, 24 px grid) and native tooltips below buttons, outside the bar surface. Original application icons retain their colors.
- Launcher (`Super + Space`, or a right click on the empty desktop) like the Spotlight of macOS, for apps, files and [commands](#commands) alike; terminal applications open in Kitty. It opens as a search field with five round buttons beside it, spreading from the middle of the screen: **Apps**, **Files**, **Clipboard**, **Toggles** and **System** (a click, `→` or `Tab` and Enter, or `Ctrl + 1`…`5`). Typing folds the buttons away and the field grows down into the list of matches. **Apps** opens a grid under the field: the apps you open most and most lately in a first row, then all of them alphabetically, with their categories above (a click, or `Tab` to go through them); the arrows move in the grid and typing narrows it. **Files** searches the names and the contents of the files in your home folder from two characters, showing the text around each match: file and folder names first, then PDF, office and text documents (the index of LocalSearch, which comes with Nautilus), then every other text file, code included (`rg`, the latest changed first); hidden and git-ignored files are left out. **Clipboard** (`Super + Alt + Space` opens and closes it directly) is the [clipboard history](#clipboard): typing filters it, Enter or a click copies, `Del` or the bin on a row deletes it, and the buttons in the field pause it and clear it. Typing matches loosely and ranks the matches: names that start with the query, then names with words that start with it, initials included (`vsc` finds Visual Studio Code, `code` finds it too), then the query anywhere in a name, then its letters in order (`ff` finds Firefox), and last a match only in the generic name or keywords (`browser`); within each of these, the apps you use come before the others, then the alphabet. Use counts launches from the launcher and the dock, kept in `~/.local/state/desktop-shell/launches.json`; **Settings → Privacy → Launcher** turns it off (the order is then alphabetical, matching stays) and clears it ([configuration](configuration.md#launcher)). A query with a digit is also calculated by `qalc` (arithmetic, units, currencies from its cached rates: `5 km to mi`, `2^10`, `80 * 20%`, `3,5 h to min`), shown first as `= result`, and Enter copies it. Decimals take a comma or a dot (the answer uses a dot), and a conversion answers in the one unit asked for; from three characters, up to eight files in the home folder (`fd`, case-insensitive, hidden and git-ignored files left out) follow the apps, and Enter opens one with its default app (`Config.launcherFiles`).
- <a id="commands"></a>**Commands**: the launcher reaches what the desktop can do as well as the apps, wholly from the keyboard. **Toggles** and **System** have a button beside the search field; the commands of the other categories are found by typing, and `desktop-shell commands ID` opens any of them. The categories: Apps, Files, Clipboard, Toggles (keep awake, Do Not Disturb, focus session, night shift, the bar, zoom, rotation lock and the on-screen keyboard where there is a touchscreen), Appearance (the theme, the bar background, the wallpaper, editing the bar), Windows & workspaces (the layout of the workspace, floating, fullscreen, maximize and the window tricks), Tools, System (lock, suspend, log out, restart, shut down, the power profile, the sound output, the panels), Updates, Settings (every section, tab and option of Settings: Enter opens it there, the option selected) and Shortcuts (every described shortcut no other command stands for: Enter does what the key does). Typing with no category open searches the apps and every command together, by how well each matches (an app before a command that matches as well; a command is also found by the names of its categories, shown on its right), with a calculation first and files last; inside a category it searches only what is in it. A command that also has a shortcut shows its keys on the right, as Hints draws them (read from `hyprctl binds`, linked by the bind's description: `bind` in `commands.json`), so the next time the key alone does it. `↑↓` select, Enter opens a category or runs a command, `→` or `Tab` opens the selected category, and `←` or `Backspace` in the empty field go back up, as does a click on the category label before the field. A switch flips and the launcher stays open, so several can be changed in a row; a category with choices (Theme, Power profile, Sound output, Workspace layout, Bar background) opens on the one in use, marked with a dot, and choosing one keeps the launcher open too. Log out, restart, shut down and suspend ask first in the session menu. Holding `Alt` shows the alternative of a command that has one: Restart becomes **Restart to firmware setup** on a UEFI system. Commands that do not apply are left out (night shift without its tool, the battery without one) or dimmed with the reason (Restart to finish updates when nothing waits for it). `desktop-shell commands [ID]` opens the launcher on a category (`desktop-shell commands system`, `apps`) or runs a command (`desktop-shell commands toggles.keepAwake`); the commands, their ids and your own (`~/.config/desktop/commands.json`) are in [Commands](../features/commands.md).
- Translucent surfaces, light borders, and Hyprland blur; hyprpaper supplies the wallpaper.
- Network, Bluetooth, Sound, Notifications, and Battery panels align to the top right, sharing a width configured in `Config.qml` and headers with 22 px icons. Do Not Disturb/Clear all actions sit to the right of the Notifications title, named in their tooltips and set apart from close; Clear all asks for confirmation. Select power profiles in the battery panel (a row of three icons, with the chosen profile named below and each one in its tooltip). Below them, **Power Saver below 20%** (on by default) turns Power Saver on when the battery reaches `Config.batteryLow` on battery, once per discharge; plugging the charger in brings back the profile it replaced, unless another one was chosen meanwhile. **Display refresh** sets the built-in display, separately **On battery** and **Plugged in**, to VRR when it supports it or to one of its listed rates (here 120 or 48 Hz, about 1 W apart at rest); the display follows the power source by itself, and the choices survive reloads and logins (`config/tablet.lua`, state in `~/.local/state/desktop-session/refresh.lua`). The panel is as tall as its content; the battery block in the bar shows a gauge with the needle low for Power Saver and high for Performance, with no extra icon for Balanced. The battery icon fills in quarters with the charge (100/75/50/25/0) and switches to the charging icon on AC power; Wi-Fi icons in the Control Center tile and the network list show signal strength in three steps. The indicator follows external system profile changes; the tooltip always includes the current profile. While something plays, the bar shows its title beside a play/pause button: a click plays or pauses, the wheel skips, a right click opens the Control Center (`Config.barMedia`). The lock screen shows what plays under the date, and the media keys work there. While an app records from the microphone, has a camera open, or the screen is shared, the bar shows the matching icons in the accent colour, and the tooltip names the apps. Below the power figures, **Devices** lists the peripherals that report their own battery (the stylus while it is near the screen, a mouse, a headset), and one under 15% gets a notification once until it charges again. On battery, a notification warns at 20% (saying Power Saver is on when it switched it, otherwise with a **Power Saver** button unless that profile is already on) and again at 10%, critical, staying until dismissed; each warns once per discharge, and plugging the charger in resets them (`Config.batteryLow`, `batteryCritical`).
- Separate panels: Network & Wi-Fi with network search/selection, a current-connection card (IP, band/channel or link speed), a section per adapter headed “Wi-Fi” or “Ethernet” and its state (the interface name only when there are several of one kind), a button next to the “Wi-Fi” heading that searches for networks again (it turns until the scan ends; the list also refreshes by itself while open), Ethernet devices with cable state, the password of a new secured network asked right under its row (Enter connects, Esc or **Cancel** closes the field), and a details view for saved networks (arrow on the row or the card; Back or `Esc` returns to the list). Details show signal, band, IP, router, DNS, IPv6 and hardware address; reveal, copy, or share the Wi-Fi password as a QR code; toggle automatic connection and metered state; choose Automatic, preset, or custom DNS; switch IPv4 between DHCP and a manual address/prefix and router (prefilled from the current lease; manual addressing also needs DNS servers); pick the MAC address mode (Default, Private per network, Rotating, or Fixed; changing it reconnects); the Wi-Fi band (Automatic, which takes 6 GHz where there is one, 2.4 or 5 GHz; changing it reconnects); the live traffic of the connection in use (down and up, once a second while the details show); a speed test when `speedtest` (Ookla), `librespeed-cli` or `speedtest-cli` is installed (down, up, ping and server; none is installed by the desktop); disconnect; and forget the network after a confirmation click. **Other network…** below the Wi-Fi list joins a hidden network (open or WPA/WPA2/WPA3 Personal); a failed attempt removes the profile it created. A **VPN** section shows Tailscale (state, address, online devices, exit node; the switch runs `tailscale up`/`down`, which needs the user to be the Tailscale operator) and toggles NetworkManager VPN and WireGuard connections; it appears only when Tailscale or such profiles exist. NetworkManager VPNs that ask for a password or OTP at connection time need a secret agent, which the shell does not provide. **Personal hotspot** shares this computer's connection over Wi-Fi (named after the host, WPA2 with a generated 12-character password shown with reveal, copy, and QR); on this card the client Wi-Fi turns off while it is on, so it is useful with Ethernet or USB tethering. **Advanced settings…** opens `nm-connection-editor`, and **Edit in Network Connections…** in the details view opens the profile there. Copied passwords are marked sensitive (excluded from clipboard history) and cleared after 45 s if still on the clipboard; Audio with volume, mute, default input/output (named as a person would: an HDMI/DisplayPort output by the monitor plugged into it, one with nothing plugged in as “HDMI / DisplayPort N”, dimmed and listed last, the computer’s own devices as Speakers, Headphones, Microphone and Headset microphone; the full description and node name in the tooltip), microphone level, and an **Applications** section while apps play sound (icon, name, mute and volume for each); Battery with power in W, energy in Wh, remaining runtime/charging time, and power profiles. Personal Wi-Fi networks have a password prompt; enterprise networks require a preconfigured profile.
- Control Center at the top right, in separate pieces that are the same with every theme: Network, Bluetooth and Do Not Disturb, each with its state; what is playing, with previous, play and next; round buttons for Keep awake and Night shift; the brightness of the primary display and the volume of the selected output; **Settings** below. In tablet mode, Rotation lock joins them where there is an accelerometer. A click switches a piece or opens its panel. **Right click, a long press or the Menu key** unrolls what else it has, under it: the other displays, the outputs, inputs and microphone, the length of a focus session, how long Keep awake stays on (30 minutes, 1 or 2 hours, or no limit; a notification says when it ends), the mode (Off, On, Automatic), the hours of Automatic and the colour temperature of Night shift (2500–5500 K), the players and the position. Automatic warms the screen between two hours, 20:00 and 07:00 until you change them there (typed, or a quarter of an hour at a time) or in Settings; a click in automatic mode switches it the other way until the next of those times. `desktop-shell night-shift toggle|on|off|auto` does the same with an OSD. Choose the pieces in [your settings](configuration.md#control-center-configuration). Bluetooth has a subpanel with adapters, scanning, PIN/confirmation pairing through a dedicated BlueZ agent, connection/disconnection, and battery level when exposed by BlueZ. Power profiles depend on hardware.
- Notification popups in stacked decks, with a persistent notification center: see [Notifications](../features/notifications.md).
- QML Polkit agent: a square with a fingerprint that turns into a password field with **Use password**, and back with **Use fingerprint** (only the field without an enrolled finger or in tablet mode); `Enter` confirms, `Esc` or a click outside cancels, and a line at the bottom of the screen says what asks ([integrations](integrations.md)). It lets you pick another administrator when polkit offers several.
- Panels that take the keyboard (Launcher, Calendar, Radio, the power menu, Settings) list their keys at the bottom, each key drawn as a keycap followed by what it does; tablet mode hides them.
- Keyboard-accessible power menu (one letter per action, shown on its row): immediate lock; suspend, logout, reboot, and shutdown require a confirmation that names the action. Command errors appear in the panel.
- Monthly calendar with day selection, indicators, and an agenda from calendars enabled in GNOME/Online Accounts. Includes recurring, all-day, multi-day, and time-zone-aware events through Evolution Data Server. The panel reads existing calendars without creating/modifying events or accounts. Under its title it shows the system time zone and its offset from UTC: **Change** opens a search over every zone (by city or region in English, or by offset as `UTC+1`; ↑↓ pick one, Enter applies it, Esc closes the search), and when the weather follows where the computer is (no `weatherCity`) and that place is in a zone with another offset, **You seem to be in …** offers it with **Use**. Changing it asks for an administrator password (timedated through polkit, remembered for a few minutes); the shell clock follows at once, while apps already open keep the old zone until they restart (`timezone.py`, `services/TimeZones.qml`).
- Hints with search and a few tabs (Apps & tools, Windows, Workspaces, System, and Gestures with a touchscreen; `←` and `→` change tab while the search is empty), each in sections. The search looks in every tab. The numbers and the arrows of one action are a single row (`Super + 1 … 0`), and so are two keys for the same action; a shortcut the desktop does not know is under **Other shortcuts**. It reads `hyprctl -j binds` whenever opened and when Hyprland reloads while the panel is visible. It shows actual shortcuts and descriptions, including bindings added in `local.lua`. Keys read as people name them, in the UI language (`Print` as “Print”, `XF86AudioRaiseVolume` as “Volume up”, `XF86Calculator` as “Calculator”, `Return` as “Enter”, `period` as “.”); keys without a known name keep the one Hyprland gives. Known descriptions and sections follow the selected UI language.
- QML wallpaper picker with directory navigation and previews; no external dialog.
- Clipboard history in the launcher, with search and pause; custom screen-sharing picker and recording panel with a bar indicator.
- Quickshell OSDs for volume, speaker mute, microphone, and brightness: a capsule at the bottom center with the icon and the level as a bar of 16 segments, one for each press of the keys (the lowest brightness is one), no text, without intercepting mouse or keyboard input. The same capsule confirms toggles and actions with their name and new state: Do Not Disturb, Keep awake, night shift, rotation lock, zoom, the window tricks (pop out, transparency, gaps, tiled fullscreen, full-screen desktop), showing or hiding the bar with `Super + B`, a switch of the keyboard layout and a change of power profile (by hand or by Power Saver below 20%). Scripts can use it: `desktop-shell osd ICON TITLE [DETAIL] [PROGRESS]`, with `ICON` a shell glyph (`assets/icons`) and `PROGRESS` 0–100 for a bar.

NetworkManager, BlueZ, PipeWire/WirePlumber, UPower, Polkit, and power-profiles-daemon provide system services. Configuration starts Quickshell, hypridle, hyprpaper and udiskie. No Waybar, nm-applet, Blueman, Sway, or separate notification server is used.

## Shortcuts

| Keys | Action |
| --- | --- |
| `Super + Enter` | Terminal (kitty by default) |
| `Super + Shift + Enter` | Browser (Firefox by default; without it, the first browser installed) |
| `Super + Shift + Space` | Password manager (1Password Quick Access by default) |
| `Super + Shift + F` | File manager (Files, Nautilus, by default) |
| `Super + Alt + Enter` / `Super + Alt + Shift + F` | Terminal / Files in the folder of the focused terminal (its shell's working directory); elsewhere, as the keys above |
| Settings → Apps | The browser, password manager and file manager keys bring the app forward when a window of it is open (the most recently used), and open it otherwise. The app each of the four keys opens: one of the installed apps of its kind, the default, or a command typed by hand; read at every press, so a change applies at once. The browser and the file manager are also what other apps open links and folders with (`xdg-open`), and **Open files** chooses the apps for text, images, PDF, video, music and mail the same way: each list holds the installed apps that declare those files, and a choice is written to `~/.config/mimeapps.list`. Where nothing was chosen there, each login sets the desktop's own: Files for folders, Loupe, Papers, Showtime and the browser chosen here (`apps.py defaults`); a default chosen before, by Settings or by an app, is kept |
| `Alt + Tab` / `Alt + Shift + Tab` | Window switcher: thumbnails of the windows from the most recently used, on the focused monitor; Tab, Shift + Tab or the arrows move, releasing the left `Alt` (or `Return`) focuses the selected one and moves the pointer onto it, `Esc`, any other key or a click outside cancels, a click on a thumbnail picks it. Windows on special workspaces (the assistant console) are left out, minimized ones excepted: choosing one restores it |
| `Super + Tab` | [Overview](#overview): the workspaces along the top, the windows of this one side by side; again closes it |
| `Super + C` / `Copilot` | AI assistant: the drop-down console with the primary coding agent (Settings → Assistant; Claude Code: hold `Space` to dictate); a click or tap outside closes it |
| `Super + A` | [Shelf](#shelf): the windows you put there, over any workspace; again, a click or tap outside or a workspace change hides it |
| `Super + Shift + A` | Move the active window onto the shelf, or back out |
| `Super + Q` | Close window |
| `Super + O` | Pop the window out: floating, 60% × 65% of the screen, centred and pinned on every workspace; again puts it back as it was |
| `Super + Backspace` | Window transparency: the window at 85% opacity, focused or not; again makes it opaque |
| `Super + Shift + Backspace` | Gaps on this workspace: none between its windows and to the edges; again brings them back |
| `Super + Alt + F` | Maximize the window (the bar and gaps stay) |
| `Super + H` | Minimize the window: the dock, its menu or `Alt + Tab` bring it back |
| `Super + F11` | [Show desktop](#desktop-icons) on every monitor; again brings the windows back |
| `Super + Shift + F11` | The windows of the active app, to pick one |
| `Super + Ctrl + L` | Workspace layout: the focused workspace goes from tiling to scrolling to floating and back, with an OSD; a click on its pill in the bar does the same |
| `Super + Ctrl + Shift + F` | Tiled fullscreen: the app is told it is fullscreen (video players, presentations) while the window keeps its tile |
| `Super + Ctrl + Alt + F` | Full-screen desktop: every bar hidden and no gaps anywhere; again brings both back |
| `Super + B` | Show or hide the bar (every monitor): hidden, it reserves nothing and takes no clicks but its overview corner; `desktop-shell bar` with `hide`, `show` or `toggle` does the same |
| `Super + Space` | Applications and [commands](#commands) |
| `Super + Shift + C` | Control Center |
| `Super + Shift + E` | Network & Wi-Fi |
| `Super + Shift + V` | Sound & audio devices |
| `Super + Shift + B` | Battery & power |
| `Super + Shift + N` | Notifications |
| `Super + Shift + D` | Calendar |
| `Super + Shift + H` | Hints / active bindings |
| `Super + Ctrl + M` | Reminders: when (minutes `20`, `1h30`, or a time `14:30`) and what, Enter adds it; the pending ones listed with how long is left |
| `Super + Shift + Q` | Session menu |
| `Super + Shift + L` | Log out: the session menu asks to confirm |
| `Super + Shift + W` | Choose wallpaper: the picker that browses any folder |
| `Super + Shift + T` | Text from a screen area: select it, its text (OCR, Italian and English) is copied |
| `Super + Ctrl + Shift + T` | QR code from a screen area: select it, what the code holds (a link, a Wi-Fi network, text) is copied (`zbar`) |
| `Super + Ctrl + A` | Ask the assistant about a screen area: select it, the image path is typed at the agent's prompt and the console opens |
| `Super + .` | Emoji: search by name in the interface language or browse by group, recently used first; Enter or a click pastes it into the window that was focused (Ctrl + V, or Ctrl + Shift + V in a terminal) and leaves it on the clipboard |
| `Super + Alt + +` / `-` / `0` | Zoom in / out around the pointer (up to 800%) / back to 100%, with an OSD |
| `Super + Shift + P` | Color picker: click a point (`Esc` cancels); its hex code is copied and named in a notification |
| `Super + Ctrl + W` | Switch wallpaper: the wallpapers of the current theme in a row of large previews; ←→ choose, Enter (or a click on the middle one) applies, Esc closes |
| `Super + Ctrl + Shift + W` | Next wallpaper of the current theme |
| Settings → Keyboard → Your shortcuts | Your own shortcuts (keys and a command), into `~/.config/desktop/settings.lua` |
| Right click (or a long press) on the empty desktop | The launcher with its [commands](#commands), on that screen (it replaces the earlier desktop menu); `desktop-shell desktop-menu` opens it on the focused monitor |
| `Super + Ctrl + Space` | Settings, grouped in the sidebar: Connections (Network, Bluetooth), Devices (Displays, Sound, Power), Personalization (Appearance, Desktop, Apps, Assistant), Input (Keyboard, Mouse and touchpad, Tablet and touch), System (Privacy, System: About, Updates, [Profiles](installation.md#profiles-in-settings), Advanced). A search field tops the sidebar (`Ctrl + F`, or `/` on the sidebar): while it has text, the sidebar lists the matching sections, tabs and options as Section › Group › Option, found by their names, descriptions and a few keywords per page (`wifi`, `font`, `monitor`…), in the language shown, ignoring case and accents; ↑↓ pick one and Enter or a click opens it, an option scrolled to and selected; `Esc` clears the search first. The header floats over the page: back and forward through the sections you opened (back also leaves the details of a network), the title, the tabs of the section and close; long pages scroll under it. System → About has **Copy** (the table as plain text, for a bug report), and its repository path opens the folder. The Control Center and the Network, Bluetooth, Sound, Displays, assistant and updates panels link to it (**Settings…**); `desktop-shell toggle settings SECTION[/TAB]` opens one (`system/advanced`, `appearance/font`); ↑↓ pick an option, Space or Enter change it, ←→ adjust it. Also **Settings** in the launcher |
| `Super + Ctrl + T` | Switch theme: each theme on the wallpaper it would show, with a mock-up of its colours, in a row of large previews; ←→ choose, Enter applies, Esc closes. The rest (wallpaper, font, icons, cursors) is in Settings → Appearance |
| `Super + Ctrl + N` | Do Not Disturb on/off |
| `Super + Ctrl + K` | Keep awake on/off |
| `Super + Ctrl + F` | Focus session on/off (Do Not Disturb for 25 minutes) |
| `Super + Alt + Space` | The clipboard history in the launcher |
| `Super + Ctrl + R` | Screen recording |
| `Super + M` | [Radio & music](../features/radio.md): web radio stations, DJ sets and YouTube search (`desktop-radio`) |
| `Super + D` | Show the dock with keyboard navigation / hide it |
| `Super + Alt + 1`…`9` | Open or focus the Nth dock item |
| `Super + L` / `XF86Sleep` | Lock / suspend with lock (the desktop holds logind's Sleep-key inhibitor, so the key suspends once) |
| `Super + Shift + R` | Restart Quickshell |
| `Super + V` / `Super + F` | Floating / fullscreen |
| `Super + Ctrl + P` / `Super + J` | Pseudotiling / split orientation |
| `Super + arrows` / `Super + Shift + arrows` | Focus / move window |
| `Super + Ctrl + arrows` | Resize the window 40 px at a time (hold to repeat): right/left wider/narrower, down/up taller/shorter; a tiled window moves its split |
| `Super + 1…9,0` / `Super + Shift + 1…9,0` | Workspace / move to workspace |
| `Super + Shift + S` / `Print` | Screenshot of an area, a window or a display |
| `Super + Shift + Alt + S` / `Alt + Print` | Screenshot of the display with the focus |
| `Super + left/right drag` | Move / resize window |
| `XF86AudioPlay` / `XF86AudioPause` | Play/pause toggle / pause |
| `XF86AudioNext` / `XF86AudioPrev` / `XF86AudioStop` | Next / previous / stop |
| `XF86Calculator` | Calculator (`gnome-calculator`) |
| Multimedia keys | Volume, microphone, brightness |
| `Esc` | One step back, then close: out of an inner view first (the details of a network, a category of the launcher, a question such as clearing the clipboard history, the search of Settings); a panel the Control Center opened (Network, Bluetooth, Sound) goes back to it; the panel opened first closes |
| Outside click | Close panel |

### Touchpad gestures

Those of macOS, with three or four fingers alike (`input.lua`):

| Gesture | Action |
| --- | --- |
| Three or four fingers left / right | Next / previous workspace, following the fingers |
| Three or four fingers up | The [overview](#overview): the workspaces and the windows of this one (Mission Control), following the fingers; down takes it away the same way |
| Three or four fingers down | The windows of the active app (App Exposé), from every workspace, minimized ones too |
| Thumb and three fingers together | The apps, in the launcher |
| Thumb and three fingers apart | [Show desktop](#desktop-icons); again brings the windows back |

App Exposé is picked from with a click, or with the arrows and `Return`; `Esc`, a click outside or the same gesture closes it. The touchscreen has the same ones, and a few more ([Tablet and touch](../features/tablet-and-touch.md#gestures)).

### Desktop icons

The files of the Desktop folder (`xdg-user-dir DESKTOP`) are on the empty desktop of every monitor, from the top right corner down. `Super + F11` shows it: the windows stay as they are on their workspace, and the same keys, a window that opens or going to a workspace brings them back.

- A double click or `Return` opens (one tap in tablet mode). `Ctrl` + click adds to the selection, a drag from the empty desktop selects what it covers, `Ctrl + A` all of it.
- Dragging moves icons on the grid, or into a folder. A place is kept by name, the same on every monitor (`~/.local/state/desktop-shell/desktop-icons.json`).
- A right click or a long press on an icon: open, show in Files, rename (`F2`), arrange by name, move to the trash (`Delete`). On the empty desktop it opens the launcher.
- A `.desktop` file shows the name and icon of its application, and starts it, only if it is executable; otherwise it is a text file like any other, so that a download cannot pass for an app.

Files cannot be dragged between the desktop and an app. **Settings → Desktop → Desktop icons** turns them off.

In every panel **Tab/Shift+Tab** moves between the controls, and the panel scrolls to the one it reaches; a ring marks it. **Enter or Space** presses a button. On a piece of the Control Center the Menu key opens its details.

In the session menu, **↑/↓ and Tab/Shift+Tab** move focus; **Enter or Space** activates the button. Confirmation requests focus **Cancel**: use **←/→ or Tab** to choose the other button, which names the action. **Esc** cancels confirmation, then closes the panel. The first button receives focus on opening.

In the calendar, arrow keys move between days, PgUp/PgDn changes months, and Home selects today. In the wallpaper picker, arrows navigate the list, Enter opens a directory/selects an image, and Backspace goes to the parent; Tab reaches the path, apply, and restore controls.

## Omnibook action keys

Verified with `wev` on this machine. Fn/Fn Lock determines whether the action keys require holding Fn; ordinary F1/F2 function keys are not rebound.

| Physical action key | Event emitted by firmware | Action |
| --- | --- | --- |
| F1, two displays | `Super + P` | Displays: the connected monitors (the laptop panel as "Built-in display", others by the model they report, the connector beside the mode) and Extend, Mirror, External only or Laptop only |
| F2, calculator | `XF86Calculator` | GNOME Calculator |
| F10, play/pause | `XF86AudioPlay` | Play/pause the selected MPRIS player |
| F11, three diamonds | `XF86Launch2` | Control Center |

The original `Super + P` pseudotiling shortcut conflicted with the firmware's display key; pseudotiling now uses `Super + Ctrl + P`. These keys are bound in the machine profile, `hypr/.config/hypr/config/machines/omnibook_ultra_flip.lua`; [your own settings](configuration.md#your-own-settings) can bind keys of another keyboard the same way. The screenshot shortcut remains `Super + Shift + S`; no ordinary function-key shortcut was added for screenshots.

Media keys call Quickshell through `desktop-shell media ACTION`, using the same selected/playing/fallback player as the Control Center. Commands unsupported by that player, or commands with no available player, do nothing. Play/pause, pause, next, previous, and stop remain available while locked, without repeat-triggering transport actions. No additional media daemon or playerctl process is required.

## Workspaces per monitor

The bar shows occupied/active workspaces and at least two pills per monitor. Empty slots are placeholders: a workspace is created only when clicked or reached by scrolling, or by scrolling past the last pill. IDs are assigned globally without reusing another monitor's workspaces; special workspaces are excluded. Clicking first focuses the bar's monitor. Scrolling or a vertical touchpad gesture over the workspace area moves to the previous/next workspace, stopping at the first one. Scrolling past the last one opens a new workspace on that monitor, with the first free ID above it, if the last one has windows; an empty last workspace stops the scroll, since Hyprland removes an empty workspace once you leave it. Touchpad deltas accumulate to prevent accidental switches; the area responds over the entire bar height.

Each workspace has its own layout (`config/workspace_layouts.lua`): **tiling** (dwindle, the default), **scrolling** (windows side by side in a row that scrolls), or **floating** (what it holds and what opens there floats, a new window in the middle of the screen at 60% of its width and height, while dialogs keep their own size and place; going back tiles again only the windows it floated). `Super + Ctrl + L` or a click on the focused workspace's pill changes it, the pill then shows the glyph of a layout other than tiling, and its tooltip names it. The choice is kept in `~/.local/state/desktop-session/workspace-layouts.json` across reloads and logins; named and special workspaces keep the default.

In `Config.qml`: `minimumWorkspaces: 2` (minimum 2, maximum 10), `workspaceScroll: true` and `workspaceNumbers: false`. Turning `workspaceNumbers` on (Settings → Desktop → Bar, "Show workspace numbers") draws each workspace's number inside the active pill and in place of the other dots; the bar height does not change.

## Floating windows

Floating windows work as on other desktops (`config/windows.lua`). Every one has a title bar with minimize, maximize and close, drag to move, double click to maximize. Applications draw their own where they can (GTK, browsers, Electron, Qt 6), and the others get one that looks the same ([title bars](plugins.md#title-bars)). The three buttons are the same everywhere (`desktop-theme` sets GNOME's `button-layout` to `appmenu:minimize,maximize,close`). Every edge resizes the window under the pointer, without `Super`. Maximize fills the screen between the bar and the dock and a second press gives the window its size and place back; on a tiled window an application's own maximize does nothing, since its tile is its place.

Minimize (the button, `Super + H`, the window menu of the bar or the global menu) hides the window in the special workspace `special:minimized`. Its app stays in the dock with a fainter dot; a click on it, the window in its menu (marked "minimized") or the window in `Alt + Tab` brings it back to the workspace it left, which comes to the front. Where each window came from survives a reload of the configuration (`$XDG_RUNTIME_DIR/desktop-minimized`).

## Shelf

`Super + A` drops the shelf down over any workspace: the windows you put there, such as the notes you take from several workspaces or a reference picture. `Super + Shift + A` puts the active window on it, without showing it, or takes a shelf window back to the workspace below. Several windows sit side by side. It hides with `Super + A` again, a click or tap outside, or a workspace change; its windows keep running. Empty it does not open, and an OSD names the keys that put a window there.

It is the special workspace `shelf`, laid out and dimmed as the [assistant console](../features/ai-assistant.md#how-it-is-wired) (`config/console.lua`), and works without the assistant. An app opened while the shelf is shown goes to the workspace below and hides it; dialogs and new windows of an app already on the shelf stay. Its windows are not in `Alt + Tab`. To use other keys, see [your own settings](configuration.md#your-own-settings).

## Dock

A dock sits at the bottom of every monitor, hidden by default and reserving no space. Push the pointer against the bottom edge (a 3 px strip that leaves 64 px free at each corner for the hot corner and gestures) and it slides up after 120 ms; it slides away 400 ms after the pointer leaves. It also shows by itself on an empty workspace, for about a second after `Super + Alt + N`, and for about three seconds when a window asks for attention (its icon pulses and its dot turns red). It never shows over a fullscreen window or under the overview.

Pinned apps come first, then a separator, the other running apps and the last three closed (Settings → Desktop → Dock → Show recent apps; pinned apps are not among them), then another separator, a folder and the trash. Apps are grouped by desktop entry (the `zen` window class belongs to `zen-browser`); apps without a desktop entry keep their window class and a generic icon. A dot marks running apps, widens for the focused one and fades when every window of the app is minimized. Icons near the pointer magnify (up to 1.4× under it) and the dock widens around them. Left click opens a pinned app, focuses a running one (a window on the current workspace first, a minimized one only when the app has nothing else open, which restores it), or, when it is already focused, cycles through its windows; middle click opens a new instance.

**Resize**: drag the last separator up or down; the icons follow the pointer, from 32 to 64 px, and the size is the one of Settings.

**Folder**: a click opens it as a fan, with the latest files nearest to the dock (10 at most, fewer on a low screen) and the folder at the top. A click opens a file, a right click shows it in Files; Up/Down, Enter and Esc work too. It is Downloads until you choose another one, in Settings or from its menu (right click → Another folder…).

**Trash**: always the last on the right. A click opens it, its menu empties it after a question, and files dragged onto it from a file manager go there (the dock comes up when they reach the bottom edge). Files on a disk without a trash, such as those in `/tmp`, stay where they are and a notification says so. The folder and the trash can each be removed, from their menu or in Settings.

Right click opens the app menu: its windows (choose one to focus it; the focused one is marked), the actions its desktop entry declares (for example a private window), New window, Pin to dock / Unpin from dock, and Close, or "Close all N windows" with a confirmation. Arrow keys, Enter and Esc work in the menu; an outside click closes it.

Pins can also be changed by dragging: hold a pinned icon and move it at least 6 px (in tablet mode, keep a finger still on it for 2 s, past its menu, until the icon lifts), then drop it on another slot to reorder, or lift it more than an icon above the dock until it fades and says "Remove", and release to unpin it. In the launcher (`Super + Space`), pinned apps carry a pin mark on the right; `Ctrl+P` or a right click pins or unpins the selected app.

`Super + D` shows the dock on the focused monitor and gives it the keyboard: Left/Right (or Tab) move a selection ring with the app name, Home/End jump to the ends, Enter opens or focuses the app, Shift+Enter opens a new instance, the Menu key or Shift+F10 opens the app menu (Esc there returns to the dock), and Esc or `Super + D` hides the dock and keeps it down, even on an empty workspace, until the pointer visits it. Activating an app or clicking outside the dock ends keyboard mode. `Super + Alt + 1`…`9` activate items by position without taking the keyboard. `desktop-shell dock show|hide|toggle|launch N` does the same from scripts.

## Do Not Disturb, Keep awake and notification history

`Super + Ctrl + N` and `Super + Ctrl + K` toggle Do Not Disturb and Keep awake, the same switches as in the Control Center. An OSD shows the new state. It appears even with Do Not Disturb on, since it is the shell's own feedback rather than a notification. Both states are saved, so they survive shell restarts and logins until changed. With Keep awake on, the computer does not suspend on idle, and the bar shows the cup icon.

**Reminders** (`Super + Ctrl + M`, or `desktop-shell remind 20 "Tea"`, `remind list`, `remind clear`) come as a notification at their time, even with Do Not Disturb on (the only ones that pop up then), and stay until dismissed. While one is pending the bar shows the minutes to the next (the `reminders` widget, in every layout preset), and a click on it opens the dialog. They are kept in `~/.local/state/desktop-shell/session.json`, so a restart keeps them; one due while the session was closed comes at the next login and says when it was due. A reminder is for the day ahead: 24 hours at most.

A **focus session** is Do Not Disturb for a while: `Super + Ctrl + F` starts one of `Config.focusMinutes` (25), and a right click on Do Not Disturb in the Control Center offers 25, 50 or 90 minutes. The bar shows the minutes left beside the bell. When it ends, Do Not Disturb goes back to how it was before and a notification says so; turning Do Not Disturb off ends it early. It is saved like the other switches, so a shell restart keeps it. `desktop-shell focus toggle|start [MINUTES]|stop` does the same.

The notification history is described in [Notifications](../features/notifications.md).

## Theming

See [Theming](../features/theming.md).

## Clipboard

`Super + Alt + Space` opens the history in the launcher: search, arrows/Enter to copy, individual deletion, clearing with confirmation, and collection pause. Copying closes the panel; paste into an application with its normal shortcut. Cliphist retains text and images, with two `wl-paste` watchers managed by the shell. An image reads “Image · 2448×1600 · 745 KiB” with a small thumbnail, made when its row first comes on screen (`clipboard.py thumbnails`: cliphist decodes the image and ImageMagick scales it into `$XDG_RUNTIME_DIR/desktop-shell/clipboard/`, private and in memory); the thumbnail is removed with its entry, by a delete, a clear, or the next listing once cliphist has dropped it. Hyprland's XWayland bridge synchronizes the X11/Wayland selection; no second synchronizer is started. Hyprland may limit X11 reading when no X11 window has focus.

`clipboardEnabled: true` and `clipboardMaxItems: 200` are in `Config.qml`. Pause resets on restart. History persists in `$XDG_CACHE_HOME/cliphist/db` (normally `~/.cache/cliphist/db`), with a private directory: **it is stored on disk, unencrypted**. Cliphist ignores selections marked `sensitive` by an application; this requires the application to mark them. Disable collection or pause it for content you do not want retained. History does not synchronize the X11 primary/mouse selection.

## Screen recording

`Super + Ctrl + R` opens the Quickshell panel. Choose a display or area, then None/Speaker/Microphone audio and Start. For areas, drag within a single monitor; `Esc` cancels. While recording, the bar shows an icon and elapsed time: clicking stops and saves; the panel also offers **Stop and save**. Recording continues while the panel is closed. The wrapper forwards SIGINT to the recorder to finalize the file even when terminated by the shell.

Videos are saved to the XDG Videos directory, in `Recordings`, with unique filenames and private permissions. Format: Matroska (`.mkv`), VP9 video, and Opus audio when enabled. In `Config.qml`: `recordingFramerate: 30` (1–60) and `recordingCodec: "libvpx-vp9"`. Speaker audio captures the default output's monitor at startup; Microphone uses the default input. Change devices before starting. Stop recording before leaving the session.

## Screenshots

The shell freezes the screen as it is, open menus included, then lets you choose and draw on it.

| Shortcut | Capture |
| --- | --- |
| `Super + Shift + S` / `Print` | An area, a window or a display, from the bar at the bottom |
| `Super + Shift + Alt + S` / `Alt + Print` | The display with the focus, straight to the tools |

- **Choose:** the bar has **Area**, **Window** and **Screen**; `Tab` or `Space` goes to the next. Drag an area, or click a window or a display. The same shortcut again, `Esc` or the right button leaves.
- **Adjust:** drag the handles or the inside of an area; the arrows move it by a pixel, ten with `Shift`. An area stays within one display.
- **Draw:** select and move (`V`), rectangle (`R`), ellipse (`E`), arrow (`A`), freehand (`D`), highlighter (`H`), text (`T`), pixelate (`P`), numbers (`N`), in seven colors and three sizes. `Shift` keeps squares, circles and arrows regular. With `V` a mark can be dragged, moved with the arrows, recolored, or deleted with `Delete`. `Ctrl + Z` undoes, `Ctrl + Shift + Z` or `Ctrl + Y` repeats. In a text, `Shift + Enter` starts a new line, `Enter` or `Esc` ends it.
- **Finish:** `Enter`, `Ctrl + C`, a double click or the check mark saves and copies. The same bar can instead copy the text of the area, read a QR code, or hand it to the assistant (with the profile part `assistant`).

PNGs have the pixels of the display and go to the XDG Pictures directory under `Screenshots`; the notification opens the picture or its folder. A window alone has transparent rounded corners and a shadow. One that is partly covered is captured whole, on a plain background instead of the glass.

The launcher has the three captures too, and `desktop-shell capture [region|window|screen|cancel]` opens them from a script. Panel recording uses wf-recorder.

## Overview

The workspaces of the monitor in miniature along the top, with a "+" for a new one, and below them the windows of the current workspace, live and side by side, over the wallpaper. Every monitor shows its own.

It opens with `Super + Tab`, three or four fingers up on the touchpad or the touchscreen, the assist button, the launcher (**Overview**), `desktop-shell overview`, or the top-left corner of a monitor: rest the pointer in the 8 px zone of the bar for 220 ms. The corner fires once per visit, so leave it to use it again, clicks still reach the button under it, and it is off in tablet mode.

| In the overview | |
| --- | --- |
| Click on a window, or the arrows and `Enter` | Goes to it |
| Click on a workspace, or its number | Goes there (`0` is the tenth) |
| Drag a window onto a workspace or the "+" | Moves it there |
| The button at the corner of a window | Closes it; shown under the pointer, always in tablet mode |
| Any letter | Opens the launcher and searches |
| `Esc`, a click beside the windows, the corner, three or four fingers down | Closes the overview |

Minimized windows are in the dock and not here. A new workspace left empty goes away, as everywhere in Hyprland. Over a moving wallpaper the overview shows its still picture.

Touch gestures are in [Tablet and touch](../features/tablet-and-touch.md).

## AI assistant

See [AI assistant](../features/ai-assistant.md).

## System updates

When updates are available, an icon with their number appears in the bar (checked 5 minutes after login and every 6 hours; offline, it keeps the last list and tries again 30 minutes later) and a notification announces new ones. Its panel lists them (the first 100 packages, then how many more) with **Check now** and **Update**. A switch on each section chooses what to update, and **Update** applies it right there, in the background, behind one password or fingerprint prompt, showing the progress and the log ([integrations](integrations.md)). A Hyprland update is flagged, since the plugins are rebuilt at the next login after it.

The list includes **Firmware**: the devices fwupd has a newer version for (its metadata is kept current by `fwupd-refresh.timer`), updated with the rest; one that is applied at boot (UEFI capsules) then asks for the restart. Before it starts, **Update** checks there are 2 GB free on the system disk (a transaction that runs out of room leaves the system between versions) and refuses otherwise; while it runs, the computer does not suspend, even with the lid closed. When it fails for a known cause (the disk full, a server out of reach, a package signature, two packages wanting the same files, another package manager running, the boot image not built, the prompt refused), the notification and the panel name it instead of the last line of the log.

Every check also asks whether a **restart** is needed for what an update replaced: a new kernel (`dnf needs-restarting`; on Arch, the running kernel's modules gone), core libraries dnf names, Hyprland's own binary (log out and back in), or a firmware update waiting for the boot. The panel then shows **Restart needed** with the reasons and **Restart…** (the session menu), and the bar icon stays, with the restart glyph, until it is done; this also covers updates made in a terminal. The answer belongs to the boot it was found in: after a reboot it is gone at once, without waiting for the next check.

## Assist button

See [Tablet and touch](../features/tablet-and-touch.md#assist-button).

## On-screen keyboard

See [On-screen keyboard](../features/on-screen-keyboard.md).

## Panel data

The calendar shows the weather on top: now (condition, temperature, feels-like, wind) and every two hours, from Open-Meteo, for the place GeoClue finds (city accuracy, named from OpenStreetMap) or `Config.weatherCity`; offline it shows the last reading and its time (`Config.weatherEnabled`). Audio uses PipeWire nodes and changes default devices through Quickshell APIs; WirePlumber decides how to route existing streams. The names come from the active port of each device (`pactl -f json list`: its type, whether something is plugged in, and the monitor name from the HDMI ELD), read at startup, when the devices change and when a panel listing them opens, and on card events (hotplug) while one is open; without `pactl` HDMI outputs are only named by number and none is dimmed. UPower supplies battery power in W, energy in Wh, and estimated times: this is not total wall-socket consumption and may vary over time. Missing estimates are indicated without inventing a runtime. The calendar reads enabled Evolution Data Server sources, including Online Accounts; GNOME still manages synchronization and credentials. Reads may require network access. Events remain in shell memory; EDS keeps its own cache. Do Not Disturb silences popups while retaining notifications in the center; it is kept across shell restarts and logins ([below](#do-not-disturb-keep-awake-and-notification-history)).

Tray menus open below the icon on the same monitor. Positioning follows actual Wayland surface dimensions; near an edge it is constrained to available space, and submenus may open to the left.

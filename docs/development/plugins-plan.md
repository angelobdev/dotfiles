# Leaving the third-party Hyprland plugins

[← Roadmap](roadmap.md)

Step 1 is done and Hyprspace removed; step 2 is written and HyprCapture stays installed until it has been used for a while (2026-12-28). The rest is a plan, to be taken one plugin at a time. Numbers are from the pinned revisions on 2026-12-28 (Hyprland 0.57.2, Quickshell 0.3.2).

## Why

- Every plugin runs inside the compositor: a crash in one ends the session, and each Hyprland release waits until all five compile against it (`VERIFIED` in `scripts/hyprpm/bundle.py`).
- HyprCapture brings most of the code and nearly all the build dependencies (Qt, OpenCV, OpenSSL, ICU, PipeWire and FFmpeg headers).
- hyprglass and HyprCapture hook private functions of Hyprland, which can change in any release.

| Plugin | Lines | License | What the desktop uses | Can the shell do it? |
| --- | --- | --- | --- | --- |
| HyprCapture | 42 000 | GPL-3 | area and monitor capture with an editor | yes |
| Hyprspace | 1 700 | GPL-2 | the overview | yes |
| hyprbars, patched | 1 300 | BSD-3 | title bars on floating windows, the minimize and maximize apps ask for | no |
| hyprgrass, patched | 4 700 | BSD-3 | touchscreen gestures, one finger as pointer | no |
| hyprglass | 14 000 | BSD-3 | glass behind windows and shell surfaces | in part |

## What the shell cannot do

- **Touch over other windows.** A layer sees only the touches on itself, and Hyprland's own `hl.gesture` is for the touchpad.
- **Title bars.** A layer that follows a window lags behind it while it moves and does not stack with it.
- **What is behind a surface, live.** A client never receives the picture under it. A capture of the monitor contains the surface itself; `no_screen_share` hides it as a black box, not as what is behind.

## Proposal

Move to Quickshell what a client can do, and put the rest in one small plugin of our own, `desktop-hypr`, kept in this repository. It has only the events and decorations Hyprland exposes, without function hooks where possible.

1. **Overview in Quickshell.** Done, Hyprspace removed: `services/Overview.qml` and `overview/`, in the place of Hyprspace everywhere it was opened, plus `Super + Tab` ([guide](../guide/interface.md#overview)). 120 Hz and about 40 ms before it moves, on the built-in display. Still to see: two monitors, a finger on the screen.
2. **Screenshots in Quickshell.** Written: `services/Capture.qml` and `capture/`, on all four shortcuts ([guide](../guide/interface.md#screenshots)). The file has exactly the pixels of the screen at scale 1.667. Still to see: two monitors, HDR. To remove at the end: `plugins.hyprcapture`, its pin and build packages, its block in `plugins.lua`, and the name Hyprspace left in `build()` of `scripts/hyprpm/build.py` (a change there rebuilds every plugin, so it waits for this one).
3. **`desktop-hypr`, title bars and minimize.** From hyprbars (BSD-3, notice kept): our two patches become plain code, and what we do not use goes.
4. **`desktop-hypr`, touch.** From hyprgrass (BSD-3): swipes, pinches, long presses, held touches and one finger as pointer, the ones bound in `plugins.lua`. The riskiest step to test, since it needs hands on the screen. **The overview must follow the fingers 1:1**, on the touchscreen and on the touchpad: `hl.gesture` calls its function once, when the swipe is recognised, so the plugin reads the swipe itself and sends `desktop-overview track VALUE` (0 to 1) as it moves, then `commit` or `cancel` by how far and how fast it was let go. The shell already takes them; what is missing is the speed at release, to carry into the animation.
5. **Glass.** To choose, after a prototype of each:
   - **A. Our own renderer in `desktop-hypr`**, only the liquid look: blur, edge refraction, density. Same picture as now, live, on windows too. It is the largest part to write and to keep up with Hyprland, and needs at least a hook or a pass element of the renderer.
   - **B. Shell only.** Hyprland's native blur behind everything, and for what opens for a moment (launcher, Control Center) a still of the screen taken just before, bent by `lens.frag`, which already does this inside Settings. No hook, but the dock, menus and windows lose refraction, and a video behind stays still.
   - **C. Keep hyprglass** as the only third-party plugin.

Each step ships alone, keeps the old plugin installable until the new part has been used for a while, and removes its profile part, its pins and its documentation at the end. Steps 1 and 2 remove 43 700 of about 63 700 lines from the compositor and most build packages. A plugin of our own still has to be compiled for each Hyprland release.

## To measure first

- Step 1: battery cost of the live previews with many windows (three cost about 6% of a core in the shell and little more in Hyprland).
- Step 2: whether `ScreencopyView` keeps HDR content acceptable. The first picture takes 26 to 42 ms.
- Step 5 B: the delay a capture adds before the launcher opens.

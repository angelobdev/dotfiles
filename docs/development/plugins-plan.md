# Leaving the third-party Hyprland plugins

[← Roadmap](roadmap.md)

A plan, not a decision: nothing here is implemented. Numbers are from the pinned revisions on 2026-12-28 (Hyprland 0.57.2, Quickshell 0.3.2).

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

1. **Overview in Quickshell.** `WindowSwitcher.qml` already draws windows of every workspace with `ScreencopyView`. The overview adds the workspaces, drag between them, a new one at the end. It takes the place of Hyprspace in the corner of the bar, the touchpad and touchscreen gestures and the assist button; `bar_visibility.py`, which exists because Hyprspace hides the bar, may go too. Done when: open and close at 120 Hz, two monitors, bar and dock never flicker.
2. **Screenshots in Quickshell.** Freeze each monitor in a still `ScreencopyView`, select an area, a window or a monitor, then edit: arrow, box, text, highlight, pixelate. Save, copy, notify as now. Done when: native pixels at scale 1.667 and across monitors of different scale. Recording already uses wf-recorder.
3. **`desktop-hypr`, title bars and minimize.** From hyprbars (BSD-3, notice kept): our two patches become plain code, and what we do not use goes.
4. **`desktop-hypr`, touch.** From hyprgrass (BSD-3): swipes, pinches, long presses, held touches and one finger as pointer, the ones bound in `plugins.lua`. The riskiest step to test, since it needs hands on the screen.
5. **Glass.** To choose, after a prototype of each:
   - **A. Our own renderer in `desktop-hypr`**, only the liquid look: blur, edge refraction, density. Same picture as now, live, on windows too. It is the largest part to write and to keep up with Hyprland, and needs at least a hook or a pass element of the renderer.
   - **B. Shell only.** Hyprland's native blur behind everything, and for what opens for a moment (launcher, Control Center) a still of the screen taken just before, bent by `lens.frag`, which already does this inside Settings. No hook, but the dock, menus and windows lose refraction, and a video behind stays still.
   - **C. Keep hyprglass** as the only third-party plugin.

Each step ships alone, keeps the old plugin installable until the new part has been used for a while, and removes its profile part, its pins and its documentation at the end. Steps 1 and 2 remove 43 700 of about 63 700 lines from the compositor and most build packages. A plugin of our own still has to be compiled for each Hyprland release.

## To measure first

- Step 1: GPU time and memory with ten live previews; previews refreshed only on change are the fallback.
- Step 2: whether `ScreencopyView` keeps HDR content acceptable, and its first frame time.
- Step 5 B: the delay a capture adds before the launcher opens.

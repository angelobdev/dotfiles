# Leaving the third-party Hyprland plugins

[← Roadmap](roadmap.md)

Steps 1 and 2 are done, Hyprspace and HyprCapture removed (2026-12-28), and steps 3 and 4, hyprbars and hyprgrass removed (2026-12-29). hyprglass is the only third-party plugin left, and step 5 has its replacement. The rest is a plan, to be taken one plugin at a time. Numbers are from the pinned revisions on 2026-12-28 (Hyprland 0.57.2, Quickshell 0.3.2).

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
2. **Screenshots in Quickshell.** Done, HyprCapture removed: `services/Capture.qml` and `capture/`, on all four shortcuts ([guide](../guide/interface.md#screenshots)). The file has exactly the pixels of the screen at scale 1.667. Still to see: two monitors, HDR.
3. **`desktop-hypr`, title bars and minimize.** Done, hyprbars removed: `native/desktop-hypr`, and `native/qt-title-bar`, so that Qt 6 applications draw their own bar ([guide](../guide/plugins.md#title-bars)).
4. **`desktop-hypr`, touch.** Done, hyprgrass removed. The touchscreen has the gestures of the touchpad; the workspaces and the overview follow the fingers on both ([guide](../features/tablet-and-touch.md#gestures)). `touch.hpp` decides what the fingers mean, without Hyprland, and `scripts/tests/test_touch.cpp` tries it; `gestures.cpp` does it. Left for later: swipes from the edges with one finger, as on an iPad (up from the bottom the overview, down from the top right the Control Center, from the top left the notifications).
5. **Glass.** Option A chosen (2026-12-29), written and waiting for daily use; hyprglass stays installable until then. Hyprland 0.57 has blurs that can be swapped (`render/blur/Provider.hpp`), so the glass is one of them (`native/desktop-hypr/glass.cpp`) instead of a renderer of its own: no function hook and no pass element, only the private member `CHyprGLRenderer::m_blur`, reached so that a Hyprland without it fails to compile. Hyprland keeps the order, the damage and the animations.
   - The shape of a window comes with the blur; that of a piece of the shell is a distance field of what its surface draws, made again only when the surface changes.
   - `hyprctl eval 'desktop_glass("hyprglass")'` shows the other glass until the next reload.
   - At the removal: the pin, the part `plugins.hyprglass`, `Installed.has("plugins", "hyprglass")`, the remapping after a rotation in `Tablet.qml`, and the filter of the edge options in its block of `plugins.lua`. Lens depth and rim reflection stay: the lens of version 4 uses them.
   - The other options were Hyprland's own `acrylic` variant (it takes a whole layer as one rectangle, so the cards have no edge, and it does not adapt to what is behind), the shell only, or hyprglass as it is.

Each step ships alone, keeps the old plugin installable until the new part has been used for a while, and removes its profile part, its pins and its documentation at the end. Steps 1 and 2 remove 43 700 of about 63 700 lines from the compositor and most build packages. A plugin of our own still has to be compiled for each Hyprland release.

## To measure first

- Step 1: battery cost of the live previews with many windows (three cost about 6% of a core in the shell and little more in Hyprland).
- Step 2: whether `ScreencopyView` keeps HDR content acceptable. The first picture takes 26 to 42 ms.

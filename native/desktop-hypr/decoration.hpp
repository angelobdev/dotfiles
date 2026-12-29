#pragma once

#include <hyprland/src/desktop/DesktopTypes.hpp>

// Who draws the title bar of a window.
namespace TitleBar {
    enum eOwner {
        APP,     // the application, always (GTK, browsers, Electron): it never asked Hyprland for one
        ASKED,   // the application, because the plugin tells it to while the window floats (Qt)
        DESKTOP, // bar.cpp
        NOBODY,
    };

    void   init();
    void   exit();
    eOwner owner(PHLWINDOW window);
    // Tells an ASKED window whether to draw its bar: only while it floats.
    void negotiate(PHLWINDOW window, bool floating);
    void requestMinimize(PHLWINDOW window);
    void toggleMaximize(PHLWINDOW window);
}

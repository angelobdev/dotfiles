#pragma once

#include <array>

#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/config/values/types/ColorValue.hpp>
#include <hyprland/src/config/values/types/IntValue.hpp>
#include <hyprland/src/config/values/types/StringValue.hpp>

inline HANDLE PHANDLE = nullptr;

// Set from windows.lua, with the colours of the theme (title-bar.conf.tpl has the same ones for Qt).
struct SOptions {
    SP<Config::Values::CColorValue>  bar, barInactive, text;
    SP<Config::Values::CStringValue> font;
    // The symbolic icons of the buttons, closest to the edge first; without one the bar draws it.
    std::array<SP<Config::Values::CStringValue>, 3> icons;
    SP<Config::Values::CIntValue>    fontSize;
};
inline SOptions g_options;

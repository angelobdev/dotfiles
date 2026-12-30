#pragma once

#include <array>

#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/config/values/types/ColorValue.hpp>
#include <hyprland/src/config/values/types/FloatValue.hpp>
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
    // Set from input.lua: one finger from the top or the bottom of the touchscreen.
    SP<Config::Values::CIntValue>    edgeSwipes;
};
inline SOptions g_options;

// Set from plugins.lua, with the glass of the theme (theme_core.py glass_look).
struct SGlassOptions {
    SP<Config::Values::CIntValue>    enabled;
    SP<Config::Values::CStringValue> layers;
    SP<Config::Values::CColorValue>  tint;
    SP<Config::Values::CFloatValue>  threshold, blur, refraction, rim, height, clarity, reflection, chroma, brightness, dim, boost, saturation, contrast, glow, shine, angle, bevel, bevelSize, bevelShadow, grain;
};
inline SGlassOptions g_glass;

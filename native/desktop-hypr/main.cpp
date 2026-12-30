#include <any>
#include <stdexcept>

extern "C" {
#include <lua.h>
}

#include "bar.hpp"
#include "decoration.hpp"
#include "gestures.hpp"
#include "glass.hpp"
#include "globals.hpp"

APICALL EXPORT std::string PLUGIN_API_VERSION() {
    return HYPRLAND_API_VERSION;
}

// hl.plugin.desktop is how the configuration knows the plugin is there, and what it does: 2 has the gestures, 3 the glass,
// 5 the swipes from the edges.
static int version(lua_State* L) {
    lua_pushinteger(L, 5);
    return 1;
}

APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE handle) {
    PHANDLE = handle;
    if (std::string{__hyprland_api_get_hash()} != __hyprland_api_get_client_hash())
        throw std::runtime_error("[desktop-hypr] built for another Hyprland");

    using namespace Config::Values;
    const auto add = [](const auto& value) { HyprlandAPI::addConfigValueV2(PHANDLE, value); };
    add(g_options.bar = makeShared<CColorValue>("plugin:desktop:title_bar", "The title bar", 0xff303030));
    add(g_options.barInactive = makeShared<CColorValue>("plugin:desktop:title_bar_inactive", "The title bar of a window without the focus", 0xff242424));
    add(g_options.text = makeShared<CColorValue>("plugin:desktop:title_text", "Its title and its buttons", 0xffffffff));
    add(g_options.font = makeShared<CStringValue>("plugin:desktop:title_font", "The font of the title", "Sans"));
    add(g_options.fontSize = makeShared<CIntValue>("plugin:desktop:title_font_size", "Its size", 11));
    add(g_options.edgeSwipes = makeShared<CIntValue>("plugin:desktop:edge_swipes", "One finger from an edge of the touchscreen brings the dock, the overview and the panels", 1));

    constexpr const char* ICONS[] = {"plugin:desktop:icon_close", "plugin:desktop:icon_maximize", "plugin:desktop:icon_minimize"};
    for (size_t i = 0; i < g_options.icons.size(); ++i)
        add(g_options.icons[i] = makeShared<CStringValue>(ICONS[i], "The symbolic icon of that button, an SVG file", ""));

    HyprlandAPI::addLuaFunction(PHANDLE, "desktop", "version", ::version);

    Glass::init();
    Gestures::init();
    TitleBar::init();
    TitleBars::init();
    HyprlandAPI::reloadConfig();
    return {"desktop-hypr", "What the desktop needs inside the compositor", "dotfiles", "1.4"};
}

APICALL EXPORT void PLUGIN_EXIT() {
    TitleBars::exit();
    TitleBar::exit();
    Gestures::exit();
    Glass::exit();
}

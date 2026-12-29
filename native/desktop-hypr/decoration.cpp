#include <algorithm>
#include <any>
#include <filesystem>
#include <format>
#include <fstream>
#include <functional>
#include <map>
#include <optional>
#include <sstream>
#include <string>
#include <unordered_map>
#include <vector>

// The decoration objects of the clients and the resource of a toplevel have no accessor.
#define private public
#include <hyprland/src/protocols/XDGDecoration.hpp>
#include <hyprland/src/protocols/XDGShell.hpp>
#undef private

#include <hyprland/src/config/shared/actions/ConfigActions.hpp>
#include <hyprland/src/desktop/rule/windowRule/WindowRule.hpp>
#include <hyprland/src/desktop/rule/windowRule/WindowRuleApplicator.hpp>
#include <hyprland/src/desktop/rule/windowRule/WindowRuleEffectContainer.hpp>
#include <hyprland/src/desktop/state/WindowState.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/ipc/s2/S2.hpp>
#include <hyprland/src/managers/eventLoop/EventLoopManager.hpp>
#include <hyprland/src/managers/fullscreen/FullscreenController.hpp>
#include <hyprland/src/protocols/core/Compositor.hpp>

#include "decoration.hpp"
#include "globals.hpp"

namespace {
    // Window rule "desktop:title_bar": app, desktop or none, for the applications the plugin gets wrong.
    uint32_t                                                   ruleIdx = 0;
    std::vector<CHyprSignalListener>                           busListeners;
    std::unordered_map<Desktop::View::CWindow*, std::vector<CHyprSignalListener>> windowListeners;
    std::unordered_map<pid_t, bool>                            drawsWhenTold;

    SP<CXDGToplevelResource> toplevelOf(PHLWINDOW window) {
        const auto surface = window->backend().isX11() ? nullptr : window->backend().surface();
        if (!surface || !surface->m_role || surface->m_role->role() != SURFACE_ROLE_XDG_SHELL)
            return nullptr;
        const auto xdg = static_cast<CXDGSurfaceRole*>(surface->m_role.get())->m_xdgSurface.lock();
        return xdg ? xdg->m_toplevel.lock() : nullptr;
    }

    CXDGDecoration* decorationOf(PHLWINDOW window) {
        const auto toplevel = toplevelOf(window);
        if (!toplevel || !toplevel->good())
            return nullptr;
        const auto found = PROTO::xdgDecoration->m_decorations.find(toplevel->m_resource->resource());
        return found == PROTO::xdgDecoration->m_decorations.end() ? nullptr : found->second.get();
    }

    // A Qt 6 process that will find native/qt-title-bar, built for its minor version, where it looks for plugins: read
    // from inside its own root, so a sandboxed application without it gets the bar of the desktop.
    bool findsQtTitleBar(pid_t pid) {
        const std::string proc = std::format("/proc/{}", pid);
        std::ifstream     maps(proc + "/maps");
        std::string       line, minor;
        while (minor.empty() && std::getline(maps, line)) {
            const auto at = line.find("libQt6WaylandClient.so.6.");
            if (at != std::string::npos)
                minor = line.substr(at + 25, line.find_first_not_of("0123456789", at + 25) - at - 25);
        }
        if (minor.empty())
            return false;

        std::ifstream environment(proc + "/environ");
        bool          chosen = false;
        std::string   paths;
        while (std::getline(environment, line, '\0')) {
            chosen = chosen || line == "QT_WAYLAND_DECORATION=desktop";
            if (line.starts_with("QT_PLUGIN_PATH="))
                paths = line.substr(15);
        }
        std::istringstream split(paths);
        std::error_code    ignored;
        while (chosen && std::getline(split, line, ':')) {
            if (!line.empty() && std::filesystem::exists(std::format("{}/root{}/wayland-decoration-client/libdesktop-6.{}.so", proc, line, minor), ignored))
                return true;
        }
        return false;
    }

    // Hyprland answers "server side" to every client and every request: here the answer follows the window.
    void answer(CXDGDecoration* decoration, CXDGToplevelResource* toplevel, zxdgToplevelDecorationV1Mode mode) {
        decoration->m_resource->setSetMode([decoration, mode](CZxdgToplevelDecorationV1*, zxdgToplevelDecorationV1Mode wanted) {
            decoration->mostRecentlyRequested = wanted;
            decoration->m_resource->sendConfigure(mode);
        });
        decoration->m_resource->setUnsetMode([decoration, mode](CZxdgToplevelDecorationV1*) { decoration->m_resource->sendConfigure(mode); });
        if (decoration->mostRecentlySent == static_cast<uint32_t>(mode))
            return;
        decoration->mostRecentlySent = mode;
        decoration->m_resource->sendConfigure(mode);
        if (const auto surface = toplevel->m_owner.lock())
            surface->scheduleConfigure();
    }

    // Hyprland does not say that windows can be minimized, and GTK and Kitty disable or hide the button.
    void announceMinimize(PHLWINDOW window) {
        const auto toplevel = toplevelOf(window);
        if (!toplevel || !toplevel->good() || toplevel->m_resource->version() < 5 /* wm_capabilities */)
            return;
        uint32_t capabilities[] = {XDG_TOPLEVEL_WM_CAPABILITIES_FULLSCREEN, XDG_TOPLEVEL_WM_CAPABILITIES_MAXIMIZE, XDG_TOPLEVEL_WM_CAPABILITIES_MINIMIZE};
        wl_array array          = {.size = sizeof(capabilities), .alloc = 0, .data = capabilities};
        toplevel->m_resource->sendWmCapabilities(&array);
    }

    // Hyprland drops the minimize an application asks for. The desktop suppresses maximize requests (rules.lua), as a
    // tiled window has nowhere to grow; a floating one is maximized here.
    void onStateRequest(PHLWINDOW window, const Desktop::View::SBackendStateRequest& request) {
        if (request.minimized.value_or(false))
            TitleBar::requestMinimize(window);
        if (!request.maximized.has_value() || !window->isFloating())
            return;
        // Hyprland hands on the opposite of the current state whatever the client asked: Kitty unsets it as it starts.
        const auto toplevel = toplevelOf(window);
        const bool wanted   = toplevel ? toplevel->m_state.requestsMaximize.value_or(*request.maximized) : *request.maximized;
        if (wanted != Fullscreen::controller()->isFullscreen(window, Fullscreen::FSMODE_MAXIMIZED))
            TitleBar::toggleMaximize(window);
    }

    void onCreate(PHLWINDOW window) {
        PHLWINDOWREF ref       = window;
        auto&        listeners = windowListeners[window.get()];
        listeners.push_back(window->backend().m_events.stateRequest.listen([ref](const Desktop::View::SBackendStateRequest& request) {
            if (const auto window = ref.lock())
                onStateRequest(window, request);
        }));
        // Before Hyprland configures the window for the first time, but after it has read its rules: a bar that comes
        // or goes after the first frame would be seen.
        listeners.push_back(window->backend().m_events.commit.listen([ref](bool initial) {
            if (!initial)
                return;
            g_pEventLoopManager->doLater([ref] {
                const auto window = ref.lock();
                if (!window)
                    return;
                TitleBar::negotiate(window, window->m_ruleApplicator->static_.floating.value_or(window->isFloating() || window->backend().parent() || window->suggestsFloat(true)));
            });
        }));
        announceMinimize(window);
    }
}

TitleBar::eOwner TitleBar::owner(PHLWINDOW window) {
    const auto& props = window->m_ruleApplicator->m_otherProps.props;
    if (const auto rule = props.find(ruleIdx); rule != props.end()) {
        if (rule->second->effect == "none")
            return NOBODY;
        if (rule->second->effect == "desktop")
            return DESKTOP;
        if (rule->second->effect == "app")
            return decorationOf(window) ? ASKED : APP;
    }
    if (window->backend().isX11())
        return window->backend().traits().suggestsNoBorder ? APP : DESKTOP;
    if (!decorationOf(window))
        return APP;
    const auto pid = window->backend().pid();
    if (!drawsWhenTold.contains(pid))
        drawsWhenTold[pid] = findsQtTitleBar(pid);
    return drawsWhenTold[pid] ? ASKED : DESKTOP;
}

void TitleBar::negotiate(PHLWINDOW window, bool floating) {
    const auto decoration = decorationOf(window);
    if (!decoration)
        return;
    const auto toplevel = toplevelOf(window);
    const bool client   = floating && owner(window) == ASKED;
    // Hyprland tells every application it is maximized, so that none draws a border or a shadow: the bar needs the truth
    // for its button.
    toplevel->setMaximized(!client || Fullscreen::controller()->isFullscreen(window, Fullscreen::FSMODE_MAXIMIZED));
    answer(decoration, toplevel.get(), client ? ZXDG_TOPLEVEL_DECORATION_V1_MODE_CLIENT_SIDE : ZXDG_TOPLEVEL_DECORATION_V1_MODE_SERVER_SIDE);
}

void TitleBar::requestMinimize(PHLWINDOW window) {
    // As a taskbar request would be: windows.lua does it.
    IPC::Socket2::sock()->postEvent({.event = "minimized", .data = std::format("{:x},1", reinterpret_cast<uintptr_t>(window.get()))});
    Event::bus()->m_events.window.minimize.emit(window, true);
}

void TitleBar::toggleMaximize(PHLWINDOW window) {
    // Later: the request can come while Hyprland handles a commit of this window.
    g_pEventLoopManager->doLater([ref = PHLWINDOWREF{window}] {
        if (const auto window = ref.lock())
            (void)Config::Actions::fullscreenWindow(Fullscreen::FSMODE_MAXIMIZED, false, window);
    });
}

void TitleBar::init() {
    ruleIdx     = Desktop::Rule::windowEffects()->registerEffect("desktop:title_bar");
    auto& event = Event::bus()->m_events.window;
    busListeners.push_back(event.create.listen([](PHLWINDOW window) { onCreate(window); }));
    busListeners.push_back(event.destroy.listen([](PHLWINDOWREF window) { windowListeners.erase(window.get()); }));
    busListeners.push_back(event.close.listen([](PHLWINDOW window) { drawsWhenTold.erase(window->backend().pid()); }));
    for (auto* signal : {&event.open, &event.floating, &event.fullscreen, &event.updateRules})
        busListeners.push_back(signal->listen([](PHLWINDOW window) {
            if (validMapped(window))
                negotiate(window, window->isFloating());
        }));
    for (const auto& window : Desktop::windowState()->windows()) {
        onCreate(window);
        negotiate(window, window->isFloating());
    }
}

void TitleBar::exit() {
    // The answers are code of this plugin: back to one every client understands, before it goes.
    busListeners.clear();
    windowListeners.clear();
    for (const auto& window : Desktop::windowState()->windows()) {
        if (const auto decoration = decorationOf(window)) {
            toplevelOf(window)->setMaximized(true);
            answer(decoration, toplevelOf(window).get(), ZXDG_TOPLEVEL_DECORATION_V1_MODE_SERVER_SIDE);
            decoration->m_resource->setSetMode(nullptr);
            decoration->m_resource->setUnsetMode(nullptr);
        }
    }
    Desktop::Rule::windowEffects()->unregisterEffect(ruleIdx);
}

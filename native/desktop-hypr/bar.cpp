// The input handling and the rounded corners come from hyprbars (hyprwm/hyprland-plugins, BSD-3-Clause: LICENSE).
#include <algorithm>
#include <any>
#include <format>

#include "bar.hpp"

#include <cairo/cairo.h>
#include <hyprgraphics/image/Image.hpp>
#include <hyprland/src/Compositor.hpp>
#include <hyprland/src/config/shared/actions/ConfigActions.hpp>
#include <hyprland/src/desktop/state/FocusState.hpp>
#include <hyprland/src/desktop/state/ViewHitTester.hpp>
#include <hyprland/src/desktop/state/WindowState.hpp>
#include <hyprland/src/desktop/view/LayerSurface.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/desktop/view/window/WindowPresentation.hpp>
#include <hyprland/src/layout/LayoutManager.hpp>
#include <hyprland/src/managers/SeatManager.hpp>
#include <hyprland/src/managers/eventLoop/EventLoopManager.hpp>
#include <hyprland/src/managers/fullscreen/FullscreenController.hpp>
#define private public
#include <hyprland/src/managers/input/InputManager.hpp>
#undef private
#include <hyprland/src/pointer/PointerController.hpp>
#include <hyprland/src/protocols/LayerShell.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/state/MonitorState.hpp>

#include "decoration.hpp"
#include "globals.hpp"

using namespace Render::GL;

namespace {
    // A GTK 4 header bar, in logical pixels, as libadwaita draws it. qt-title-bar has the same ones.
    constexpr double HEIGHT      = 46;
    constexpr double BUTTON      = 24;
    constexpr double ICON        = 16;
    constexpr double DISTANCE    = 37; // between the centres of two buttons
    constexpr double EDGE        = 23; // from the centre of the first one to the edge of the window
    constexpr float  BACKGROUNDS[] = {0.10F, 0.15F, 0.30F}; // of a button: at rest, hovered, pressed
    constexpr float  INACTIVE    = 0.5F;
    constexpr int    TITLE_WEIGHT = 700;
    constexpr double POINT       = 96. / 72; // renderText measures in pixels
    constexpr double DRAG_AFTER  = 4;

    std::vector<WP<CTitleBar>>       bars;
    std::vector<CHyprSignalListener> listeners;

    CHyprColor colour(const SP<Config::Values::CColorValue>& value) {
        return CHyprColor{static_cast<uint64_t>(value->value())};
    }

    bool isActive(PHLWINDOW window) {
        return Desktop::focusState()->window() == window;
    }

    void line(cairo_t* cairo, std::initializer_list<std::pair<double, double>> points) {
        bool first = true;
        for (const auto& [x, y] : points) {
            first ? cairo_move_to(cairo, x, y) : cairo_line_to(cairo, x, y);
            first = false;
        }
        cairo_stroke(cairo);
    }

    // Around the origin, in any colour: the caller uses it as a mask.
    void drawSymbol(cairo_t* cairo, CTitleBar::eButton button, double scale) {
        if (const std::string PATH = g_options.icons[button]->value(); !PATH.empty()) {
            const double          PIXELS = std::round(ICON * scale);
            Hyprgraphics::CImage image(PATH, {PIXELS, PIXELS});
            const auto           SURFACE = image.success() ? image.cairoSurface() : nullptr;
            if (SURFACE && SURFACE->size().x > 0) {
                cairo_scale(cairo, ICON / SURFACE->size().x, ICON / SURFACE->size().y);
                cairo_set_source_surface(cairo, SURFACE->cairo(), -SURFACE->size().x / 2, -SURFACE->size().y / 2);
                cairo_paint(cairo);
                return;
            }
        }
        // The symbols of the Adwaita icon theme.
        cairo_set_source_rgb(cairo, 1, 1, 1);
        cairo_set_line_width(cairo, 2);
        if (button == CTitleBar::CLOSE) {
            cairo_set_line_cap(cairo, CAIRO_LINE_CAP_ROUND);
            line(cairo, {{-3, -3}, {3, 3}});
            line(cairo, {{3, -3}, {-3, 3}});
        } else if (button == CTitleBar::MINIMIZE)
            line(cairo, {{-4, 3}, {4, 3}});
        else {
            cairo_rectangle(cairo, -2, -2, 4, 4);
            cairo_stroke(cairo);
        }
    }
}

CTitleBar::CTitleBar(PHLWINDOW window) : IHyprWindowDecoration(window), m_window(window) {
    ;
}

CTitleBar::~CTitleBar() {
    std::erase_if(bars, [this](const auto& bar) { return !bar || bar.get() == this; });
}

PHLWINDOW CTitleBar::window() {
    return m_window.lock();
}

SDecorationPositioningInfo CTitleBar::getPositioningInfo() {
    SDecorationPositioningInfo info;
    info.policy         = m_shown ? DECORATION_POSITION_STICKY : DECORATION_POSITION_ABSOLUTE;
    info.edges          = DECORATION_EDGE_TOP;
    info.priority       = 10005; // inside the border
    info.reserved       = true;
    info.desiredExtents = {.topLeft = Vector2D{0., m_shown ? HEIGHT : 0.}, .bottomRight = Vector2D{0., 0.}};
    return info;
}

void CTitleBar::onPositioningReply(const SDecorationPositioningReply& reply) {
    m_assigned = reply.assignedGeometry;
}

eDecorationType CTitleBar::getDecorationType() {
    return DECORATION_CUSTOM;
}

eDecorationLayer CTitleBar::getDecorationLayer() {
    return DECORATION_LAYER_UNDER;
}

uint64_t CTitleBar::getDecorationFlags() {
    return DECORATION_ALLOWS_MOUSE_INPUT | DECORATION_PART_OF_MAIN_WINDOW;
}

std::string CTitleBar::getDisplayName() {
    return "Desktop title bar";
}

void CTitleBar::updateWindow(PHLWINDOW) {
    damageEntire();
}

void CTitleBar::damageEntire() {
    g_pHyprRenderer->damageBox(box());
}

void CTitleBar::refresh() {
    m_textures = {};
    damageEntire();
}

void CTitleBar::update() {
    const auto WINDOW = m_window.lock();
    if (!WINDOW)
        return;
    // X11 applications drag with an empty window that has neither class nor title.
    const auto META   = WINDOW->backend().metadata();
    const bool HELPER = WINDOW->backend().isX11() && META.appID.empty() && META.title.empty();
    const bool SHOWN  = WINDOW->isFloating() && !HELPER && !Fullscreen::controller()->isFullscreen(WINDOW, Fullscreen::FSMODE_FULLSCREEN) &&
        TitleBar::owner(WINDOW) == TitleBar::DESKTOP;
    if (SHOWN == m_shown)
        return;
    damageEntire();
    m_shown = SHOWN;
    m_held = m_dragging = false;
    m_hovered = m_pressed = NONE;
    g_pDecorationPositioner->repositionDeco(this);
}

CBox CTitleBar::box() {
    const auto WINDOW = m_window.lock();
    if (!m_shown || !validMapped(WINDOW))
        return {};
    CBox       box       = m_assigned;
    const auto WORKSPACE = WINDOW->m_workspace;
    box.translate(g_pDecorationPositioner->getEdgeDefinedPoint(DECORATION_EDGE_TOP, WINDOW));
    return box.translate(WORKSPACE && !(WINDOW->m_state & Desktop::View::WINDOW_STATE_PINNED) ? WORKSPACE->m_renderOffset->value() : Vector2D());
}

void CTitleBar::draw(Render::CRenderContext& ctx, PHLMONITOR, const float& a, const Render::SWindowRenderPresentation&) {
    const auto WINDOW = m_window.lock();
    if (m_shown && validMapped(WINDOW) && WINDOW->m_ruleApplicator->decorate().valueOrDefault())
        Render::IHyprRenderer::addPassElement(ctx, makeUnique<CTitleBarPass>(this, a));
}

std::vector<UP<IPassElement>> CTitleBarPass::draw(Render::CRenderContext& ctx) {
    m_bar->render(ctx, ctx.m_data.pMonitor.lock(), m_alpha);
    return {};
}

std::optional<CBox> CTitleBarPass::boundingBox(Render::CRenderContext& ctx) {
    // A little larger, or what is under the rounded corners counts as covered.
    return m_bar->box().translate(-ctx.m_data.pMonitor->m_position).expand(10);
}

void CTitleBar::drawTextures(PHLMONITOR monitor, bool active) {
    const float  SCALE  = monitor->m_scale;
    const auto   TEXT   = colour(g_options.text);
    const auto   WINDOW = m_window.lock();
    const float  FADE   = active ? 1.F : INACTIVE;
    const double WIDTH  = box().w;

    // Centred in the window, so it leaves as much room on the left as the buttons take on the right.
    const int   ROOM  = std::max(0., (WIDTH - 2 * (EDGE + 2 * DISTANCE + BUTTON)) * SCALE);
    const auto  TITLE = WINDOW->backend().metadata().title;
    const auto  FONT  = g_options.font->value();
    const int   SIZE  = std::round(g_options.fontSize->value() * POINT * SCALE);
    const auto  TITLE_KEY = std::format("{}|{}|{}|{}|{}", TITLE, ROOM, SIZE, active, TEXT.getAsHex());
    if (TITLE_KEY != m_textures.titleKey) {
        auto color = TEXT;
        color.a *= FADE;
        m_textures.titleKey = TITLE_KEY;
        m_textures.title    = TITLE.empty() || ROOM < 1 ? nullptr : g_pHyprRenderer->renderText(TITLE, color, SIZE, false, FONT, ROOM, TITLE_WEIGHT);
    }

    const auto BUTTONS_KEY = std::format("{}|{}|{}|{}|{}", SCALE, active, static_cast<int>(m_hovered), static_cast<int>(m_pressed), TEXT.getAsHex());
    if (BUTTONS_KEY == m_textures.buttonsKey && m_textures.buttons)
        return;
    m_textures.buttonsKey = BUTTONS_KEY;
    const double STRIP    = 2 * DISTANCE + BUTTON;
    auto*        surface  = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, std::ceil(STRIP * SCALE), std::ceil(BUTTON * SCALE));
    auto*        cairo    = cairo_create(surface);
    cairo_scale(cairo, SCALE, SCALE);
    for (const auto button : {CLOSE, MAXIMIZE, MINIMIZE}) {
        cairo_save(cairo);
        cairo_translate(cairo, STRIP - BUTTON / 2 - button * DISTANCE, BUTTON / 2);
        const int STATE = m_hovered != button ? 0 : m_pressed == button ? 2 : 1;
        cairo_set_source_rgba(cairo, TEXT.r, TEXT.g, TEXT.b, BACKGROUNDS[STATE] * FADE);
        cairo_arc(cairo, 0, 0, BUTTON / 2, 0, 2 * M_PI);
        cairo_fill(cairo);
        cairo_push_group(cairo);
        drawSymbol(cairo, button, SCALE);
        auto* symbol = cairo_pop_group(cairo);
        cairo_set_source_rgba(cairo, TEXT.r, TEXT.g, TEXT.b, TEXT.a * FADE);
        cairo_mask(cairo, symbol);
        cairo_pattern_destroy(symbol);
        cairo_restore(cairo);
    }
    cairo_surface_flush(surface);
    m_textures.buttons = g_pHyprRenderer->createTexture(surface);
    cairo_destroy(cairo);
    cairo_surface_destroy(surface);
}

void CTitleBar::render(Render::CRenderContext& ctx, PHLMONITOR monitor, float a) {
    const auto WINDOW = m_window.lock();
    if (!m_shown || !validMapped(WINDOW))
        return;
    auto&        PRESENTATION = WINDOW->presentation();
    const double SCALE        = monitor->m_scale;
    const auto   OFFSET       = PRESENTATION.floatingOffset() - monitor->m_position;
    const double ROUNDING     = PRESENTATION.rounding();
    const bool   ACTIVE       = isActive(WINDOW);
    const int    ROUND        = ROUNDING > 0 ? std::max(0., ROUNDING * SCALE - 2) : 0;

    CBox         bar = box();
    if (bar.w < 1 || bar.h < 1)
        return;
    bar.translate(OFFSET).scale(SCALE).round();
    // Taller than the bar: its lower corners are round too, and go behind the window.
    CBox background = bar;
    background.h += std::round(ROUNDING * 3 * SCALE);
    g_pHyprOpenGL->scissor(ctx, background);

    if (ROUND > 0) {
        // Not under the window, which can be translucent.
        CBox content = {WINDOW->position(Desktop::View::IGeometric::GEOMETRIC_CURRENT), WINDOW->size(Desktop::View::IGeometric::GEOMETRIC_CURRENT)};
        const auto WORKSPACE = WINDOW->m_workspace;
        content.translate(WORKSPACE && !(WINDOW->m_state & Desktop::View::WINDOW_STATE_PINNED) ? WORKSPACE->m_renderOffset->value() : Vector2D());
        content.translate(OFFSET).expand(-1).scale(SCALE).round();
        if (content.w < 1 || content.h < 1)
            return;
        glStencilMask(0xFF);
        glClearStencil(0);
        glClear(GL_STENCIL_BUFFER_BIT);
        g_pHyprOpenGL->setCapStatus(GL_STENCIL_TEST, true);
        glStencilFunc(GL_ALWAYS, 1, -1);
        glStencilOp(GL_KEEP, GL_KEEP, GL_REPLACE);
        glColorMask(GL_FALSE, GL_FALSE, GL_FALSE, GL_FALSE);
        g_pHyprOpenGL->renderRect(ctx, content, CHyprColor(0, 0, 0, 0), CHyprOpenGLImpl::SRectRenderData{.round = ROUND, .roundingPower = PRESENTATION.roundingPower()});
        glColorMask(GL_TRUE, GL_TRUE, GL_TRUE, GL_TRUE);
        glStencilFunc(GL_NOTEQUAL, 1, -1);
        glStencilOp(GL_KEEP, GL_KEEP, GL_REPLACE);
    }

    auto color = colour(ACTIVE ? g_options.bar : g_options.barInactive);
    color.a *= a;
    g_pHyprOpenGL->renderRect(ctx, background, color, CHyprOpenGLImpl::SRectRenderData{.round = ROUND, .roundingPower = PRESENTATION.roundingPower()});

    if (ROUND > 0) {
        glClearStencil(0);
        glClear(GL_STENCIL_BUFFER_BIT);
        g_pHyprOpenGL->setCapStatus(GL_STENCIL_TEST, false);
        glStencilMask(-1);
        glStencilFunc(GL_ALWAYS, 1, 0xFF);
    }

    drawTextures(monitor, ACTIVE);
    g_pHyprOpenGL->scissor(ctx, bar);
    if (m_textures.title) {
        const auto SIZE = m_textures.title->m_size;
        CBox       at   = {bar.x + (bar.w - SIZE.x) / 2, bar.y + (bar.h - SIZE.y) / 2, SIZE.x, SIZE.y};
        g_pHyprOpenGL->renderTexture(ctx, m_textures.title, at.round(), {.a = a});
    }
    if (m_textures.buttons) {
        const auto SIZE = m_textures.buttons->m_size;
        CBox       at   = {bar.x + bar.w - (EDGE - BUTTON / 2) * SCALE - SIZE.x, bar.y + (bar.h - SIZE.y) / 2, SIZE.x, SIZE.y};
        g_pHyprOpenGL->renderTexture(ctx, m_textures.buttons, at.round(), {.a = a});
    }
    g_pHyprOpenGL->scissor(ctx, nullptr);
}

// Whether the pointer or a finger there is on this window, with nothing over it.
bool CTitleBar::reaches(const Vector2D& at) {
    const auto WINDOW = m_window.lock();
    if (!m_shown || !validMapped(WINDOW) || !WINDOW->m_workspace || !WINDOW->m_workspace->visible())
        return false;
    if (g_pSeatManager->m_seatGrab && !g_pSeatManager->m_seatGrab->accepts(WINDOW->wlSurface()->resource()))
        return false;
    Desktop::CViewHitTester hitTester{*Desktop::viewState()};
    const auto              FOUND = hitTester.windowAt(at, Desktop::View::RESERVED_EXTENTS | Desktop::View::INPUT_EXTENTS | Desktop::View::ALLOW_FLOATING);
    if (FOUND != WINDOW && (FOUND || !isActive(WINDOW)))
        return false;
    const auto MONITOR = WINDOW->m_monitor.lock();
    if (!MONITOR)
        return false;
    for (const auto layer : {ZWLR_LAYER_SHELL_V1_LAYER_TOP, ZWLR_LAYER_SHELL_V1_LAYER_OVERLAY}) {
        PHLLS    surface = nullptr;
        Vector2D local;
        hitTester.layerSurfaceAt(at, &MONITOR->m_layerSurfaceLayers[layer], &local, &surface);
        if (surface)
            return false;
    }
    return !WINDOW->hasPopupAt(at);
}

CTitleBar::eButton CTitleBar::buttonAt(const Vector2D& local) {
    const auto BOX = box();
    if (local.y < 0 || local.y >= BOX.h)
        return NONE;
    for (const auto button : {CLOSE, MAXIMIZE, MINIMIZE}) {
        // As wide as the distance between two: GTK's take a press between the circles too.
        if (std::abs(local.x - (BOX.w - EDGE - button * DISTANCE)) <= DISTANCE / 2)
            return button;
    }
    return NONE;
}

// Hyprland measures the band that resizes a window from its content: above the bar it is here.
bool CTitleBar::resizeFromTop(const Vector2D& local) {
    static const auto RESIZE = CConfigValue<Config::INTEGER>("general:resize_on_border");
    static const auto EXTEND = CConfigValue<Config::INTEGER>("general:extend_border_grab_area");
    const auto        WINDOW = m_window.lock();
    const double      BAND   = WINDOW->presentation().borderSize() + *EXTEND;
    if (!*RESIZE || Fullscreen::controller()->isFullscreen(WINDOW) || local.y >= 0 || local.y < -BAND || local.x < -BAND || local.x >= box().w + BAND)
        return false;
    g_layoutManager->beginDragTarget(WINDOW->layoutTarget(), MBIND_RESIZE);
    m_dragging = true;
    return true;
}

bool CTitleBar::press(const Vector2D& at) {
    const auto WINDOW = m_window.lock();
    const auto BOX    = box();
    const auto LOCAL  = at - BOX.pos();
    const bool INSIDE = VECINRECT(LOCAL, 0, 0, BOX.w, BOX.h);
    if (!INSIDE && (m_finger || !resizeFromTop(LOCAL)))
        return false;

    if (!isActive(WINDOW))
        Desktop::focusState()->fullWindowFocus(WINDOW, Desktop::FOCUS_REASON_CLICK);
    Desktop::windowState()->raise(WINDOW);
    m_held      = true;
    m_pressedAt = at;
    if (!INSIDE)
        return true;

    m_pressed = m_hovered = buttonAt(LOCAL);
    if (m_pressed == NONE) {
        const auto NOW = Time::steadyNow();
        if (NOW - m_lastPress < std::chrono::milliseconds(400)) {
            m_lastPress = NOW - std::chrono::seconds(1);
            m_held      = true;
            TitleBar::toggleMaximize(WINDOW);
        } else
            m_lastPress = NOW;
    }
    damageEntire();
    return true;
}

bool CTitleBar::release(const Vector2D& at) {
    if (!m_held)
        return false;
    const auto WINDOW  = m_window.lock();
    const auto PRESSED = m_pressed;
    const bool OVER    = PRESSED != NONE && buttonAt(at - box().pos()) == PRESSED;
    if (m_dragging)
        g_layoutManager->endDragTarget();
    m_held = m_dragging = false;
    m_pressed           = NONE;
    m_hovered           = m_finger ? NONE : m_hovered;
    m_finger.reset();
    damageEntire();
    if (!OVER || !WINDOW)
        return true;
    if (PRESSED == MAXIMIZE)
        TitleBar::toggleMaximize(WINDOW);
    else {
        // Later: either can take the window, and this bar, away.
        g_pEventLoopManager->doLater([ref = m_window, PRESSED] {
            const auto window = ref.lock();
            if (window && PRESSED == CLOSE)
                (void)Config::Actions::closeWindow(window);
            else if (window)
                TitleBar::requestMinimize(window);
        });
    }
    return true;
}

void CTitleBar::drag() {
    const auto WINDOW = m_window.lock();
    if (!m_held || m_dragging || m_pressed != NONE || !WINDOW || Fullscreen::controller()->isFullscreen(WINDOW))
        return;
    g_layoutManager->beginDragTarget(WINDOW->layoutTarget(), MBIND_MOVE);
    m_dragging = true;
}

void CTitleBar::onButton(Event::SCallbackInfo& info, const IPointer::SButtonEvent& event) {
    const auto AT = g_pInputManager->getMouseCoordsInternal();
    if (event.state != WL_POINTER_BUTTON_STATE_PRESSED) {
        if (!m_finger && release(AT))
            info.cancelled = true;
        return;
    }
    if (info.cancelled || !reaches(AT))
        return;
    const auto BOX = box();
    // Only the left button acts; the others do not reach the application either.
    if (event.button != 272 /* BTN_LEFT */) {
        info.cancelled = VECINRECT(AT - BOX.pos(), 0, 0, BOX.w, BOX.h);
        return;
    }
    if (press(AT))
        info.cancelled = true;
}

void CTitleBar::onMove() {
    if (!m_shown || m_finger)
        return;
    const auto AT = g_pInputManager->getMouseCoordsInternal();
    if (m_held && AT.distance(m_pressedAt) > DRAG_AFTER)
        drag();
    const auto BOX   = box();
    const auto LOCAL = AT - BOX.pos();
    auto       over  = VECINRECT(LOCAL, 0, 0, BOX.w, BOX.h) ? buttonAt(LOCAL) : NONE;
    if (over != NONE && !m_held && !reaches(AT))
        over = NONE;
    if (over == m_hovered)
        return;
    m_hovered = over;
    damageEntire();
}

Vector2D CTitleBar::touchPosition(const SP<ITouch>& device, const Vector2D& at) {
    auto monitor = Desktop::focusState()->monitor();
    for (const auto& candidate : State::monitorState()->monitors()) {
        if (device && !device->m_boundOutput.empty() && candidate->m_name == device->m_boundOutput)
            monitor = candidate;
    }
    return monitor ? monitor->m_position + at * monitor->m_size : at;
}

void CTitleBar::onTouchDown(Event::SCallbackInfo& info, const ITouch::SDownEvent& event) {
    const auto AT = touchPosition(event.device, event.pos);
    if (info.cancelled || event.touchID != 0 || m_held || !reaches(AT))
        return;
    m_finger = event.touchID;
    if (press(AT))
        info.cancelled = true;
    else
        m_finger.reset();
}

void CTitleBar::onTouchMove(Event::SCallbackInfo& info, const ITouch::SMotionEvent& event) {
    if (!m_finger || *m_finger != event.touchID)
        return;
    const auto AT = touchPosition(nullptr, event.pos);
    // Hyprland drags with the pointer, which a finger does not move.
    if (!m_dragging && AT.distance(m_pressedAt) > 2 * DRAG_AFTER) {
        Pointer::pointerController()->warpTo(m_pressedAt);
        drag();
    }
    if (m_dragging) {
        Pointer::pointerController()->warpTo(AT);
        g_pInputManager->simulateMouseMovement();
    }
}

void CTitleBar::onTouchUp(Event::SCallbackInfo& info, const ITouch::SUpEvent& event) {
    if (!m_finger || *m_finger != event.touchID)
        return;
    if (release(m_pressedAt))
        info.cancelled = true;
}

void CTitleBar::letGo() {
    if (!m_finger)
        return;
    m_finger.reset();
    m_held    = false;
    m_pressed = NONE;
    if (std::exchange(m_dragging, false) && g_layoutManager->dragController()->target())
        g_layoutManager->endDragTarget();
    damageEntire();
}

namespace {
    void add(PHLWINDOW window) {
        for (const auto& bar : bars) {
            if (bar && bar->window() == window) {
                bar->update();
                return;
            }
        }
        auto bar = makeShared<CTitleBar>(window);
        bars.emplace_back(bar);
        bar->update();
        HyprlandAPI::addWindowDecoration(PHANDLE, window, std::move(bar));
    }

    template <typename F>
    void each(F&& function) {
        // A copy: a press can close a window.
        for (const auto& bar : std::vector(bars)) {
            if (const auto held = bar.lock())
                function(*held);
        }
    }
}

void TitleBars::init() {
    auto& events = Event::bus()->m_events;
    listeners.push_back(events.window.open.listen([](PHLWINDOW window) { add(window); }));
    for (auto* signal : {&events.window.floating, &events.window.updateRules, &events.window.fullscreen})
        listeners.push_back(signal->listen([](PHLWINDOW window) {
            each([&](CTitleBar& bar) {
                if (bar.window() == window)
                    bar.update();
            });
        }));
    listeners.push_back(events.window.title.listen([](PHLWINDOW window) {
        each([&](CTitleBar& bar) {
            if (bar.window() == window)
                bar.damageEntire();
        });
    }));
    listeners.push_back(events.window.active.listen([](PHLWINDOW, Desktop::eFocusReason) { each([](CTitleBar& bar) { bar.damageEntire(); }); }));
    listeners.push_back(events.config.reloaded.listen([] { each([](CTitleBar& bar) { bar.refresh(); }); }));
    listeners.push_back(events.input.mouse.button.listen([](IPointer::SButtonEvent event, Event::SCallbackInfo& info) { each([&](CTitleBar& bar) { bar.onButton(info, event); }); }));
    listeners.push_back(events.input.mouse.move.listen([](Vector2D, Event::SCallbackInfo&) { each([](CTitleBar& bar) { bar.onMove(); }); }));
    listeners.push_back(events.input.touch.down.listen([](ITouch::SDownEvent event, Event::SCallbackInfo& info) { each([&](CTitleBar& bar) { bar.onTouchDown(info, event); }); }));
    listeners.push_back(events.input.touch.motion.listen([](ITouch::SMotionEvent event, Event::SCallbackInfo& info) { each([&](CTitleBar& bar) { bar.onTouchMove(info, event); }); }));
    listeners.push_back(events.input.touch.up.listen([](ITouch::SUpEvent event, Event::SCallbackInfo& info) { each([&](CTitleBar& bar) { bar.onTouchUp(info, event); }); }));
    for (const auto& window : Desktop::windowState()->windows()) {
        if (!window->isHidden() && validMapped(window))
            add(window);
    }
}

bool TitleBars::held() {
    return std::ranges::any_of(bars, [](const auto& bar) { return bar && bar->touched(); });
}

void TitleBars::letGo() {
    each([](CTitleBar& bar) { bar.letGo(); });
}

void TitleBars::exit() {
    listeners.clear();
    g_pHyprRenderer->context().m_pass.removeAllOfType("CTitleBarPass");
}

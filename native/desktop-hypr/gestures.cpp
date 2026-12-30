// Holding the touches back and one finger as the pointer come from hyprgrass (horriblename/hyprgrass, BSD-3-Clause:
// LICENSE), as this desktop had patched it.
#include <algorithm>
#include <any>
#include <format>
#include <linux/input-event-codes.h>
#include <sstream>

#include "gestures.hpp"

// First, before another header brings them.
#define private public
#include <hyprland/src/managers/SeatManager.hpp>
#include <hyprland/src/managers/input/InputManager.hpp>
#include <hyprland/src/managers/input/UnifiedWorkspaceSwipeGesture.hpp>
#undef private
#include <hyprland/src/config/ConfigValue.hpp>
#include <hyprland/src/config/lua/ConfigManager.hpp>
#include <hyprland/src/config/shared/actions/ConfigActions.hpp>
#include <hyprland/src/desktop/state/FocusState.hpp>
#include <hyprland/src/desktop/state/ViewHitTester.hpp>
#include <hyprland/src/desktop/state/ViewState.hpp>
#include <hyprland/src/desktop/view/LayerSurface.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/desktop/view/window/WindowPresentation.hpp>
#include <hyprland/src/devices/ITouch.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/ipc/s2/S2.hpp>
#include <hyprland/src/layout/LayoutManager.hpp>
#include <hyprland/src/managers/SessionLockManager.hpp>
#include <hyprland/src/managers/eventLoop/EventLoopManager.hpp>
#include <hyprland/src/managers/eventLoop/EventLoopTimer.hpp>
#include <hyprland/src/managers/fullscreen/FullscreenController.hpp>
#include <hyprland/src/pointer/PointerController.hpp>
#include <hyprland/src/protocols/LayerShell.hpp>
#include <hyprland/src/protocols/ShortcutsInhibit.hpp>
#include <hyprland/src/protocols/core/Seat.hpp>
#include <hyprland/src/state/MonitorState.hpp>
#include <hyprland/src/state/workspace/Resolver.hpp>

#include "bar.hpp"
#include "globals.hpp"
#include "touch.hpp"

using namespace Touch;

namespace {
    // The part of the height of the screen that opens the overview, and the same on the touchpad, in its units (the
    // workspaces take workspace_swipe_distance, 300, on a pad that is wider than tall).
    constexpr double OVERVIEW_SCREEN   = 0.4;
    constexpr double OVERVIEW_TOUCHPAD = 220;
    // One finger from the bottom has the dock, and from this part of the height of the screen on the overview.
    constexpr double DOCK_SCREEN = 0.2;
    // From the top it has the Control Center in this last part of the width, the notifications in the rest.
    constexpr double CONTROLS_SCREEN = 2. / 3;
    // Over a fullscreen window the first swipe only announces itself, and the next one within this time counts.
    constexpr uint32_t AGAIN = 3000;
    // A touchpad gesture has a direction after this much, as for Hyprland.
    constexpr double TOUCHPAD_SWIPE = 5;

    constexpr const char* OVERVIEW_EVENT = "desktop-overview";

    bool             locked() {
        return g_pSessionLockManager->isSessionLocked();
    }

    // What the configuration does with a gesture that is only recognised: desktop_gesture(NAME, FINGERS) in input.lua.
    void call(const std::string& name, int fingers) {
        const auto LUA = dynamicPointerCast<Config::Lua::CConfigManager>(WP<Config::IConfigManager>(Config::mgr()));
        if (!LUA)
            return;
        if (const auto ERROR = LUA->eval(std::format("if desktop_gesture then desktop_gesture(\"{}\", {}) end", name, fingers)); ERROR && ERROR->starts_with("error"))
            LOG(Log::ERR, "[desktop-hypr] gesture {}: {}", name, *ERROR);
    }

    bool overviewShown() {
        for (const auto& monitor : State::monitorState()->monitors()) {
            for (const auto& level : monitor->m_layerSurfaceLayers) {
                for (const auto& layer : level) {
                    if (layer && layer->mapped() && layer->m_namespace == "desktop-overview")
                        return true;
                }
            }
        }
        return false;
    }

    void tellShell(const std::string& what) {
        IPC::Socket2::sock()->postEvent({.event = "custom", .data = what});
    }

    // Something of the shell that follows the fingers. The overview (services/Overview.qml): 1 is all the way, up opens
    // it. What comes from an edge (services/EdgeSwipes.qml): pixels from there.
    class CFollowed {
      public:
        void begin(const std::string& what, const std::string& verb = "follow", double at = 0) {
            m_what = what;
            m_by   = at;
            m_wait = 0;
            send(at, verb);
        }
        // The fingers of the screen come one by one: one message for all of them.
        void move(double by, uint32_t time) {
            m_by = by;
            if (time - m_wait < 4 || by == m_sent)
                return;
            m_wait = time;
            send(by);
        }
        void end(double speed) {
            if (m_by != m_sent)
                send(m_by);
            tellShell(std::format("{} release {:.3f}", m_what, speed));
            m_by = 0;
        }

      private:
        std::string m_what;
        double      m_by = 0, m_sent = 0;
        uint32_t    m_wait = 0;

        void        send(double by, const std::string& verb = "follow") {
            m_sent = by;
            tellShell(std::format("{} {} {:.4f}", m_what, verb, by));
        }
    };

    // The workspaces, with what Hyprland has for the touchpad, but as wide as the screen: they stay under the fingers.
    class CWorkspaces {
      public:
        bool begin(PHLMONITOR monitor) {
            static auto GAP = CConfigValue<Config::INTEGER>("general:gaps_workspaces");
            m_width         = monitor->m_size.x + *GAP;
            return g_pUnifiedWorkspaceSwipe->begin(monitor);
        }
        void move(double by) {
            m_part = std::clamp(-by / m_width, -1., 1.);
            g_pUnifiedWorkspaceSwipe->update(m_part * distance());
        }
        void end(double speed, bool cancelled) {
            auto& swipe = *g_pUnifiedWorkspaceSwipe;
            if (!swipe.isGestureInProgress())
                return;
            // Hyprland decides by the distance and the average speed; here it is where the fingers were going. It goes on
            // or back by the distance it reads, from where the workspaces are.
            const double PART = swipe.m_delta / distance();
            const bool   GOES = !cancelled && goesOn(PART, -speed / m_width);
            if (std::abs(swipe.m_delta) >= 2) {
                swipe.m_delta    = std::copysign(GOES ? distance() : 2., swipe.m_delta);
                swipe.m_avgSpeed = 0;
            }
            swipe.end();
        }

      private:
        double        m_width = 1, m_part = 0;

        static double distance() {
            static auto DISTANCE = CConfigValue<Config::INTEGER>("gestures:workspace_swipe_distance");
            return std::max<double>(*DISTANCE, 1);
        }
    };

    // One finger is the pointer for an application that knows no touch, such as Kitty: a tap clicks, a drag scrolls.
    class CPointer {
      public:
        void begin(const Vector2D& at) {
            m_active    = true;
            m_scrolling = false;
            m_anchor    = at;
            Pointer::pointerController()->warpTo(at);
            g_pInputManager->refocus();
        }
        void move(const Vector2D& to, uint32_t time) {
            if (!m_active)
                return;
            if (!m_scrolling) {
                // From here on, so that the content does not jump.
                if (to.distance(m_anchor) >= SLOP) {
                    m_scrolling = true;
                    m_anchor    = to;
                }
                return;
            }
            // 0 would be a stop, and a drag can go sideways alone.
            if (to.y == m_anchor.y)
                return;
            scroll(m_anchor.y - to.y, time);
            m_anchor = to;
        }
        void end(uint32_t time, bool click) {
            if (!m_active)
                return;
            if (m_scrolling)
                scroll(0, time);
            else if (click) {
                for (const auto STATE : {WL_POINTER_BUTTON_STATE_PRESSED, WL_POINTER_BUTTON_STATE_RELEASED}) {
                    g_pSeatManager->sendPointerButton(time, BTN_LEFT, STATE);
                    g_pSeatManager->sendPointerFrame();
                }
            }
            m_active = false;
        }

      private:
        bool     m_active = false, m_scrolling = false;
        Vector2D m_anchor;

        void     scroll(double by, uint32_t time) {
            g_pSeatManager->sendPointerAxis(time, WL_POINTER_AXIS_VERTICAL_SCROLL, by, 0, 0, WL_POINTER_AXIS_SOURCE_FINGER, WL_POINTER_AXIS_RELATIVE_DIRECTION_IDENTICAL);
            g_pSeatManager->sendPointerFrame();
        }
    };

    class CTouchscreen : public IHost {
      public:
        CTouchscreen() {
            m_timer = makeShared<CEventLoopTimer>(std::nullopt, [this](SP<CEventLoopTimer>, void*) { m_fingers.tick(m_wakeAt); }, nullptr);
            g_pEventLoopManager->addTimer(m_timer);
        }
        ~CTouchscreen() {
            m_fingers.forget();
            g_pEventLoopManager->removeTimer(m_timer);
        }

        void onDown(const ITouch::SDownEvent& event, Event::SCallbackInfo& info) {
            if (m_replaying || info.cancelled || !event.device)
                return;
            if (passes())
                return;
            const bool FIRST = m_fingers.idle();
            if (FIRST) {
                m_monitor = State::monitorState()->query().name(event.device->m_boundOutput).run();
                if (event.device->m_boundOutput.empty() || !m_monitor)
                    m_monitor = Desktop::focusState()->monitor();
                m_delivered = 0;
            }
            if (!m_monitor)
                return;
            watch(event.device);
            const auto AT       = global(event.pos);
            const bool OF_SHELL = shellAt(AT);
            m_time              = event.timeMs;
            m_held.push_back(event);
            if (FIRST) {
                if (!OF_SHELL && ignoresTouch(AT))
                    m_pointer.begin(AT);
            } else
                m_pointer.end(event.timeMs, false);
            info.cancelled = m_fingers.down(event.touchID, {AT.x, AT.y}, event.timeMs, !OF_SHELL, FIRST ? edgeAt(AT) : NO_EDGE);
            if (!info.cancelled) {
                m_held.clear();
                ++m_delivered;
            }
        }
        void onMove(const ITouch::SMotionEvent& event, Event::SCallbackInfo& info) {
            if (m_replaying || m_fingers.idle() || !m_monitor || passes())
                return;
            const auto AT = global(event.pos);
            m_time        = event.timeMs;
            m_pointer.move(AT, event.timeMs);
            if (m_fingers.move(event.touchID, {AT.x, AT.y}, event.timeMs))
                info.cancelled = true;
        }
        void onUp(const ITouch::SUpEvent& event, Event::SCallbackInfo& info) {
            if (m_replaying || m_fingers.idle())
                return;
            passes();
            m_time = event.timeMs;
            if (m_fingers.up(event.touchID, event.timeMs))
                info.cancelled = true;
            else if (m_delivered > 0)
                --m_delivered;
            m_pointer.end(event.timeMs, !info.cancelled);
        }

        void deliver() override {
            m_replaying = true;
            for (const auto& touch : std::exchange(m_held, {})) {
                g_pInputManager->onTouchDown(touch);
                ++m_delivered;
            }
            g_pSeatManager->sendTouchFrame();
            m_replaying = false;
        }
        void claim() override {
            m_held.clear();
            m_pointer.end(m_time, false);
            TitleBars::letGo();
            if (m_delivered == 0)
                return;
            g_pSeatManager->sendTouchCancel();
            // Their ups will not come through: the seat would count them as down for ever.
            auto& locks = g_pSeatManager->m_touchLocks;
            locks       = std::max<int>(0, locks - m_delivered);
            m_delivered = 0;
            if (locks == 0)
                g_pSeatManager->m_events.touchFocusChange.emit();
        }

        bool begin(const SStart& start) override {
            m_doing  = NOTHING;
            m_from   = 0;
            m_center = {start.center.x, start.center.y};
            if (locked() || !m_monitor)
                return false;
            switch (start.gesture) {
                case SWIPE_X:
                    m_doing = WORKSPACES;
                    return m_workspaces.begin(m_monitor.lock());
                case SWIPE_Y:
                    if (start.travel.y < 0 || overviewShown()) {
                        m_doing = OVERVIEW;
                        m_followed.begin(OVERVIEW_EVENT);
                    } else
                        call("down", start.fingers);
                    return true;
                case PINCH_IN: call("together", start.fingers); return true;
                case PINCH_OUT: call("apart", start.fingers); return true;
                case HELD: return hold(start.fingers);
                case FROM_TOP:
                case FROM_BOTTOM: return comeIn(start.gesture == FROM_TOP ? TOP : BOTTOM);
            }
            return false;
        }
        void move(const SPoint& travel, uint32_t time) override {
            switch (m_doing) {
                case WORKSPACES: m_workspaces.move(travel.x); break;
                case OVERVIEW: m_followed.move((m_from - travel.y) / height(), time); break;
                case PANEL: m_followed.move(m_inside + travel.y, time); break;
                case DOCK:
                    m_followed.move(m_inside - travel.y, time);
                    if (m_monitor && m_inside - travel.y > m_monitor->m_size.y * DOCK_SCREEN) {
                        tellShell(std::format("desktop-edge dock {} leave", m_monitor->m_name));
                        m_doing = OVERVIEW;
                        m_from  = travel.y;
                        m_followed.begin(OVERVIEW_EVENT);
                    }
                    break;
                case WINDOW:
                case BORDER: point(m_center + Vector2D{travel.x, travel.y}); break;
                case NOTHING: break;
            }
        }
        void end(const SPoint& speed, bool cancelled) override {
            switch (std::exchange(m_doing, NOTHING)) {
                case WORKSPACES: m_workspaces.end(speed.x, cancelled); break;
                case OVERVIEW: m_followed.end(-speed.y / height()); break;
                case PANEL: m_followed.end(speed.y); break;
                case DOCK: m_followed.end(-speed.y); break;
                case BORDER: call("resized", 1); [[fallthrough]];
                case WINDOW:
                    if (g_layoutManager->dragController()->target())
                        g_layoutManager->endDragTarget();
                    break;
                case NOTHING: break;
            }
        }
        void wake(std::optional<uint32_t> at, uint32_t now) override {
            m_wakeAt = at.value_or(0);
            m_timer->updateTimeout(at ? std::optional<Time::steady_dur>{std::chrono::milliseconds(std::max<int32_t>(1, *at - now))} : std::nullopt);
        }

      private:
        enum eDoing : uint8_t {
            NOTHING,
            WORKSPACES,
            OVERVIEW,
            DOCK,   // from the bottom, until it is the overview
            PANEL,  // from the top
            WINDOW, // dragged by two fingers
            BORDER, // of a window, resized
        };

        CRecognizer                     m_fingers{*this};
        CFollowed                       m_followed;
        CWorkspaces                     m_workspaces;
        CPointer                        m_pointer;
        eDoing                          m_doing = NOTHING;
        PHLMONITORREF                   m_monitor;
        Vector2D                        m_center;
        // How far from its edge the finger was when it was recognised, and where the overview took over from the dock.
        double                          m_inside = 0, m_from = 0;
        // The swipe a fullscreen window let pass, and when.
        eEdge                           m_announced   = NO_EDGE;
        uint32_t                        m_announcedAt = 0;
        std::vector<ITouch::SDownEvent> m_held;
        bool                            m_replaying = false;
        // How many the window has.
        int                             m_delivered = 0;
        uint32_t                        m_wakeAt = 0, m_time = 0;
        SP<CEventLoopTimer>             m_timer;
        WP<ITouch>                      m_device;
        std::vector<CHyprSignalListener> m_deviceListeners;

        Vector2D                        global(const Vector2D& at) const { return m_monitor->m_position + at * m_monitor->m_size; }
        double                          height() const { return m_monitor ? m_monitor->m_size.y * OVERVIEW_SCREEN : 1; }

        // The edge a finger here may be coming in from. The keyboard has its keys there, and a password or a screenshot are
        // not left by accident.
        eEdge edgeAt(const Vector2D& at) const {
            const auto MONITOR = m_monitor.lock();
            const auto FROM    = at.y - MONITOR->m_position.y;
            const auto EDGE_OF = FROM < EDGE ? TOP : FROM >= MONITOR->m_size.y - EDGE ? BOTTOM : NO_EDGE;
            if (EDGE_OF == NO_EDGE || !g_options.edgeSwipes->value())
                return NO_EDGE;
            Vector2D local;
            PHLLS    found;
            for (const auto LEVEL : {ZWLR_LAYER_SHELL_V1_LAYER_OVERLAY, ZWLR_LAYER_SHELL_V1_LAYER_TOP}) {
                if (!Desktop::viewState()->hitTest().layerSurfaceAt(at, &MONITOR->m_layerSurfaceLayers[LEVEL], &local, &found) || !found)
                    continue;
                const auto& NAME = found->m_namespace;
                return NAME == "desktop-osk" || NAME == "desktop-capture" || NAME == "desktop-authentication" || NAME == "desktop-bluetooth-auth" ? NO_EDGE : EDGE_OF;
            }
            return EDGE_OF;
        }

        // One finger came in from an edge, and is at m_center.
        bool comeIn(eEdge edge) {
            const bool OVERVIEW_SHOWN = overviewShown();
            if (edge == BOTTOM && OVERVIEW_SHOWN)
                return false;
            const auto& NAME       = m_monitor->m_name;
            const auto  AT         = m_center - m_monitor->m_position;
            const bool  FULLSCREEN = !OVERVIEW_SHOWN && Fullscreen::controller()->hasFullscreen(m_monitor.lock());
            m_inside               = edge == TOP ? AT.y : m_monitor->m_size.y - AT.y;
            if (FULLSCREEN && (std::exchange(m_announced, edge) != edge || m_time - m_announcedAt > AGAIN)) {
                m_announcedAt = m_time;
                tellShell(std::format("desktop-edge {} {} announce", edge == TOP ? "top" : "bottom", NAME));
                return true;
            }
            m_announced = NO_EDGE;
            if (edge == TOP) {
                m_doing = PANEL;
                m_followed.begin(std::format("desktop-edge {} {}", AT.x > m_monitor->m_size.x * CONTROLS_SCREEN ? "controls" : "notifications", NAME), "start", m_inside);
            } else if (FULLSCREEN) {
                // The dock stays under a fullscreen window.
                m_doing = OVERVIEW;
                m_followed.begin(OVERVIEW_EVENT);
            } else {
                m_doing = DOCK;
                m_followed.begin("desktop-edge dock " + NAME, "start", m_inside);
            }
            return true;
        }

        // The lock screen takes every touch as it is, and what was going on ends there.
        bool passes() {
            if (!locked())
                return false;
            if (m_fingers.idle())
                return true;
            m_fingers.abandon();
            return false;
        }

        // Hyprland tells no one of a touch that the screen takes back, nor of a screen that goes away with fingers on it.
        void watch(const SP<ITouch>& device) {
            if (m_device == device)
                return;
            m_device = device;
            m_deviceListeners.clear();
            m_deviceListeners.push_back(device->m_touchEvents.cancel.listen([this](const ITouch::SCancelEvent& event) { m_fingers.cancel(event.touchID, event.timeMs); }));
            m_deviceListeners.push_back(device->m_events.destroy.listen([this] { m_fingers.forget(); }));
        }

        // The panels, the bar, the dock and the keyboard do not wait: quick typing overlaps as a gesture does.
        bool shellAt(const Vector2D& at) const {
            const auto MONITOR = m_monitor.lock();
            const auto HIT     = Desktop::viewState()->hitTest();
            Vector2D   local;
            PHLLS      found;
            if (HIT.layerPopupSurfaceAt(at, MONITOR, &local, &found))
                return true;
            return std::ranges::any_of(std::array{ZWLR_LAYER_SHELL_V1_LAYER_OVERLAY, ZWLR_LAYER_SHELL_V1_LAYER_TOP},
                                       [&](auto layer) { return !!HIT.layerSurfaceAt(at, &MONITOR->m_layerSurfaceLayers[layer], &local, &found); });
        }

        static PHLWINDOW windowAt(const Vector2D& at) {
            return Desktop::viewState()->hitTest().windowAt(at, Desktop::View::RESERVED_EXTENTS | Desktop::View::INPUT_EXTENTS | Desktop::View::ALLOW_FLOATING);
        }

        static bool ignoresTouch(const Vector2D& at) {
            const auto WINDOW  = windowAt(at);
            const auto SURFACE = WINDOW ? WINDOW->wlSurface()->resource() : nullptr;
            const auto SEAT    = SURFACE ? g_pSeatManager->seatResourceForClient(SURFACE->client()) : nullptr;
            // Not its title bar, which takes the finger itself.
            return SEAT && SEAT->m_touches.empty() && WINDOW->getWindowMainSurfaceBox().containsPoint(at);
        }

        void point(const Vector2D& at) {
            Pointer::pointerController()->warpTo(at);
            g_pInputManager->simulateMouseMovement();
        }

        bool hold(int fingers) {
            if (fingers == 1)
                return holdBorder();
            if (fingers == 2) {
                if (!windowAt(m_center) || shellAt(m_center))
                    return false;
                point(m_center);
                // As Super and the mouse: the same action, which reads there whether the button went down.
                Config::Actions::state()->m_passPressed = 1;
                const auto RESULT                       = Config::Actions::mouse("movewindow");
                Config::Actions::state()->m_passPressed = -1;
                if (!RESULT)
                    return false;
                m_doing = WINDOW;
                return true;
            }
            if (fingers == 3) {
                call("hold", fingers);
                return true;
            }
            return false;
        }

        bool holdBorder() {
            static auto BORDER_SIZE = CConfigValue<Config::INTEGER>("general:border_size");
            static auto GRAB        = CConfigValue<Config::INTEGER>("general:extend_border_grab_area");
            const auto  WINDOW      = windowAt(m_center);
            if (!WINDOW || TitleBars::held() || shellAt(m_center) || Fullscreen::controller()->isFullscreen(WINDOW) || g_layoutManager->dragController()->target())
                return false;
            const auto BOX     = WINDOW->getWindowMainSurfaceBox();
            const bool OUTSIDE = !BOX.containsPoint(m_center) || WINDOW->presentation().isInCurvedCorner(m_center.x, m_center.y);
            if (!OUTSIDE || (WINDOW->isFloating() && !BOX.copy().expand(*BORDER_SIZE + *GRAB).containsPoint(m_center)) || WINDOW->hasPopupAt(m_center))
                return false;
            point(m_center);
            g_layoutManager->beginDragTarget(WINDOW->layoutTarget(), MBIND_RESIZE);
            m_doing = BORDER;
            // The windows move apart, to show that it took.
            call("resizing", 1);
            return true;
        }
    };

    // The touchpad: its gestures are in input.lua, but hl.gesture calls a function once. The one that opens the overview,
    // and takes it away, follows the fingers here.
    class CTouchpad {
      public:
        ~CTouchpad() {
            if (m_state == FOLLOWS)
                m_overview.end(0);
        }
        void onBegin(const IPointer::SSwipeBeginEvent& event, const Event::SCallbackInfo& info) {
            m_state  = info.cancelled || locked() || (event.fingers != 3 && event.fingers != 4) ? NOT_OURS : UNDECIDED;
            m_travel = {};
        }
        void onUpdate(const IPointer::SSwipeUpdateEvent& event, Event::SCallbackInfo& info) {
            static auto GRABS = CConfigValue<Config::INTEGER>("binds:disable_keybind_grabbing");
            if (m_state == NOT_OURS || info.cancelled)
                return;
            m_travel = m_travel + SPoint{event.delta.x, event.delta.y};
            if (m_state == UNDECIDED) {
                if (std::max(std::abs(m_travel.x), std::abs(m_travel.y)) < TOUCHPAD_SWIPE)
                    return;
                const bool VERTICAL = std::abs(m_travel.y) >= std::abs(m_travel.x);
                const bool ALONE    = g_pInputManager->getModsFromAllKBs() == Input::ModifierMask{0} && (*GRABS || !PROTO::shortcutsInhibit->isInhibited());
                if (!VERTICAL || !ALONE || (m_travel.y > 0 && !overviewShown())) {
                    m_state = NOT_OURS;
                    return;
                }
                m_state  = FOLLOWS;
                m_travel = {};
                m_speed.clear();
                m_overview.begin(OVERVIEW_EVENT);
            }
            info.cancelled = true;
            m_speed.add(m_travel, event.timeMs);
            m_overview.move(-m_travel.y / OVERVIEW_TOUCHPAD, event.timeMs);
        }
        // Not cancelled: applications were told of the beginning.
        void onEnd(const IPointer::SSwipeEndEvent& event) {
            if (std::exchange(m_state, NOT_OURS) == FOLLOWS)
                m_overview.end(-m_speed.at(event.timeMs).y / OVERVIEW_TOUCHPAD);
        }

      private:
        enum eState : uint8_t {
            NOT_OURS,
            UNDECIDED,
            FOLLOWS,
        };
        eState    m_state = NOT_OURS;
        SPoint    m_travel;
        CSpeed    m_speed;
        CFollowed m_overview;
    };

    // The swipe between the workspaces, of the touchpad and of the touchscreen alike, for the pills of the bar
    // (bar/widgets/WorkspacesWidget.qml): "desktop-workspaces MONITOR FROM TO PART" with each frame of it, PART of the way
    // (to the left below 0), also while the workspaces come to rest once let go, and "desktop-workspaces MONITOR end".
    class CSwipeTeller {
      public:
        ~CSwipeTeller() {
            stop();
        }
        void onFrame(const PHLMONITOR& monitor) {
            const auto&        SWIPE = *g_pUnifiedWorkspaceSwipe;
            const PHLWORKSPACE BEGIN = SWIPE.m_workspaceBegin;
            if (BEGIN && SWIPE.m_monitor == monitor && (m_from != BEGIN || m_monitor != monitor)) {
                stop();
                m_from    = BEGIN;
                m_monitor = monitor;
            }
            if (m_from.expired() || m_monitor != monitor) {
                if (m_monitor == monitor)
                    stop();
                return;
            }
            const auto FROM = m_from.lock();
            const bool HELD = BEGIN == FROM;
            if (HELD)
                m_to = target(FROM, monitor);
            // At rest, or on the way to another one.
            else if (!FROM->m_renderOffset->isBeingAnimated() || (monitor->m_activeWorkspace != FROM && idOf(monitor->m_activeWorkspace) != m_to)) {
                stop();
                return;
            }
            static auto  GAP    = CConfigValue<Config::INTEGER>("general:gaps_workspaces");
            const auto   OFFSET = FROM->m_renderOffset->value();
            const double PART   = std::clamp(OFFSET.y != 0 ? -OFFSET.y / (monitor->m_size.y + *GAP) : -OFFSET.x / (monitor->m_size.x + *GAP), -1., 1.);
            if (idOf(FROM) == 0 || std::abs(PART - m_sent) < 0.0005)
                return;
            m_sent = PART;
            m_told = monitor->m_name;
            tellShell(std::format("desktop-workspaces {} {} {} {:.4f}", m_told, idOf(FROM), m_to, PART));
        }

      private:
        PHLWORKSPACEREF m_from;
        PHLMONITORREF   m_monitor;
        int64_t         m_to   = 0;
        double          m_sent = 0;
        // The monitor whose bar was told, until it is told of the end.
        std::string m_told;

        void        stop() {
            if (!m_told.empty())
                tellShell(std::format("desktop-workspaces {} end", m_told));
            m_told.clear();
            m_from.reset();
            m_monitor.reset();
            m_to   = 0;
            m_sent = 0;
        }

        // 0 for one without a number.
        static int64_t idOf(const PHLWORKSPACE& workspace) {
            const auto ID = workspace ? workspace->numberedID() : std::nullopt;
            return ID ? *ID : 0;
        }

        // Where the swipe is going: the workspace that comes in, or the new one it opens past the last.
        static int64_t target(const PHLWORKSPACE& from, const PHLMONITOR& monitor) {
            for (const auto& participant : g_pUnifiedWorkspaceSwipe->m_participants) {
                if (const auto WORKSPACE = participant.workspace.lock(); WORKSPACE && WORKSPACE != from)
                    return idOf(WORKSPACE);
            }
            if (g_pUnifiedWorkspaceSwipe->m_delta <= 0)
                return 0;
            const auto NEW = State::Workspace::resolver()->getWorkspaceTargetFromString("r+1", monitor);
            const auto ID  = NEW.id ? std::get_if<Workspace::SWorkspaceNumberedID>(&*NEW.id) : nullptr;
            return ID ? ID->value : 0;
        }
    };

    UP<CSwipeTeller>                 swipeTeller;
    UP<CTouchscreen>                 touchscreen;
    UP<CTouchpad>                    touchpad;
    std::vector<CHyprSignalListener> listeners;
}

void Gestures::init() {
    touchscreen  = makeUnique<CTouchscreen>();
    touchpad     = makeUnique<CTouchpad>();
    swipeTeller  = makeUnique<CSwipeTeller>();
    auto& events = Event::bus()->m_events;
    listeners.push_back(events.input.touch.down.listen([](ITouch::SDownEvent event, Event::SCallbackInfo& info) { touchscreen->onDown(event, info); }));
    listeners.push_back(events.input.touch.motion.listen([](ITouch::SMotionEvent event, Event::SCallbackInfo& info) { touchscreen->onMove(event, info); }));
    listeners.push_back(events.input.touch.up.listen([](ITouch::SUpEvent event, Event::SCallbackInfo& info) { touchscreen->onUp(event, info); }));
    listeners.push_back(events.gesture.swipe.begin.listen([](IPointer::SSwipeBeginEvent event, Event::SCallbackInfo& info) { touchpad->onBegin(event, info); }));
    listeners.push_back(events.gesture.swipe.update.listen([](IPointer::SSwipeUpdateEvent event, Event::SCallbackInfo& info) { touchpad->onUpdate(event, info); }));
    listeners.push_back(events.gesture.swipe.end.listen([](IPointer::SSwipeEndEvent event, Event::SCallbackInfo&) { touchpad->onEnd(event); }));
    listeners.push_back(events.render.pre.listen([](PHLMONITOR monitor) { swipeTeller->onFrame(monitor); }));
}

void Gestures::exit() {
    listeners.clear();
    touchscreen.reset();
    touchpad.reset();
    swipeTeller.reset();
}

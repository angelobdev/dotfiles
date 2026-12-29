#pragma once

#include <array>
#include <optional>
#include <string>

#include <hyprland/src/devices/IPointer.hpp>
#include <hyprland/src/devices/ITouch.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/helpers/signal/Signal.hpp>
#include <hyprland/src/helpers/time/Time.hpp>
#include <hyprland/src/render/OpenGL.hpp>
#include <hyprland/src/render/decorations/IHyprWindowDecoration.hpp>
#include <hyprland/src/render/pass/PassElement.hpp>

// The title bar of a floating window that has none of its own, with the measures of a GTK header bar.
class CTitleBar : public IHyprWindowDecoration {
  public:
    CTitleBar(PHLWINDOW window);
    virtual ~CTitleBar();

    virtual SDecorationPositioningInfo getPositioningInfo();
    virtual void                       onPositioningReply(const SDecorationPositioningReply& reply);
    virtual void             draw(Render::CRenderContext& ctx, PHLMONITOR monitor, const float& a, const Render::SWindowRenderPresentation& presentation);
    virtual eDecorationType  getDecorationType();
    virtual void             updateWindow(PHLWINDOW window);
    virtual void             damageEntire();
    virtual eDecorationLayer getDecorationLayer();
    virtual uint64_t         getDecorationFlags();
    virtual std::string      getDisplayName();

    // Shown or hidden, as the window floats or tiles and as its rules say.
    void      update();
    void      refresh();
    PHLWINDOW window();
    CBox      box();
    void      render(Render::CRenderContext& ctx, PHLMONITOR monitor, float a);

    enum eButton : int8_t {
        NONE     = -1,
        CLOSE    = 0,
        MAXIMIZE = 1,
        MINIMIZE = 2,
    };

    void onButton(Event::SCallbackInfo& info, const IPointer::SButtonEvent& event);
    void onMove();
    void onTouchDown(Event::SCallbackInfo& info, const ITouch::SDownEvent& event);
    void onTouchMove(Event::SCallbackInfo& info, const ITouch::SMotionEvent& event);
    void onTouchUp(Event::SCallbackInfo& info, const ITouch::SUpEvent& event);
    // Whether a finger is on it; and the finger became of a gesture.
    bool touched() const { return m_finger.has_value(); }
    void letGo();

  private:
    PHLWINDOWREF           m_window;
    CBox                   m_assigned;
    bool                   m_shown = false;

    eButton                m_hovered = NONE;
    eButton                m_pressed = NONE;
    // A press on the bar is this bar's until its release.
    bool                   m_held     = false;
    bool                   m_dragging = false;
    std::optional<int32_t> m_finger;
    Vector2D               m_pressedAt;
    Time::steady_tp        m_lastPress = Time::steadyNow() - std::chrono::seconds(1);

    struct {
        SP<Render::ITexture> title, buttons;
        std::string          titleKey, buttonsKey;
    } m_textures;

    bool     reaches(const Vector2D& at);
    eButton  buttonAt(const Vector2D& local);
    bool     press(const Vector2D& at);
    bool     release(const Vector2D& at);
    void     drag();
    bool     resizeFromTop(const Vector2D& local);
    void     drawTextures(PHLMONITOR monitor, bool active);
    Vector2D touchPosition(const SP<ITouch>& device, const Vector2D& at);
};

class CTitleBarPass : public IPassElement {
  public:
    CTitleBarPass(CTitleBar* bar, float a) : m_bar(bar), m_alpha(a) {}
    virtual ~CTitleBarPass() = default;

    virtual std::vector<UP<IPassElement>> draw(Render::CRenderContext& ctx) override;
    virtual bool                          needsLiveBlur(Render::CRenderContext&) override { return false; }
    virtual bool                          needsPrecomputeBlur(Render::CRenderContext&) override { return false; }
    virtual std::optional<CBox>           boundingBox(Render::CRenderContext& ctx) override;
    virtual const char*                   passName() override { return "CTitleBarPass"; }
    virtual ePassElementType              type() override { return EK_CUSTOM; }

  private:
    CTitleBar* m_bar;
    float      m_alpha;
};

namespace TitleBars {
    void init();
    void exit();
    bool held();
    void letGo();
}

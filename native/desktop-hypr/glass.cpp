#include <cmath>
#include <unordered_map>

#include <GLES3/gl32.h>

#include <hyprland/src/desktop/view/LayerSurface.hpp>
#include <hyprland/src/desktop/view/WLSurface.hpp>
#include <hyprland/src/protocols/core/Compositor.hpp>
#include <hyprland/src/render/Context.hpp>
#include <hyprland/src/render/GLRenderer.hpp>
#include <hyprland/src/render/OpenGL.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/render/gl/GLFramebuffer.hpp>
#include <hyprland/src/render/gl/blur/Factory.hpp>
#include <hyprland/src/render/gl/blur/Provider.hpp>
#include <hyprland/src/state/MonitorState.hpp>

#include "glass-shaders.hpp"
#include "glass.hpp"
#include "globals.hpp"

using namespace Render;
using namespace Render::GL;

// The blur of the renderer has no setter. Naming a private member in an explicit instantiation is allowed, and a
// Hyprland without it fails to compile instead of crashing.
UP<IGLBlurProvider>& blurOf(CHyprGLRenderer& renderer);
template <UP<IGLBlurProvider> CHyprGLRenderer::*MEMBER>
struct SBlurAccess {
    friend UP<IGLBlurProvider>& blurOf(CHyprGLRenderer& renderer) { return renderer.*MEMBER; }
};
template struct SBlurAccess<&CHyprGLRenderer::m_blur>;

namespace {
    // Logical pixels for a strength of 1.
    constexpr float BLUR = 4.2;
    constexpr float REFRACTION = 0.92; // under 1, where the picture would fold
    constexpr float SIGMAS = 2.6;      // of the blur
    constexpr float SMOOTHING = 0.3;
    constexpr int   FIELD_DIVISOR = 2;
    // What the shader draws the glass on.
    constexpr int BOX_SHAPE = 0, SURFACE_SHAPE = 1, NO_SHAPE = 2;

    eBlurType variant() {
        static auto VARIANT = CConfigValue<Config::INTEGER>("decoration:blur:variant");
        return static_cast<eBlurType>(*VARIANT);
    }

    class CProgram {
      public:
        explicit CProgram(const char* fragment) {
            const GLuint VERTEX = compile(GL_VERTEX_SHADER, Glass::Shaders::VERTEX), FRAGMENT = compile(GL_FRAGMENT_SHADER, fragment);
            m_id = glCreateProgram();
            glAttachShader(m_id, VERTEX);
            glAttachShader(m_id, FRAGMENT);
            glLinkProgram(m_id);
            glDeleteShader(VERTEX);
            glDeleteShader(FRAGMENT);
            GLint ok = 0;
            glGetProgramiv(m_id, GL_LINK_STATUS, &ok);
            m_ok = ok;
        }
        ~CProgram() { glDeleteProgram(m_id); }
        CProgram(const CProgram&) = delete;

        bool  ok() const { return m_ok; }
        void  use() const { glUseProgram(m_id); }
        GLint at(const char* name) {
            const auto FOUND = m_uniforms.find(name);
            return FOUND != m_uniforms.end() ? FOUND->second : m_uniforms[name] = glGetUniformLocation(m_id, name);
        }
        void set(const char* name, int value) { glUniform1i(at(name), value); }
        void set(const char* name, float value) { glUniform1f(at(name), value); }
        void set(const char* name, float x, float y) { glUniform2f(at(name), x, y); }

      private:
        static GLuint compile(GLenum type, const char* source) {
            const GLuint ID = glCreateShader(type);
            glShaderSource(ID, 1, &source, nullptr);
            glCompileShader(ID);
            GLint ok = 0;
            glGetShaderiv(ID, GL_COMPILE_STATUS, &ok);
            if (!ok) {
                char log[1024] = {};
                glGetShaderInfoLog(ID, sizeof(log), nullptr, log);
                Log::logger->log(Log::ERR, "[desktop-hypr] glass shader: {}", log);
            }
            return ID;
        }

        GLuint                                 m_id = 0;
        bool                                   m_ok = false;
        std::unordered_map<std::string, GLint> m_uniforms;
    };

    // A texture to draw in.
    class CTarget {
      public:
        CTarget() = default;
        ~CTarget() { release(); }
        CTarget(const CTarget&) = delete;

        bool resize(int w, int h, GLenum format, GLint filter) {
            if (m_w == w && m_h == h)
                return true;
            release();
            glGenTextures(1, &m_texture);
            glBindTexture(GL_TEXTURE_2D, m_texture);
            glTexStorage2D(GL_TEXTURE_2D, 1, format, w, h);
            glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, filter);
            glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, filter);
            glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
            glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
            glGenFramebuffers(1, &m_framebuffer);
            g_pHyprOpenGL->bindFramebuffer(GL_FRAMEBUFFER, m_framebuffer);
            glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, m_texture, 0);
            m_w = w, m_h = h;
            if (glCheckFramebufferStatus(GL_FRAMEBUFFER) == GL_FRAMEBUFFER_COMPLETE)
                return true;
            release();
            return false;
        }
        void release() {
            if (m_framebuffer) {
                glDeleteFramebuffers(1, &m_framebuffer);
                g_pHyprOpenGL->onFramebufferDeleted(m_framebuffer);
            }
            if (m_texture)
                glDeleteTextures(1, &m_texture);
            m_framebuffer = m_texture = 0;
            m_w = m_h = 0;
        }
        void bind() const {
            g_pHyprOpenGL->bindFramebuffer(GL_FRAMEBUFFER, m_framebuffer);
            g_pHyprOpenGL->setViewport(0, 0, m_w, m_h);
        }
        GLuint texture() const { return m_texture; }
        int    w() const { return m_w; }
        int    h() const { return m_h; }

      private:
        GLuint m_texture = 0, m_framebuffer = 0;
        int    m_w = 0, m_h = 0;
    };

    // The outline of what a surface of the shell draws; made again only when the surface changes.
    struct SField {
        WP<CWLSurfaceResource> surface;
        CTarget                target;
        bool                   stale = true;
        float                  rim   = 0;
        CHyprSignalListener    commit;
    };

    void texture(int unit, GLuint id) {
        g_pHyprOpenGL->setActiveTexture(GL_TEXTURE0 + unit);
        glBindTexture(GL_TEXTURE_2D, id);
    }

    void triangle() {
        glDrawArrays(GL_TRIANGLES, 0, 3);
    }

    class CGlassBlur : public IGLBlurProvider {
      public:
        explicit CGlassBlur(UP<IGLBlurProvider> plain) : m_plain(std::move(plain)) {
            glGenVertexArrays(1, &m_vertices);
        }
        ~CGlassBlur() override { glDeleteVertexArrays(1, &m_vertices); }

        UP<IGLBlurProvider> plain() { return std::move(m_plain); }

        // Hyprland replaces a blur that is not of the variant of the configuration.
        eBlurType type() const noexcept override { return variant(); }
        bool      isAnimated(CRenderContext& ctx) const noexcept override { return m_plain->isAnimated(ctx); }
        // The blur Hyprland keeps for tiled windows has no edge to bend.
        bool      requiresLiveBlur() const noexcept override { return on() || m_plain->requiresLiveBlur(); }
        void      expandDamage(CRegion& damage, float multiplier) const override {
            CRegion wide = damage.copy().expand(on() ? std::ceil(reach(scale()) * multiplier) : 0);
            m_plain->expandDamage(damage, multiplier);
            damage.add(wide);
        }

      protected:
        SP<CGLFramebuffer> blurGL(CRenderContext& ctx, SP<CGLFramebuffer> source, float strength, const CRegion& damage, const SBlurContext& context) override {
            if (m_plain->type() != variant())
                m_plain = createBlurProvider(variant(), *g_pHyprOpenGL);
            if (on() && !damage.empty())
                if (const auto GLASS = glass(ctx, source, damage, context))
                    return GLASS;
            return dynamicPointerCast<CGLFramebuffer>(m_plain->blur(ctx, source, strength, damage, context));
        }

      private:
        UP<IGLBlurProvider>                                          m_plain;
        GLuint                                                       m_vertices = 0;
        CProgram                                                     m_blur{Glass::Shaders::BLUR}, m_distance{Glass::Shaders::DISTANCE}, m_smooth{Glass::Shaders::SMOOTH}, m_thickness{Glass::Shaders::THICKNESS},
            m_glass{Glass::Shaders::GLASS};
        CTarget                                                      m_scratch[2], m_half[3], m_full[3];
        std::unordered_map<CWLSurfaceResource*, UP<SField>>          m_fields;

        bool on() const {
            return g_glass.enabled->value() && m_blur.ok() && m_distance.ok() && m_smooth.ok() && m_thickness.ok() && m_glass.ok();
        }

        // The damage does not say of which monitor it is.
        static float scale() {
            float largest = 1;
            for (const auto& monitor : State::monitorState()->monitors())
                largest = std::max(largest, monitor->m_scale);
            return largest;
        }

        // How far the edge looks, in logical pixels: the mirror of the rim, or the bend.
        static float bend() {
            return g_glass.rim->value() * std::max(1.35F, g_glass.refraction->value() * REFRACTION * (1 + g_glass.chroma->value() * 0.25F));
        }
        static float reach(float scale) { return (bend() + g_glass.blur->value() * BLUR * SIGMAS) * scale + 4; }

        static bool isGlass(const std::string& name) {
            const auto LIST = "," + g_glass.layers->value() + ",";
            return LIST.contains("," + name + ",");
        }

        SP<CGLFramebuffer> glass(CRenderContext& ctx, const SP<CGLFramebuffer>& source, const CRegion& damage, const SBlurContext& context) {
            if (context.shape && (context.shape->box.w < 2 || context.shape->box.h < 2))
                return nullptr;
            const auto SURFACE = ctx.m_data.surface.lock();
            const auto LAYER   = layerOf(SURFACE);
            // Without a surface it is the picture of something that closes.
            if (LAYER ? !isGlass(LAYER->m_namespace) : SURFACE && !context.owner)
                return nullptr;
            const auto BEHIND = source->getTexture();
            const auto RESULT = dynamicPointerCast<CGLFramebuffer>(g_pHyprRenderer->getWorkBuffer(ctx));
            if (!BEHIND || !RESULT)
                return nullptr;

            GLint program = 0;
            glGetIntegerv(GL_CURRENT_PROGRAM, &program);
            const bool BLEND = g_pHyprOpenGL->blendEnabled();
            g_pHyprOpenGL->blend(false);
            g_pHyprOpenGL->setCapStatus(GL_STENCIL_TEST, false);
            glBindVertexArray(m_vertices);

            const float SCALE = ctx.m_data.pMonitor->m_scale;
            const auto  SIZE  = BEHIND->m_size;
            SField*     field = LAYER ? fieldOf(ctx, SURFACE, SCALE) : nullptr;
            SP<CGLFramebuffer> done;
            if (!LAYER || field) {
                const auto FROSTED = frost(ctx, BEHIND, damage, SCALE);
                if (FROSTED) {
                    RESULT->bind();
                    g_pHyprOpenGL->setViewport(0, 0, SIZE.x, SIZE.y);
                    finish(context.shape, SIZE, BEHIND->m_texID, FROSTED, field, SURFACE, SCALE);
                    damage.copy().forEachRect([&](const auto& rect) {
                        g_pHyprOpenGL->scissor(ctx, &rect, false);
                        triangle();
                    });
                    done = RESULT;
                }
            }

            for (int unit = 4; unit >= 0; --unit)
                texture(unit, 0);
            glBindVertexArray(0);
            glUseProgram(program);
            g_pHyprOpenGL->setViewport(0, 0, SIZE.x, SIZE.y);
            g_pHyprOpenGL->blend(BLEND);
            return done;
        }

        static PHLLS layerOf(const SP<CWLSurfaceResource>& surface) {
            const auto OWNER = surface ? Desktop::View::CWLSurface::fromResource(surface) : nullptr;
            return OWNER ? Desktop::View::CLayerSurface::fromView(OWNER->view()) : nullptr;
        }

        // What is behind where the glass can see it: blurred in the second, only shrunk in the third.
        const CTarget* frost(CRenderContext& ctx, const SP<ITexture>& behind, const CRegion& damage, float scale) {
            const float SIGMA   = g_glass.blur->value() * BLUR * scale;
            const int   DIVISOR = SIGMA < 2.5F ? 1 : 2;
            auto&       target  = DIVISOR == 1 ? m_full : m_half;
            const int   W = std::ceil(behind->m_size.x / DIVISOR), H = std::ceil(behind->m_size.y / DIVISOR);
            for (int i = 0; i < 3; ++i)
                if (!target[i].resize(W, H, GL_RGB10_A2, GL_LINEAR))
                    return nullptr;

            const CBox WHOLE{0, 0, double(W), double(H)};
            CBox       area = damage.copy().getExtents();
            area.expand(bend() * scale + 2);
            m_blur.use();
            m_blur.set("tex", 0);
            m_blur.set("pixel", 1.F / W, 1.F / H);
            // Shrunk first: a blur straight from the large picture skips pixels of it.
            const auto draw = [&](GLuint from, const CTarget& to, float sigma, float x, float y, double margin) {
                to.bind();
                g_pHyprOpenGL->scissor(ctx, area.copy().expand(margin).scale(1.0 / DIVISOR).expand(1).round().intersection(WHOLE), false);
                texture(0, from);
                m_blur.set("sigma", sigma);
                m_blur.set("direction", x, y);
                triangle();
            };
            const double AROUND = SIGMA * SIGMAS + 2;
            draw(behind->m_texID, target[2], 0, 0, 0, AROUND);
            draw(target[2].texture(), target[0], SIGMA / DIVISOR, 1.F / W, 0, AROUND);
            draw(target[0].texture(), target[1], SIGMA / DIVISOR, 0, 1.F / H, 0);
            return target;
        }

        SField* fieldOf(CRenderContext& ctx, const SP<CWLSurfaceResource>& surface, float scale) {
            std::erase_if(m_fields, [](const auto& entry) { return !entry.second->surface; });
            const auto PICTURE = surface->m_current.texture;
            if (!PICTURE || !PICTURE->ok() || PICTURE->m_type == TEXTURE_EXTERNAL)
                return nullptr;
            auto& field = m_fields[surface.get()];
            if (!field) {
                field          = makeUnique<SField>();
                field->surface = surface;
                field->commit  = surface->m_events.commit.listen([raw = field.get()] { raw->stale = true; });
            }
            const float RIM = g_glass.rim->value() * scale;
            const int   W = std::ceil(PICTURE->m_size.x / FIELD_DIVISOR), H = std::ceil(PICTURE->m_size.y / FIELD_DIVISOR);
            if (!field->stale && field->rim == RIM && field->target.w() == W && field->target.h() == H)
                return field.get();
            for (auto& target : m_scratch)
                if (!target.resize(W, H, GL_RGBA16F, GL_NEAREST))
                    return nullptr;
            if (!field->target.resize(W, H, GL_RGBA16F, GL_LINEAR))
                return nullptr;

            // Without its filter, which Hyprland sets when it draws it, a new texture reads as opaque.
            g_pHyprOpenGL->setActiveTexture(GL_TEXTURE0);
            PICTURE->bind();
            PICTURE->setTexParameter(GL_TEXTURE_MIN_FILTER, GL_LINEAR);
            PICTURE->setTexParameter(GL_TEXTURE_MAG_FILTER, GL_LINEAR);

            g_pHyprOpenGL->setCapStatus(GL_SCISSOR_TEST, false);
            m_distance.use();
            m_distance.set("tex", 0);
            glUniform2i(m_distance.at("size"), W, H);
            m_distance.set("reach", std::min(int(std::ceil(RIM / FIELD_DIVISOR)) + 8, 120));
            m_distance.set("threshold", g_glass.threshold->value());
            m_distance.set("texel", float(FIELD_DIVISOR));
            pass(m_distance, PICTURE->m_texID, m_scratch[0], true);
            pass(m_distance, m_scratch[0].texture(), m_scratch[1], false);
            m_smooth.use();
            m_smooth.set("tex", 0);
            m_smooth.set("sigma", std::max(std::min(RIM * SMOOTHING, 12.F) / FIELD_DIVISOR, 0.75F));
            m_smooth.set("texel", float(FIELD_DIVISOR));
            pass(m_smooth, m_scratch[1].texture(), m_scratch[0], true);
            pass(m_smooth, m_scratch[0].texture(), m_scratch[1], false);
            m_thickness.use();
            m_thickness.set("tex", 0);
            m_thickness.set("rim", RIM);
            m_thickness.set("texel", float(FIELD_DIVISOR));
            pass(m_thickness, m_scratch[1].texture(), field->target, false);
            field->stale = false;
            field->rim   = RIM;
            return field.get();
        }

        static void pass(CProgram& program, GLuint from, const CTarget& to, bool first) {
            to.bind();
            texture(0, from);
            program.set("first", int(first));
            triangle();
        }

        void finish(const std::optional<SBlurShape>& known, const Vector2D& size, GLuint behind, const CTarget* frosted, const SField* field, const SP<CWLSurfaceResource>& surface, float scale) {
            // While something is transformed or closes, its shape is not known: the same glass, without the edge.
            const auto SHAPE = known.value_or(SBlurShape{.box = CBox{{}, size}});
            m_glass.use();
            texture(0, behind);
            texture(1, frosted[1].texture());
            texture(4, frosted[2].texture());
            texture(2, field ? field->target.texture() : 0);
            texture(3, field ? surface->m_current.texture->m_texID : 0);
            m_glass.set("behind", 0);
            m_glass.set("blurred", 1);
            m_glass.set("soft", 4);
            m_glass.set("field", 2);
            m_glass.set("surface", 3);
            m_glass.set("shape", field ? SURFACE_SHAPE : known ? BOX_SHAPE : NO_SHAPE);
            glUniform4f(m_glass.at("box"), SHAPE.box.x, SHAPE.box.y, SHAPE.box.w, SHAPE.box.h);
            m_glass.set("radius", std::min(SHAPE.radius, float(std::min(SHAPE.box.w, SHAPE.box.h) / 2)));
            m_glass.set("power", SHAPE.roundingPower);
            m_glass.set("scale", scale);
            m_glass.set("threshold", g_glass.threshold->value());
            m_glass.set("refraction", g_glass.refraction->value() * REFRACTION);
            m_glass.set("height", g_glass.height->value());
            m_glass.set("clarity", g_glass.clarity->value());
            m_glass.set("reflection", g_glass.reflection->value());
            m_glass.set("rim", std::max(g_glass.rim->value() * scale, 0.5F));
            m_glass.set("chroma", g_glass.chroma->value());
            m_glass.set("brightness", g_glass.brightness->value());
            m_glass.set("dim", g_glass.dim->value());
            m_glass.set("boost", g_glass.boost->value());
            m_glass.set("saturation", g_glass.saturation->value());
            m_glass.set("contrast", g_glass.contrast->value());
            m_glass.set("glow", g_glass.glow->value());
            m_glass.set("shine", g_glass.shine->value());
            m_glass.set("angle", g_glass.angle->value());
            m_glass.set("grain", g_glass.grain->value());
            // The shell draws the edge and the colour of its surfaces itself.
            m_glass.set("bevel", field || !known ? 0.F : g_glass.bevel->value());
            m_glass.set("bevelSize", g_glass.bevelSize->value());
            m_glass.set("bevelShadow", g_glass.bevelShadow->value());
            const CHyprColor TINT{uint64_t(g_glass.tint->value())};
            glUniform4f(m_glass.at("tint"), TINT.r, TINT.g, TINT.b, field || !known ? 0.F : TINT.a);
        }
    };

    CHyprGLRenderer* renderer() {
        return dynamic_cast<CHyprGLRenderer*>(g_pHyprRenderer.get());
    }

    CGlassBlur* g_blur = nullptr;
}

void Glass::init() {
    using namespace Config::Values;
    const auto number = [](SP<CFloatValue>& slot, const char* name, const char* description, float value) {
        HyprlandAPI::addConfigValueV2(PHANDLE, slot = makeShared<CFloatValue>(name, description, value));
    };
    HyprlandAPI::addConfigValueV2(PHANDLE, g_glass.enabled = makeShared<CIntValue>("plugin:desktop:glass", "Glass in the place of the blur", 0));
    HyprlandAPI::addConfigValueV2(PHANDLE, g_glass.layers = makeShared<CStringValue>("plugin:desktop:glass_layers", "The surfaces with it, by namespace, with commas", ""));
    HyprlandAPI::addConfigValueV2(PHANDLE, g_glass.tint = makeShared<CColorValue>("plugin:desktop:glass_tint", "The colour over the glass of windows", 0x00000000));
    number(g_glass.threshold, "plugin:desktop:glass_threshold", "The alpha under which a surface of the shell has no glass", 0.26);
    number(g_glass.blur, "plugin:desktop:glass_blur", "How frosted it is", 0.75);
    number(g_glass.refraction, "plugin:desktop:glass_refraction", "How much the edge bends what is behind", 0.8);
    number(g_glass.rim, "plugin:desktop:glass_rim", "The width of the curved edge", 40);
    number(g_glass.height, "plugin:desktop:glass_height", "How deep the edge is: more bends more, and further in", 1);
    number(g_glass.clarity, "plugin:desktop:glass_clarity", "How sharp things are through the edge", 0.75);
    number(g_glass.reflection, "plugin:desktop:glass_reflection", "How much the edge mirrors what is around", 0.25);
    number(g_glass.chroma, "plugin:desktop:glass_chroma", "The colour fringe of the edge", 0.3);
    number(g_glass.brightness, "plugin:desktop:glass_brightness", "Brightness", 0.94);
    number(g_glass.dim, "plugin:desktop:glass_dim", "How much a bright backdrop is dimmed", 0.5);
    number(g_glass.boost, "plugin:desktop:glass_boost", "How much a dark backdrop is lifted", 0.14);
    number(g_glass.saturation, "plugin:desktop:glass_saturation", "Saturation", 1.2);
    number(g_glass.contrast, "plugin:desktop:glass_contrast", "Contrast", 1);
    number(g_glass.glow, "plugin:desktop:glass_glow", "Light along the edge", 0.397);
    number(g_glass.shine, "plugin:desktop:glass_shine", "Light on the edge that faces it", 0.985);
    number(g_glass.angle, "plugin:desktop:glass_angle", "Where that light comes from, in degrees", 326);
    number(g_glass.bevel, "plugin:desktop:glass_bevel", "The lit line around windows", 0.5);
    number(g_glass.bevelSize, "plugin:desktop:glass_bevel_size", "Its width", 1.5);
    number(g_glass.bevelShadow, "plugin:desktop:glass_bevel_shadow", "Its shadow, below", 0.25);
    number(g_glass.grain, "plugin:desktop:glass_grain", "Grain", 0);

    const auto RENDERER = renderer();
    if (!RENDERER || !blurOf(*RENDERER))
        return;
    g_pHyprOpenGL->makeEGLCurrent();
    auto glass = makeUnique<CGlassBlur>(std::move(blurOf(*RENDERER)));
    g_blur     = glass.get();
    blurOf(*RENDERER) = std::move(glass);
}

void Glass::exit() {
    const auto RENDERER = renderer();
    if (!g_blur || !RENDERER || blurOf(*RENDERER).get() != g_blur)
        return;
    g_pHyprOpenGL->makeEGLCurrent();
    blurOf(*RENDERER) = g_blur->plain();
    g_blur            = nullptr;
}

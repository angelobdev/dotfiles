// The title bar a Qt 6 application draws on its floating windows: the measures of a GTK 4 header bar (desktop-hypr's
// bar.cpp has the same ones) and the colours of the theme, from title-bar.conf, which desktop-theme writes.
//
// It uses Qt's private interface, so it is built for one minor version of Qt (libdesktop-6.N.so): desktop-hypr asks an
// application to draw its bar only when the one for its Qt is there.
#include <QtCore/QElapsedTimer>
#include <QtCore/QFileSystemWatcher>
#include <QtCore/QSettings>
#include <QtCore/QStandardPaths>
#include <QtCore/QTimer>
#include <QtGui/QCursor>
#include <QtGui/QFont>
#include <QtGui/QFontMetricsF>
#include <QtGui/QIcon>
#include <QtGui/QPainter>
#include <QtGui/QPainterPath>
#include <QtGui/QWindow>

#include <qpa/qwindowsysteminterface.h>

#include <QtWaylandClient/private/qwaylandabstractdecoration_p.h>
#include <QtWaylandClient/private/qwaylanddecorationplugin_p.h>
#include <QtWaylandClient/private/qwaylandinputdevice_p.h>
#include <QtWaylandClient/private/qwaylandshellsurface_p.h>
#include <QtWaylandClient/private/qwaylandwindow_p.h>

using namespace QtWaylandClient;

namespace {
constexpr int HEIGHT = 46;
constexpr qreal BUTTON = 24;
constexpr int ICON = 16;
constexpr qreal DISTANCE = 37; // between the centres of two buttons
constexpr qreal EDGE = 23; // from the centre of the first one to the edge of the window
constexpr qreal BACKGROUNDS[] = {0.10, 0.15, 0.30}; // of a button: at rest, hovered, pressed
constexpr qreal INACTIVE = 0.5;
constexpr qreal DRAG_AFTER = 4;

class Theme : public QObject
{
    Q_OBJECT
public:
    static Theme *instance()
    {
        static Theme *theme = new Theme;
        return theme;
    }

    QColor bar, barInactive, text;
    QFont font;
    QString icons[3]; // symbolic, closest to the edge first; without one the bar draws it

Q_SIGNALS:
    void changed();

private:
    Theme()
    {
        const QString folder = QStandardPaths::writableLocation(QStandardPaths::GenericStateLocation) + QLatin1String("/desktop-theme");
        m_path = folder + QLatin1String("/title-bar.conf");
        // The file is replaced, not written: its folder says when. Several files change at once.
        m_settle.setSingleShot(true);
        m_settle.setInterval(50);
        connect(&m_settle, &QTimer::timeout, this, &Theme::read);
        connect(&m_watcher, &QFileSystemWatcher::directoryChanged, &m_settle, qOverload<>(&QTimer::start));
        m_watcher.addPath(folder);
        read();
    }

    void read()
    {
        const QSettings file(m_path, QSettings::IniFormat);
        const auto colour = [&](const char *key, const char *fallback) {
            const QColor value(file.value(QLatin1String(key)).toString());
            return value.isValid() ? value : QColor(QLatin1String(fallback));
        };
        const QColor was[] = {bar, barInactive, text};
        const QFont font = this->font;
        const QStringList before(std::begin(icons), std::end(icons));
        const char *const names[] = {"close", "maximize", "minimize"};
        for (int i = 0; i < 3; ++i)
            icons[i] = file.value(QLatin1String(names[i])).toString();
        bar = colour("bar", "#303030");
        barInactive = colour("inactive", "#242424");
        text = colour("text", "#ffffff");
        this->font = QFont(file.value(QLatin1String("font"), QLatin1String("Sans")).toString());
        this->font.setPointSizeF(file.value(QLatin1String("fontSize"), 11).toReal());
        this->font.setWeight(QFont::Bold);
        if (bar != was[0] || barInactive != was[1] || text != was[2] || this->font != font || before != QStringList(std::begin(icons), std::end(icons)))
            Q_EMIT changed();
    }

    QString m_path;
    QFileSystemWatcher m_watcher;
    QTimer m_settle;
};

class TitleBar : public QWaylandAbstractDecoration
{
    Q_OBJECT
public:
    TitleBar()
    {
        connect(Theme::instance(), &Theme::changed, this, &TitleBar::repaint);
    }

protected:
    enum Button { None = -1, Close, Maximize, Minimize };

    QMargins margins(MarginsType type) const override
    {
        // Hyprland resizes the window from its border and rounds its corners.
        return type == ShadowsOnly ? QMargins() : QMargins(0, HEIGHT, 0, 0);
    }

    bool has(Button button) const
    {
        const Qt::WindowFlags flags = window()->flags();
        if (!flags.testFlag(Qt::CustomizeWindowHint))
            return true;
        return flags.testFlag(button == Close ? Qt::WindowCloseButtonHint
                              : button == Maximize ? Qt::WindowMaximizeButtonHint : Qt::WindowMinimizeButtonHint);
    }

    // Its centre: the buttons there are take the first places from the edge.
    qreal centre(Button button) const
    {
        int place = 0;
        for (int before = Close; before < button; ++before)
            place += has(Button(before));
        return waylandWindow()->surfaceSize().width() - EDGE - place * DISTANCE;
    }

    Button buttonAt(const QPointF &at) const
    {
        if (at.y() < 0 || at.y() >= HEIGHT)
            return None;
        for (const Button button : {Close, Maximize, Minimize}) {
            if (has(button) && qAbs(at.x() - centre(button)) <= DISTANCE / 2)
                return button;
        }
        return None;
    }

    void paint(QPaintDevice *device) override
    {
        const Theme &theme = *Theme::instance();
        const bool active = window()->handle() && window()->handle()->isActive();
        const qreal width = waylandWindow()->surfaceSize().width();
        const QRectF bar(0, 0, width, HEIGHT);

        QPainter p(device);
        p.setRenderHint(QPainter::Antialiasing);
        p.setCompositionMode(QPainter::CompositionMode_Source);
        p.fillRect(bar, active ? theme.bar : theme.barInactive);
        p.setCompositionMode(QPainter::CompositionMode_SourceOver);
        p.setOpacity(active ? 1 : INACTIVE);

        const qreal room = width - 2 * (EDGE + 2 * DISTANCE + BUTTON);
        if (room > 0) {
            p.setFont(theme.font);
            p.setPen(theme.text);
            const QString title = QFontMetricsF(theme.font, device).elidedText(waylandWindow()->windowTitle(), Qt::ElideRight, room);
            p.drawText(QRectF((width - room) / 2, 0, room, HEIGHT), Qt::AlignCenter | Qt::TextSingleLine, title);
        }

        for (const Button button : {Close, Maximize, Minimize}) {
            if (!has(button))
                continue;
            p.save();
            p.translate(centre(button), HEIGHT / 2.);
            QColor circle = theme.text;
            circle.setAlphaF(BACKGROUNDS[m_hovered != button ? 0 : m_pressed == button ? 2 : 1]);
            p.setPen(Qt::NoPen);
            p.setBrush(circle);
            p.drawEllipse(QPointF(), BUTTON / 2, BUTTON / 2);
            drawSymbol(p, button);
            p.restore();
        }
    }

    // Around the origin, in the colour of the text.
    static void drawSymbol(QPainter &p, Button button)
    {
        const Theme &theme = *Theme::instance();
        const qreal scale = p.device()->devicePixelRatio();
        QPixmap icon = QIcon(theme.icons[button]).pixmap(QSize(ICON, ICON), scale);
        if (!icon.isNull()) {
            QPainter colour(&icon);
            colour.setCompositionMode(QPainter::CompositionMode_SourceIn);
            colour.fillRect(QRectF(0, 0, ICON, ICON), theme.text);
            colour.end();
            p.drawPixmap(QPointF(-ICON / 2., -ICON / 2.), icon);
            return;
        }
        // The symbols of the Adwaita icon theme.
        p.setBrush(Qt::NoBrush);
        p.setPen(QPen(theme.text, 2, Qt::SolidLine, button == Close ? Qt::RoundCap : Qt::FlatCap, Qt::MiterJoin));
        if (button == Close) {
            QPainterPath cross;
            cross.moveTo(-3, -3);
            cross.lineTo(3, 3);
            cross.moveTo(3, -3);
            cross.lineTo(-3, 3);
            p.drawPath(cross);
        } else if (button == Minimize) {
            p.drawLine(QPointF(-4, 3), QPointF(4, 3));
        } else {
            p.drawRect(QRectF(-2, -2, 4, 4));
        }
    }

    void act(Button button)
    {
        if (button == Close)
            QWindowSystemInterface::handleCloseEvent(window());
        else if (button == Maximize)
            window()->setWindowStates(window()->windowStates() ^ Qt::WindowMaximized);
        else if (button == Minimize)
            window()->setWindowState(Qt::WindowMinimized);
    }

    void press(const QPointF &at)
    {
        m_pressed = m_hovered = buttonAt(at);
        m_pressedAt = at;
        m_held = true;
        if (m_pressed == None) {
            if (m_sincePress.isValid() && m_sincePress.elapsed() < 400) {
                m_sincePress.invalidate();
                m_held = false;
                if (has(Maximize))
                    act(Maximize);
            } else {
                m_sincePress.start();
            }
        }
        repaint();
    }

    void release(const QPointF &at)
    {
        const Button pressed = m_held ? m_pressed : None;
        m_held = false;
        m_pressed = None;
        repaint();
        if (pressed != None && buttonAt(at) == pressed)
            act(pressed);
    }

    // The window moves once the pointer has, or a double click would be two moves.
    void drag(QWaylandInputDevice *device, const QPointF &at)
    {
        if (!m_held || m_pressed != None || QLineF(at, m_pressedAt).length() <= DRAG_AFTER)
            return;
        m_held = false;
        if (waylandWindow()->shellSurface())
            waylandWindow()->shellSurface()->move(device);
        // The compositor takes the release.
        device->removeMouseButtonFromState(Qt::LeftButton);
        setMouseButtons(Qt::NoButton);
    }

    bool handleMouse(QWaylandInputDevice *device, const QPointF &local, const QPointF &, Qt::MouseButtons buttons, Qt::KeyboardModifiers) override
    {
        const bool inside = local.y() < HEIGHT;
        const Button over = inside ? buttonAt(local) : None;
        if (over != m_hovered) {
            m_hovered = over;
            repaint();
        }
        if (!inside && !m_held) {
            waylandWindow()->restoreMouseCursor(device);
            setMouseButtons(buttons);
            return false;
        }
        waylandWindow()->applyCursor(device, Qt::ArrowCursor);
        const bool pressed = isLeftClicked(buttons), released = isLeftReleased(buttons), menu = isRightClicked(buttons);
        setMouseButtons(buttons);
        if (pressed)
            press(local);
        else if (released)
            release(local);
        else if (menu)
            showWindowMenu(device);
        else if (buttons & Qt::LeftButton)
            drag(device, local);
        return true;
    }

    bool handleTouch(QWaylandInputDevice *device, const QPointF &local, const QPointF &, QEventPoint::State state, Qt::KeyboardModifiers) override
    {
        if (state == QEventPoint::Pressed) {
            if (local.y() >= HEIGHT)
                return false;
            press(local);
            return true;
        }
        if (!m_held)
            return false;
        if (state == QEventPoint::Released) {
            release(local);
            m_hovered = None;
        } else {
            drag(device, local);
        }
        return true;
    }

private:
    void repaint()
    {
        update();
        if (waylandWindow())
            waylandWindow()->window()->requestUpdate();
    }

    Button m_hovered = None;
    Button m_pressed = None;
    bool m_held = false;
    QPointF m_pressedAt;
    QElapsedTimer m_sincePress;
};

class TitleBarPlugin : public QWaylandDecorationPlugin
{
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QWaylandDecorationFactoryInterface_iid FILE "desktop.json")
public:
    QWaylandAbstractDecoration *create(const QString &, const QStringList &) override
    {
        return new TitleBar;
    }
};
}

#include "title-bar.moc"

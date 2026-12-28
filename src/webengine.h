// The parts of Qt WebEngine that neither QML nor CXX-Qt can reach. Everything else is in Rust.
#pragma once
#include <QtCore/QByteArray>
#include <QtCore/QElapsedTimer>
#include <QtCore/QHash>
#include <QtCore/QMutex>
#include <QtCore/QSet>
#include <QtCore/QLibraryInfo>
#include <QtCore/QPointer>
#include <QtCore/QTimer>
#include <QtGui/QGuiApplication>
#include <QtGui/QHoverEvent>
#include <QtGui/QMouseEvent>
#include <QtGui/QKeySequence>
#include <QtGui/QScreen>
#include <QtQuick/QQuickItem>
#include <QtQuick/QQuickWindow>
#include <QtWebEngineCore/QWebEngineCookieStore>
#include <QtWebEngineCore/QWebEngineUrlRequestInfo>
#include <QtWebEngineCore/QWebEngineUrlRequestInterceptor>
#include <QtWebEngineCore/QtWebEngineCore>
#include <QtWebEngineQuick/QQuickWebEngineProfile>
#include <QtWebEngineQuick/QtWebEngineQuick>
#include <algorithm>
#include <atomic>
#include <cmath>
#include <limits>
#include <utility>

inline std::atomic<bool> block_third_party_cookies{true};

inline void start_webengine() { QtWebEngineQuick::initialize(); }
/// Pictures per second of the fastest screen.
inline double fastest_screen() {
    double most = 0;
    for (const QScreen *screen : QGuiApplication::screens())
        most = std::max(most, screen->refreshRate());
    return most;
}
inline void set_cookie_block(bool on) { block_third_party_cookies = on; }

// where the user has turned blocking off, so the page gets all its cookies too
inline QMutex cookie_lock;
inline QSet<QString> cookie_sites;
inline void set_cookie_sites(const QString &hosts) {
    const QStringList list = hosts.split(QLatin1Char(' '), Qt::SkipEmptyParts);
    const QMutexLocker lock(&cookie_lock);
    cookie_sites = QSet<QString>(list.begin(), list.end());
}
inline bool cookies_on(QString host) {
    const QMutexLocker lock(&cookie_lock);
    for (;;) {
        if (cookie_sites.contains(host))
            return true;
        const auto dot = host.indexOf(QLatin1Char('.'));
        if (dot < 0)
            return false;
        host = host.mid(dot + 1);
    }
}

inline int kind_of(const QWebEngineUrlRequestInfo &info) { return info.resourceType(); }
inline QString url_of(const QWebEngineUrlRequestInfo &info) { return QString::fromLatin1(info.requestUrl().toEncoded()); }
inline QString method_of(const QWebEngineUrlRequestInfo &info) { return QString::fromLatin1(info.requestMethod()); }

inline void ask_not_to_sell(QWebEngineUrlRequestInfo &info) { info.setHttpHeader("Sec-GPC", "1"); }
inline void introduce_as(QWebEngineUrlRequestInfo &info, const QString &agent) { info.setHttpHeader("User-Agent", agent.toLatin1()); }

// forms and other ports stay as they are, they would only break
inline void use_https(QWebEngineUrlRequestInfo &info) {
    QUrl url = info.requestUrl();
    if (url.scheme() == QLatin1String("http") && url.port() == -1 && info.requestMethod() == "GET") {
        url.setScheme(QStringLiteral("https"));
        info.redirect(url);
    }
}

inline bool guard_profile(QObject *object, QWebEngineUrlRequestInterceptor &blocker) {
    auto *profile = qobject_cast<QQuickWebEngineProfile *>(object);
    if (!profile)
        return false;
    profile->setUrlRequestInterceptor(&blocker);
    profile->cookieStore()->setCookieFilter([](const QWebEngineCookieStore::FilterRequest &request) {
        return !(request.thirdParty && block_third_party_cookies) || cookies_on(request.firstPartyUrl.host());
    });
    return true;
}

inline void delete_cookies(QObject *object) {
    if (auto *profile = qobject_cast<QQuickWebEngineProfile *>(object))
        profile->cookieStore()->deleteAllCookies();
}

// A real mouse for an agent, on its page only. The user's pointer stays where it is, and so does their keyboard: a
// press takes the focus and gives it back at once. The engine ignores a change of focus that is made for a popup, so
// the page the user is on doesn't notice.
inline bool real_mouse(QObject *object, double x, double y, bool press) {
    auto *view = qobject_cast<QQuickItem *>(object);
    if (!view || !view->window())
        return false;
    for (auto *item : view->childItems()) {
        if (item->acceptedMouseButtons() == Qt::NoButton || !item->contains(QPointF(x, y)))
            continue;
        const QPointF at(x, y), screen = item->mapToGlobal(at);
        QHoverEvent move(QEvent::HoverMove, at, screen, at - QPointF(1, 1));
        QCoreApplication::sendEvent(item, &move);
        if (!press)
            return true;
        const QPointer<QQuickItem> before = view->window()->activeFocusItem();
        item->forceActiveFocus(Qt::PopupFocusReason);
        QMouseEvent down(QEvent::MouseButtonPress, at, at, screen, Qt::LeftButton, Qt::LeftButton, Qt::NoModifier);
        QCoreApplication::sendEvent(item, &down);
        const bool taken = down.isAccepted();
        QMouseEvent up(QEvent::MouseButtonRelease, at, at, screen, Qt::LeftButton, Qt::NoButton, Qt::NoModifier);
        QCoreApplication::sendEvent(item, &up);
        if (before && before != item)
            before->forceActiveFocus(Qt::PopupFocusReason);
        return taken;
    }
    return false;
}

inline QString key_name(int key, int modifiers) {
    // Shift+Tab arrives as a key of its own
    const auto real = key == Qt::Key_Backtab ? Qt::Key_Tab : Qt::Key(key);
    return QKeySequence(QKeyCombination(Qt::KeyboardModifiers(modifiers) & ~Qt::KeypadModifier, real)).toString();
}

// Some keys belong to the page first, as long as it has the focus. Without this Qt would run our shortcut at once.
class PageKeys : public QObject {
public:
    QSet<QString> keys;
    bool eventFilter(QObject *object, QEvent *event) override {
        if (event->type() != QEvent::ShortcutOverride)
            return false;
        auto *window = qobject_cast<QQuickWindow *>(object);
        auto *item = window ? window->activeFocusItem() : nullptr;
        if (!item || !item->parentItem() || !item->parentItem()->inherits("QQuickWebEngineView"))
            return false;
        auto *key = static_cast<QKeyEvent *>(event);
        if (!keys.contains(key_name(key->key(), int(key->modifiers()))))
            return false;
        event->accept();
        return true;
    }
};
inline void page_first(const QString &list) {
    static PageKeys *filter = nullptr;
    if (!filter) {
        filter = new PageKeys;
        QCoreApplication::instance()->installEventFilter(filter);
    }
    const QStringList keys = list.split(QLatin1Char('\n'), Qt::SkipEmptyParts);
    filter->keys = QSet<QString>(keys.begin(), keys.end());
}

// Two fingers on a touchpad. Qt tells the engine that they can't make a page glide, so it would stop dead when they lift. Here it goes on
// from the speed they had and slows down, with one step for every picture. The window is told what is used to scroll (see WebTab.qml),
// because the smoothing that suits a wheel or keys makes the page trail behind the fingers.
class Glide : public QObject {
    double slowing = 325; // ms until about a third of the speed is left
    struct Step { quint64 at; QPointF by; };
    QList<Step> steps; // of the fingers, in 1/120 of a notch
    QPointer<QQuickWindow> window;
    QPointF spot, global, speed, gone; // `speed` at the beginning, per ms
    QElapsedTimer clock;
    QMetaObject::Connection pictures;
    bool inverted = false, ours = false;
    // Pages that show one thing at a time, such as short videos, say where they may stop, in px from where they are. One swipe goes to the next
    // of these places, however fast it is.
    static constexpr double shy = 24; // The engine does the last bit. It goes on to the next stop on the way, so a pixel too far is a whole video too far
    QPointF moved; // since the page was asked
    bool asked = false, aimed = false, across = false;
    // To the side, where nothing moves that way: back and forward
    static constexpr double turn = 300; // px that are enough, about as in Firefox
    int way = 1;
    bool turning(QQuickWindow *in) const { return asked && across && in->property("turns").toBool(); }

    static double px() { return QGuiApplication::styleHints()->wheelScrollLines() * 20 / 120.0; } // as the engine counts
    double along(QPointF p) const { return -px() * (across ? p.x() : p.y()); }
    QList<double> stops() const { return asked && window ? window->property("stops").value<QList<double>>() : QList<double>(); }
    static double after(const QList<double> &stops, double from, int on) {
        double next = on * std::numeric_limits<double>::infinity();
        for (double stop : stops)
            if ((stop - from) * on > 1 && (next - stop) * on > 0)
                next = stop;
        return next;
    }
    static double start(const QList<double> &stops) {
        return *std::min_element(stops.begin(), stops.end(), [](double a, double b) { return std::abs(a) < std::abs(b); });
    }
    /// What is left of a step of the fingers
    QPoint within(QPoint by) const {
        const auto stops = this->stops();
        const double step = along(by), at = along(moved);
        if (stops.isEmpty() || step == 0)
            return by;
        const int on = step < 0 ? -1 : 1;
        const double room = std::max(0.0, (after(stops, start(stops), on) - at) * on - shy);
        return room < std::abs(step) ? by * (room / std::abs(step)) : by;
    }
    void aim() {
        const auto stops = aimed ? QList<double>() : this->stops();
        if (stops.isEmpty())
            return;
        aimed = true;
        const int on = along(speed) < 0 ? -1 : 1;
        const double at = along(moved + gone), from = start(stops);
        const double to = after(stops, (at - from) * on < 0 ? at : from, on); // fingers that turned round only go back
        if (!std::isfinite(to))
            return;
        const double rest = -std::copysign(std::max(std::abs(to - at) - shy, 1.0), to - at) / px();
        slowing = std::clamp(std::abs(rest) / speed.manhattanLength(), 60.0, 110.0);
        speed = (across ? QPointF(rest, 0) : QPointF(0, rest)) / slowing;
        gone = {};
        clock.start();
    }
    void send(QPoint by, Qt::ScrollPhase phase) {
        if (!window)
            return;
        QWheelEvent event(spot, global, by / 12, by, Qt::NoButton, Qt::NoModifier, phase, inverted, Qt::MouseEventSynthesizedBySystem);
        ours = true;
        QCoreApplication::sendEvent(window, &event);
        ours = false;
    }
    void stop() {
        if (!pictures)
            return;
        disconnect(pictures);
        pictures = {};
        send({}, Qt::ScrollEnd);
    }
    void go() {
        aim(); // the page may answer late
        const double fading = std::exp(-clock.nsecsElapsed() / 1e6 / slowing);
        const QPoint by = (speed * slowing * (1 - fading) - gone).toPoint();
        gone += by;
        if (!by.isNull())
            send(by, Qt::ScrollUpdate);
        if (!window || (speed * fading).manhattanLength() < 0.06)
            stop();
        else
            window->update(); // also at the end of a page, where nothing moves
    }
    static void tell(QObject *window, const char *what, bool on) {
        if (window->property(what).toBool() != on)
            window->setProperty(what, on);
    }
    bool wheel(QQuickWindow *in, QWheelEvent *event) {
        const bool fingers = event->phase() != Qt::NoScrollPhase;
        tell(in, "touchpad", fingers);
        tell(in, "keying", false);
        if (event->phase() == Qt::ScrollUpdate) {
            const QPoint by = event->angleDelta();
            if (steps.isEmpty()) {
                moved = {};
                asked = false;
            }
            steps.append({event->timestamp(), QPointF(by)});
            if (!asked && (moved + by).manhattanLength() > 12 && !event->modifiers()) {
                asked = true;
                across = std::abs(moved.x() + by.x()) > std::abs(moved.y() + by.y());
                way = along(moved + by) < 0 ? -1 : 1;
                moved = {};
                window = in;
                spot = event->position();
                global = event->globalPosition();
                inverted = event->inverted();
                QMetaObject::invokeMethod(in, "swiping", Q_ARG(QVariant, spot.x()), Q_ARG(QVariant, spot.y()), Q_ARG(QVariant, across), Q_ARG(QVariant, way > 0));
            }
            const QPoint less = within(by);
            moved += less;
            if (turning(in))
                in->setProperty("turning", std::clamp(along(moved) * way / turn, 0.0, 1.0));
            if (less == by)
                return false;
            if (!less.isNull())
                send(less, Qt::ScrollUpdate);
            return true;
        }
        const auto last = std::exchange(steps, {});
        if (last.isEmpty())
            return false;
        const bool lifted = event->phase() == Qt::ScrollEnd && !event->modifiers(), rested = event->timestamp() > last.last().at + 50;
        QPointF sum;
        quint64 since = event->timestamp();
        for (const Step &step : last)
            if (step.at + 100 >= event->timestamp()) {
                sum += step.by;
                since = std::min(since, step.at);
            }
        speed = rested ? QPointF() : sum / double(std::max<quint64>(event->timestamp() - since, 8));
        if (turning(in)) {
            asked = false;
            const bool far = (along(moved) + along(speed) * 20) * way >= turn && std::abs(moved.x()) > 2 * std::abs(moved.y());
            QMetaObject::invokeMethod(in, "turned", Q_ARG(QVariant, lifted && far));
            return false;
        }
        // Ctrl zooms, and nobody wants that to go on by itself. Fingers that rested before they lifted want to stay where they are
        if (!lifted || rested || !in->property("glides").toBool())
            return false;
        // a little to the side is not meant
        if (std::abs(speed.x()) < std::abs(speed.y()) / 2)
            speed.setX(0);
        else if (std::abs(speed.y()) < std::abs(speed.x()) / 2)
            speed.setY(0);
        if (speed.manhattanLength() < 0.4)
            return false;
        window = in;
        spot = event->position();
        global = event->globalPosition();
        inverted = event->inverted();
        gone = {};
        slowing = 325;
        aimed = false;
        clock.start();
        aim();
        pictures = connect(in, &QQuickWindow::afterAnimating, this, &Glide::go, Qt::QueuedConnection);
        in->update();
        return true; // the end comes when it has come to rest
    }

public:
    bool eventFilter(QObject *object, QEvent *event) override {
        const auto type = event->type();
        if (ours || (type != QEvent::Wheel && type != QEvent::MouseMove && type != QEvent::MouseButtonPress && type != QEvent::KeyPress && type != QEvent::TouchBegin))
            return false;
        auto *in = qobject_cast<QQuickWindow *>(object);
        if (!in)
            return false;
        // Qt says twice that the fingers have lifted
        if (type == QEvent::Wheel && pictures && static_cast<QWheelEvent *>(event)->phase() == Qt::ScrollEnd)
            return true;
        if (type != QEvent::MouseMove || (static_cast<QMouseEvent *>(event)->position() - spot).manhattanLength() > 4)
            stop();
        if (type == QEvent::KeyPress) {
            const int key = static_cast<QKeyEvent *>(event)->key();
            if (key == Qt::Key_Space || (key >= Qt::Key_Home && key <= Qt::Key_PageDown))
                tell(in, "keying", true);
        }
        return type == QEvent::Wheel && wheel(in, static_cast<QWheelEvent *>(event));
    }
};
inline void let_touchpads_glide() { QCoreApplication::instance()->installEventFilter(new Glide); }

// Draws the windows less often than the screen could show, to save power. The engine makes the next picture of a page only after the window has shown the
// last one, so this slows down pages as well, also those that are open already.
class Pace : public QObject {
    struct Window { qint64 drawn = -1000, due = 0; };
    QHash<QObject *, Window> windows;
    QElapsedTimer clock;

public:
    qint64 gap = 0; // ms between two pictures
    Pace() { clock.start(); }
    bool eventFilter(QObject *object, QEvent *event) override {
        if (event->type() != QEvent::UpdateRequest || !object->isWindowType())
            return false;
        Window &window = windows[object];
        const qint64 now = clock.elapsed();
        if (now - window.drawn >= gap - gap / 5) { // a screen of just that speed that is a little early shall not miss a picture
            window.drawn = now;
            return false;
        }
        if (window.due <= now) {
            window.due = window.drawn + gap;
            QTimer::singleShot(window.due - now, Qt::PreciseTimer, object, [object] { static_cast<QWindow *>(object)->requestUpdate(); });
        }
        return true;
    }
};
inline void draw_at_most(int pictures) {
    static Pace *filter = nullptr;
    if (!filter)
        QCoreApplication::instance()->installEventFilter(filter = new Pace);
    filter->gap = pictures < 1000 ? 1000 / std::max(pictures, 1) : 0;
}

// Pages wait while nobody can see their window. Desktops then ask for no more pictures, or, like niri, for one a second, and each time Qt says
// that the window can be seen. A page with heavy graphics would hold up the whole desktop with that one. The window itself goes on drawing,
// because that is how it learns that it can really be seen again.
class Unseen : public QObject {
    struct Rest { int asked = 0; QList<QPointer<QQuickItem>> pages; }; // how many pictures the desktop asked for, and what doesn't draw
    QHash<QObject *, Rest> resting; // windows

    static void stop(QQuickItem *item, QList<QPointer<QQuickItem>> &pages) {
        if (item->inherits("QtWebEngineCore::RenderWidgetHostViewQtDelegateItem") && item->flags().testFlag(QQuickItem::ItemHasContents)) {
            item->setFlag(QQuickItem::ItemHasContents, false);
            pages.append(item);
        }
        for (QQuickItem *child : item->childItems())
            stop(child, pages);
    }
    void wake(QObject *window) {
        // from the list, because a page may have left the window in the meantime and come back later
        for (const auto &page : resting.take(window).pages) {
            if (page) {
                page->setFlag(QQuickItem::ItemHasContents, true);
                page->update(); // the engine makes no new picture until its last one was taken
            }
        }
    }

public:
    bool allowed = true; // not while an agent works, which has to see the page
    void allow(bool rest) {
        allowed = rest;
        if (!rest)
            for (QObject *window : resting.keys())
                wake(window);
    }
    bool eventFilter(QObject *object, QEvent *event) override {
        const auto type = event->type();
        if (type != QEvent::Expose && type != QEvent::FocusIn && type != QEvent::MouseMove && type != QEvent::Wheel && type != QEvent::KeyPress)
            return false;
        auto *window = qobject_cast<QQuickWindow *>(object);
        if (!window)
            return false;
        if (type != QEvent::Expose) {
            wake(window);
        } else if (!window->isExposed()) {
            if (allowed && window->isVisible())
                stop(window->contentItem(), resting[window].pages);
            else
                wake(window); // it is being closed, and its pages may be on the way to another window
        } else if (resting.contains(window)) {
            const int asked = ++resting[window].asked;
            // Qt takes up to 200 ms to notice that nothing more was asked for
            QTimer::singleShot(250, window, [this, window, asked] {
                if (window->isExposed() && resting.value(window).asked == asked)
                    wake(window);
            });
        }
        return false;
    }
};
inline void rest_unseen(bool rest) {
    static Unseen *filter = nullptr;
    if (!filter)
        QCoreApplication::instance()->installEventFilter(filter = new Unseen);
    filter->allow(rest);
}

// Lets the window come to the front: a Wayland desktop wants proof that the user has just clicked something.
inline void use_token(const QString &token) {
    if (!token.isEmpty())
        qputenv("XDG_ACTIVATION_TOKEN", token.toUtf8());
}

inline QString qt_programs() { return QLibraryInfo::path(QLibraryInfo::LibraryExecutablesPath); }

inline QString engine_version() {
    return QStringLiteral("Chromium %1, security fixes up to %2, Qt %3")
        .arg(QString::fromLatin1(qWebEngineChromiumVersion()),
             QString::fromLatin1(qWebEngineChromiumSecurityPatchVersion()), QString::fromLatin1(qVersion()));
}

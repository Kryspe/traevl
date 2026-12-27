// The parts of Qt WebEngine that neither QML nor CXX-Qt can reach. Everything else is in Rust.
#pragma once
#include <QtCore/QByteArray>
#include <QtCore/QMutex>
#include <QtCore/QSet>
#include <QtCore/QLibraryInfo>
#include <QtCore/QPointer>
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

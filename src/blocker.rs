//! Stands between the pages and the network: blocks ads and tracking, and turns typed text into addresses.

use cxx_qt::casting::Upcast;
use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::{QString, QUrl};
use crate::filters::{self, Choice, Filters, Verdict};
use std::collections::{HashMap, HashSet};
use std::pin::Pin;
use std::thread;

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
        include!("cxx-qt-lib/qurl.h");
        type QUrl = cxx_qt_lib::QUrl;

        include!("traevl/src/webengine.h");
        type QObject;
        type QWebEngineUrlRequestInterceptor;
        type QWebEngineUrlRequestInfo;
        #[cxx_name = "requestUrl"]
        fn request_url(self: &QWebEngineUrlRequestInfo) -> QUrl;
        #[cxx_name = "firstPartyUrl"]
        fn first_party_url(self: &QWebEngineUrlRequestInfo) -> QUrl;
        fn block(self: Pin<&mut QWebEngineUrlRequestInfo>, block: bool);

        fn start_webengine();
        fn set_cookie_block(on: bool);
        fn set_cookie_sites(hosts: &QString);
        fn ask_not_to_sell(info: Pin<&mut QWebEngineUrlRequestInfo>);
        fn introduce_as(info: Pin<&mut QWebEngineUrlRequestInfo>, agent: &QString);
        fn use_https(info: Pin<&mut QWebEngineUrlRequestInfo>);
        unsafe fn delete_cookies(profile: *mut QObject);
        unsafe fn real_mouse(view: *mut QObject, x: f64, y: f64, press: bool) -> bool;
        fn kind_of(info: &QWebEngineUrlRequestInfo) -> i32;
        fn url_of(info: &QWebEngineUrlRequestInfo) -> QString;
        fn method_of(info: &QWebEngineUrlRequestInfo) -> QString;
        fn initiator(self: &QWebEngineUrlRequestInfo) -> QUrl;
        fn redirect(self: Pin<&mut QWebEngineUrlRequestInfo>, url: &QUrl);
        unsafe fn guard_profile(profile: *mut QObject, blocker: Pin<&mut QWebEngineUrlRequestInterceptor>) -> bool;
    }

    unsafe extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[base = QWebEngineUrlRequestInterceptor]
        #[qproperty(bool, enabled)]
        #[qproperty(bool, gpc)]
        #[qproperty(bool, https)]
        #[qproperty(QString, agent)]
        #[qproperty(u32, total)]
        #[qproperty(u32, listed)]
        type Blocker = super::BlockerRust;

        #[cxx_override]
        #[cxx_name = "interceptRequest"]
        fn intercept_request(self: Pin<&mut Blocker>, info: Pin<&mut QWebEngineUrlRequestInfo>);

        /// Has to come before the first page.
        #[qinvokable]
        unsafe fn guard(self: Pin<&mut Blocker>, profile: *mut QObject) -> bool;

        #[qinvokable]
        #[cxx_name = "realMouse"]
        unsafe fn point(self: &Blocker, view: *mut QObject, x: f64, y: f64, press: bool) -> bool;
        #[qinvokable]
        #[cxx_name = "deleteCookies"]
        unsafe fn delete_cookies(self: &Blocker, profile: *mut QObject);
        #[qinvokable]
        #[cxx_name = "blockCookies"]
        fn block_cookies(self: &Blocker, on: bool);

        /// Which filter lists to use. The first call has to come before the first page.
        #[qinvokable]
        #[cxx_name = "useLists"]
        fn use_lists(self: Pin<&mut Blocker>, cookie_bars: bool, languages: &QString, urls: &QString, own: &QString);
        /// Two scripts for a page as JSON: among its own scripts, and out of its sight. Empty when there is nothing to do.
        #[qinvokable]
        fn scripts(self: &Blocker, url: &QString, secret: &QString, frame: bool) -> QString;
        /// Rules that hide elements with these classes and ids, JSON to JSON.
        #[qinvokable]
        fn hide(self: &Blocker, url: &QString, names: &QString) -> QString;
        /// A script of the page `top` was refused, and `code` should run in its place.
        #[qsignal]
        #[cxx_name = "standIn"]
        fn stand_in(self: Pin<&mut Blocker>, top: QString, url: QString, code: QString);
        /// A frame is about to load.
        #[qsignal]
        fn framed(self: Pin<&mut Blocker>, url: QString);
        /// The page itself is on a list, so it wasn't opened.
        #[qsignal]
        fn refused(self: Pin<&mut Blocker>, url: QString);
        /// Open pages of this host anyway until the end.
        #[qinvokable]
        #[cxx_name = "letThrough"]
        fn let_through(self: Pin<&mut Blocker>, host: &QString);

        /// Sites where nothing is blocked, separated by spaces.
        #[qinvokable]
        #[cxx_name = "allowSites"]
        fn allow_sites(self: Pin<&mut Blocker>, hosts: &QString);
        /// How much was blocked on the pages of this host since the start.
        #[qinvokable]
        #[cxx_name = "blockedOn"]
        fn blocked_on(self: &Blocker, host: &QString) -> u32;

        /// `search` is the address of a search service with %s in it.
        #[qinvokable]
        #[cxx_name = "toUrl"]
        fn to_url(self: &Blocker, text: &QString, search: &QString) -> QString;
    }

    impl cxx_qt::Threading for Blocker {}
}

#[derive(Default)]
pub struct BlockerRust {
    enabled: bool,
    gpc: bool,
    https: bool,
    agent: QString, // the engine's own name, for sites that mind when we call ourselves Chrome
    total: u32,
    listed: u32,
    filters: Option<Filters>,
    choice: Option<Choice>,
    allowed: HashSet<String>,
    passed: HashSet<String>, // hosts opened in spite of a warning, "http:host" when only for lack of encryption
    counts: HashMap<String, u32>,
}

/// When a "Chrome" doesn't behave like one, YouTube stops a video after half a minute and Google refuses the sign-in.
fn minds_chrome(host: &str) -> bool {
    domains(host).any(|d| ["youtube.com", "youtube-nocookie.com", "accounts.google.com"].contains(&d))
}

impl qobject::Blocker {
    fn use_lists(mut self: Pin<&mut Self>, cookie_bars: bool, languages: &QString, urls: &QString, own: &QString) {
        let choice = Choice { cookie_bars, languages: languages.to_string(), urls: urls.to_string(), own: own.to_string() };
        if self.choice.as_ref() == Some(&choice) {
            return;
        }
        self.as_mut().rust_mut().choice = Some(choice.clone());
        let mut ready = Filters::ready(&choice);
        if ready.is_none() && self.filters.is_none() && choice.on_disk() {
            // at the start a second of waiting is better than a page without the filters
            ready = Filters::build(&choice);
        }
        let (due, missing) = (filters::due(), ready.is_none());
        if ready.is_some() {
            self.as_mut().set_filters(ready);
        }
        if due || missing {
            let qt = self.qt_thread();
            thread::spawn(move || {
                // when the download fails the old lists stay; without any the settings say so
                if filters::fetch(&choice, due) || missing {
                    let built = Filters::build(&choice);
                    let _ = qt.queue(move |blocker| if blocker.choice.as_ref() == Some(&choice) { blocker.set_filters(built) });
                }
            });
        }
    }

    fn set_filters(mut self: Pin<&mut Self>, filters: Option<Filters>) {
        let listed = filters.as_ref().map_or(0, |f| f.count);
        self.as_mut().rust_mut().filters = filters;
        self.set_listed(listed);
    }

    fn works_on(&self, host: &str) -> bool { self.enabled && !self.allowed.contains(host) && !domains(host).any(|d| self.allowed.contains(d)) }

    fn scripts(&self, url: &QString, secret: &QString, frame: bool) -> QString {
        let url = url.to_string();
        let found = self.filters.as_ref().filter(|_| filters::host_of(&url).is_some_and(|h| self.works_on(h)))
            .and_then(|f| f.scripts(&url, &secret.to_string(), frame.then_some(&self.allowed)));
        QString::from(&found.map(|s| serde_json::json!(s).to_string()).unwrap_or_default())
    }

    fn hide(&self, url: &QString, names: &QString) -> QString {
        let names: Vec<String> = serde_json::from_str(&names.to_string()).unwrap_or_default();
        QString::from(&serde_json::json!(self.filters.as_ref().map(|f| f.hide(&url.to_string(), &names)).unwrap_or_default()).to_string())
    }

    fn intercept_request(mut self: Pin<&mut Self>, mut info: Pin<&mut qobject::QWebEngineUrlRequestInfo>) {
        if self.gpc {
            qobject::ask_not_to_sell(info.as_mut());
        }
        let page = info.first_party_url().host_or_default().to_string();
        let host = info.request_url().host_or_default().to_string();
        if !self.agent.is_empty() && minds_chrome(&host) {
            qobject::introduce_as(info.as_mut(), &self.agent);
        }
        let kind = kind_name(qobject::kind_of(&info));
        let main = kind == "document";
        let url = qobject::url_of(&info).to_string();
        if let Some(filters) = self.filters.as_ref().filter(|_| self.works_on(if main { &host } else { &page })) {
            let method = qobject::method_of(&info).to_string();
            let from = [info.initiator(), info.first_party_url()].map(|u| u.to_string()).into_iter().find(|u| filters::host_of(u).is_some());
            let verdict = filters.check(&url, if main { &url } else { from.as_deref().unwrap_or(&url) }, kind, &method);
            let mut code = None;
            let blocked = match verdict {
                Verdict::Pass => false,
                Verdict::Block | Verdict::Instead(_) if main => {
                    if !self.passed.contains(&host) {
                        info.as_mut().block(true);
                        let url = QString::from(&info.request_url().to_string());
                        self.refused(url);
                        return;
                    }
                    false
                }
                Verdict::Block => { info.as_mut().block(true); true }
                // shortcut: only scripts of the page itself get a stand-in, pictures, sounds and frames are just refused
                Verdict::Instead(script) => { info.as_mut().block(true); code = script.filter(|_| kind == "script"); true }
                // only addresses of pages: elsewhere another address would need the site's permission
                Verdict::Rewrite(clean) => {
                    if (main || kind == "sub_frame") && method == "GET" {
                        info.redirect(&QUrl::from(&clean));
                        return;
                    }
                    false
                }
            };
            if blocked {
                if let Some(code) = code {
                    self.as_mut().stand_in(QString::from(&info.first_party_url().to_string()), QString::from(&url), QString::from(&code));
                }
                *self.as_mut().rust_mut().counts.entry(page).or_default() += 1;
                let total = self.total + 1;
                self.set_total(total);
                return;
            }
        }
        if main {
            if self.https && !is_near(&host) && !self.passed.contains(&format!("http:{host}")) {
                qobject::use_https(info);
            }
        } else if kind == "sub_frame" {
            self.framed(QString::from(&url));
        }
    }

    fn block_cookies(&self, on: bool) {
        qobject::set_cookie_block(on);
    }

    unsafe fn point(&self, view: *mut qobject::QObject, x: f64, y: f64, press: bool) -> bool {
        qobject::real_mouse(view, x, y, press)
    }

    unsafe fn delete_cookies(&self, profile: *mut qobject::QObject) {
        qobject::delete_cookies(profile);
    }

    fn allow_sites(mut self: Pin<&mut Self>, hosts: &QString) {
        qobject::set_cookie_sites(hosts);
        self.as_mut().rust_mut().allowed = hosts.to_string().split_whitespace().map(String::from).collect();
    }

    fn let_through(mut self: Pin<&mut Self>, host: &QString) {
        self.as_mut().rust_mut().passed.insert(host.to_string());
    }

    fn blocked_on(&self, host: &QString) -> u32 {
        self.counts.get(&host.to_string()).copied().unwrap_or_default()
    }

    unsafe fn guard(self: Pin<&mut Self>, profile: *mut qobject::QObject) -> bool {
        qobject::guard_profile(profile, self.upcast_pin())
    }

    fn to_url(&self, text: &QString, search: &QString) -> QString {
        QString::from(&crate::address::to_url(&text.to_string(), &search.to_string()))
    }
}

/// What the filters call the kinds of requests in QWebEngineUrlRequestInfo::ResourceType.
fn kind_name(kind: i32) -> &'static str {
    match kind {
        0 | 19 => "document",
        1 | 20 => "sub_frame",
        2 => "stylesheet",
        3 | 9 | 10 | 15 => "script",
        4 | 12 => "image",
        5 => "font",
        7 | 17 => "object",
        8 => "media",
        13 | 21 => "xmlhttprequest",
        14 => "ping",
        16 => "csp_report",
        254 => "websocket",
        _ => "other",
    }
}

/// This computer and devices at home, which mostly have no certificate.
pub fn is_near(host: &str) -> bool {
    !host.contains('.') || host.parse::<std::net::IpAddr>().is_ok()
        || [".localhost", ".local", ".lan", ".internal", ".home.arpa"].iter().any(|end| host.ends_with(end))
}

/// The domain and its parents: a.b.cz, b.cz.
fn domains(host: &str) -> impl Iterator<Item = &str> {
    std::iter::successors(Some(host), |d| d.split_once('.').map(|(_, parent)| parent)).filter(|d| d.contains('.'))
}

#[cfg(test)]
mod tests {
    use super::{is_near, minds_chrome};

    #[test]
    fn real_name() {
        assert!(["accounts.google.com", "www.youtube.com", "accounts.youtube.com"].iter().all(|h| minds_chrome(h)));
        assert!(!["google.com", "mail.google.com", "accounts.google.com.evil.cz", "notyoutube.com"].iter().any(|h| minds_chrome(h)));
    }

    #[test]
    fn near() {
        assert!(["localhost", "a.localhost", "192.168.1.1", "::1", "nas", "nas.lan", "printer.local", ""].iter().all(|h| is_near(h)));
        assert!(!["example.com", "local.example.com"].iter().any(|h| is_near(h)));
    }
}

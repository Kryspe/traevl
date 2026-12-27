import Observation
import OSLog
import UIKit
import WebKit

/// For finding out what went wrong. Never says what somebody opened.
private let log = Logger(subsystem: "io.github.kryspe.traevl", category: "app")

@MainActor @Observable final class Tab: NSObject, Identifiable, WKWebExtensionTab {
    let id = UUID()
    let priv: Bool
    /// The address of what is on the screen, not of what is still on its way: otherwise a page could stand under a foreign name.
    var url: String
    var title: String
    var progress = 1.0
    var back = false
    var forward = false
    var desktop = false
    var failed: String?
    var view: WKWebView?
    @ObservationIgnored var saved: Data?
    @ObservationIgnored var used = Date.now
    @ObservationIgnored var watching: [NSKeyValueObservation] = []
    /// Windows that the page opened in a row, and when the last one was closed.
    @ObservationIgnored var windows = 0
    @ObservationIgnored var closed = Date.distantPast
    var home: Bool { url.isEmpty }
    /// Behind a message about an error the page from before is still there.
    var canGoBack: Bool { failed == nil ? back : view?.backForwardList.currentItem != nil }

    init(_ url: String = "", title: String = "", priv: Bool = false, saved: Data? = nil) { self.url = url; self.title = title; self.priv = priv; self.saved = saved }

    // what an extension may ask about a tab
    func window(for context: WKWebExtensionContext) -> (any WKWebExtensionWindow)? { Web.shared }
    func indexInWindow(for context: WKWebExtensionContext) -> Int { Web.shared.tabs.firstIndex(of: self) ?? NSNotFound }
    func webView(for context: WKWebExtensionContext) -> WKWebView? { view }
    func title(for context: WKWebExtensionContext) -> String? { title }
    func url(for context: WKWebExtensionContext) -> URL? { URL(string: url) }
    func isSelected(for context: WKWebExtensionContext) -> Bool { Web.shared.current === self }
    func isLoadingComplete(for context: WKWebExtensionContext) -> Bool { view?.isLoading != true }
    func reload(fromOrigin: Bool, for context: WKWebExtensionContext) async throws { view?.reload() }
    func loadURL(_ url: URL, for context: WKWebExtensionContext) async throws { view?.load(URLRequest(url: url)) }
    func activate(for context: WKWebExtensionContext) async throws { Web.shared.select(self) }
    func close(for context: WKWebExtensionContext) async throws { Web.shared.close(self) }
}

struct Notice { let id = UUID(); let text: String; var action: String?; var act: () -> Void = {} }

/// The engine, uBlock Origin Lite and the tabs.
@MainActor @Observable final class Web: NSObject {
    static let shared = Web()
    private(set) var tabs: [Tab] = []
    private(set) var current: Tab?
    private(set) var started = false
    /// Whether the rules for blocking are in force. No page is loaded before that.
    private(set) var ready = false
    /// Why nothing can be blocked, if uBlock Origin Lite didn't start.
    private(set) var bare: String?
    var notice: Notice?
    @ObservationIgnored private let controller: WKWebExtensionController
    @ObservationIgnored private var blocker: WKWebExtensionContext?
    @ObservationIgnored private var secret: WKWebsiteDataStore?
    @ObservationIgnored private var keeping: Task<Void, Never>?
    // sites know Safari, and send its pages to everything that calls itself so. A different name for extensions would stop them
    private static let name = "Version/\(UIDevice.current.systemVersion.split(separator: ".").prefix(2).joined(separator: ".")) Mobile/15E148 Safari/604.1"
    /// A world of its own, so a page can't change what the browser runs in it.
    private static let world = WKContentWorld.world(name: "traevl")

    private override init() {
        let c = WKWebExtensionController.Configuration.default()
        let views = c.webViewConfiguration ?? WKWebViewConfiguration()
        views.applicationNameForUserAgent = Self.name
        views.preferences.inactiveSchedulingPolicy = .none      // its background is never on the screen, and would be slowed down
        c.webViewConfiguration = views
        controller = WKWebExtensionController(configuration: c)
        super.init()
        controller.delegate = self
    }

    func start() async {
        guard !started else { return }
        started = true
        restore()
        do {
            guard let folder = Bundle.main.url(forResource: "ublock", withExtension: nil) else { throw URLError(.fileDoesNotExist) }
            let ext = try await WKWebExtension(resourceBaseURL: folder)
            let context = WKWebExtensionContext(for: ext)
            context.uniqueIdentifier = "ublock"         // the same at every start, so its settings are found again
            context.baseURL = URL(string: "webkit-extension://ublock/")!
            context.hasAccessToPrivateData = true       // it blocks in private tabs too
            for p in ext.requestedPermissions { context.setPermissionStatus(.grantedExplicitly, for: p) }
            for p in ext.allRequestedMatchPatterns { context.setPermissionStatus(.grantedExplicitly, for: p) }
            try controller.load(context)
            blocker = context
            controller.didOpenWindow(self)
            controller.didFocusWindow(self)
            context.loadBackgroundContent { _ in }
            await rules()
        } catch { bare = error.localizedDescription }
        ready = true
        if let current { wake(current) }
        NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { for tab in Web.shared.tabs where tab !== Web.shared.current { Web.shared.sleep(tab) } }
        }
    }

    /// Waits until the rules are in force. The engine doesn't say when, so a page of our own asks for two scripts, one that the
    /// lists block and a harmless one. The addresses are made up and end in this app: when only the harmless one arrives, it blocks.
    private func rules() async {
        let c = WKWebViewConfiguration(), check = Check()
        c.websiteDataStore = .nonPersistent()
        c.webExtensionController = controller
        c.setURLSchemeHandler(check, forURLScheme: "traevl-check")
        let view = WKWebView(frame: .zero, configuration: c)
        // with the lists turned off it would never be blocked, so after such a start the next one doesn't wait long
        let store = UserDefaults.standard, wait: Double = store.bool(forKey: "unblocked") ? 3 : store.bool(forKey: "blocked before") ? 8 : 40
        let from = Date.now, end = from.addingTimeInterval(wait)
        var blocked = false
        while !blocked, Date.now < end {
            check.asked = []
            view.loadHTMLString("<script src='/adasync.js'></script><script src='/plain.js'></script>", baseURL: URL(string: "traevl-check://x/"))
            repeat { try? await Task.sleep(for: .milliseconds(80)) } while !check.asked.contains("/plain.js") && Date.now < end
            blocked = check.asked == ["/plain.js"]
            if !blocked { try? await Task.sleep(for: .milliseconds(200)) }
        }
        log.notice("rules in force: \(blocked), after \(Date.now.timeIntervalSince(from)) s, last asked for \(check.asked.sorted().joined(separator: " "), privacy: .public)")
        store.set(!blocked, forKey: "unblocked")
        if blocked { store.set(true, forKey: "blocked before") }
    }
    private final class Check: NSObject, WKURLSchemeHandler {
        var asked: Set<String> = []
        func webView(_ view: WKWebView, start task: any WKURLSchemeTask) {
            asked.insert(task.request.url!.path())
            task.didReceive(URLResponse(url: task.request.url!, mimeType: "text/javascript", expectedContentLength: 0, textEncodingName: nil))
            task.didFinish()
        }
        func webView(_ view: WKWebView, stop task: any WKURLSchemeTask) {}
    }

    // MARK: tabs

    @discardableResult func open(_ typed: String = "", priv: Bool = false, behind: Bool = false) -> Tab {
        let tab = Tab(typed.isEmpty ? "" : Address.toURL(typed, Store.shared.searchURL), priv: priv)
        add(tab)
        if behind { wake(tab) } else { select(tab) }
        return tab
    }
    private func add(_ tab: Tab) {
        tabs.insert(tab, at: current.flatMap { tabs.firstIndex(of: $0) }.map { $0 + 1 } ?? tabs.count)
        controller.didOpenTab(tab)
        keep()
    }
    func go(_ typed: String) {
        guard let tab = current else { open(typed); return }
        let to = Address.toURL(typed, Store.shared.searchURL)
        guard let view = tab.view, let url = URL(string: to) else { tab.url = to; tab.saved = nil; tab.failed = nil; wake(tab); return }
        if tab.failed != nil { tab.failed = nil; tab.url = view.backForwardList.currentItem?.url.absoluteString ?? to }
        view.load(URLRequest(url: url))
    }
    func reload(_ tab: Tab) { if tab.failed == nil { tab.view?.reload() } else { go(tab.url) } }
    func back(_ tab: Tab) {
        if tab.failed != nil, let page = tab.view?.backForwardList.currentItem { tab.failed = nil; tab.url = page.url.absoluteString } else { tab.view?.goBack() }
    }
    func select(_ tab: Tab) {
        let before = current
        current = tab
        tab.used = .now
        wake(tab)
        controller.didActivateTab(tab, previousActiveTab: before)
        // shortcut: the eight used last stay loaded, whatever the phone's memory is. When it runs short, all but one go
        for old in tabs.filter({ $0.view != nil && $0 !== tab }).sorted(by: { $0.used > $1.used }).dropFirst(7) { sleep(old) }
        keep()
    }
    func close(_ tab: Tab) {
        guard let at = tabs.firstIndex(of: tab) else { return }
        controller.didCloseTab(tab, windowIsClosing: false)
        tabs.remove(at: at)
        tab.view?.stopLoading(); tab.view = nil; tab.watching = []
        if !tabs.contains(where: \.priv) { secret = nil }       // with the last private tab everything of it is gone
        if current === tab { current = nil; if tabs.isEmpty { open() } else { select(tabs[min(at, tabs.count - 1)]) } }
        keep()
    }
    private func sleep(_ tab: Tab) {
        guard let view = tab.view, view.cameraCaptureState == .none, view.microphoneCaptureState == .none else { return }
        if !tab.priv { tab.saved = view.interactionState as? Data }
        else if tab.priv { return }                              // it would lose what it holds
        tab.view = nil; tab.watching = []
    }

    /// A tab gets its page only when somebody looks at it.
    private func wake(_ tab: Tab) {
        guard ready, tab.view == nil, !tab.home, let url = URL(string: tab.url) else { return }
        let own = blocker.flatMap { url.scheme == $0.baseURL.scheme ? $0.webViewConfiguration : nil }
        let view = make(tab, own ?? WKWebViewConfiguration(), fresh: own == nil)
        if let saved = tab.saved { view.interactionState = saved }
        if view.backForwardList.currentItem == nil { view.load(URLRequest(url: url)) }      // new, or what was kept holds no page
    }

    private func make(_ tab: Tab, _ c: WKWebViewConfiguration, fresh: Bool) -> WKWebView {
        if fresh {
            if tab.priv { secret = secret ?? .nonPersistent(); c.websiteDataStore = secret! }
            c.webExtensionController = controller
            c.applicationNameForUserAgent = Self.name
            c.allowsInlineMediaPlayback = true
            c.mediaTypesRequiringUserActionForPlayback = .audio
            c.preferences.isElementFullscreenEnabled = true
            c.userContentController.addUserScript(WKUserScript(source: "Object.defineProperty(Navigator.prototype, 'globalPrivacyControl', { get: () => true, enumerable: true, configurable: true })", injectionTime: .atDocumentStart, forMainFrameOnly: false, in: .page))
        }
        let view = WKWebView(frame: UIScreen.main.bounds, configuration: c)
        view.navigationDelegate = self
        view.uiDelegate = self
        view.allowsBackForwardNavigationGestures = true
        view.isFindInteractionEnabled = true
        view.scrollView.refreshControl = UIRefreshControl(frame: .zero, primaryAction: UIAction { [weak view] a in view?.reload(); (a.sender as? UIRefreshControl)?.endRefreshing() })
        #if DEBUG
        view.isInspectable = true
        #endif
        tab.view = view
        tab.watching = [
            view.observe(\.url) { [weak tab] v, _ in MainActor.assumeIsolated { if let tab, tab.failed == nil, let u = v.url?.absoluteString, Address.sameSite(u, tab.url) { tab.url = u; Web.shared.changed(tab, .URL); if !v.isLoading { Web.shared.visited(tab) } } } },
            view.observe(\.title) { [weak tab] v, _ in MainActor.assumeIsolated { tab?.title = v.title ?? ""; Web.shared.changed(tab, .title); if let tab, !tab.priv { Store.shared.name(tab.url, tab.title) } } },
            view.observe(\.estimatedProgress) { [weak tab] v, _ in MainActor.assumeIsolated { tab?.progress = v.estimatedProgress } },
            view.observe(\.isLoading) { [weak tab] v, _ in MainActor.assumeIsolated { if !v.isLoading { tab?.progress = 1 }; Web.shared.changed(tab, .loading) } },
            view.observe(\.canGoBack, options: .initial) { [weak tab] v, _ in MainActor.assumeIsolated { tab?.back = v.canGoBack } },
            view.observe(\.canGoForward, options: .initial) { [weak tab] v, _ in MainActor.assumeIsolated { tab?.forward = v.canGoForward } },
        ]
        return view
    }
    private func changed(_ tab: Tab?, _ what: WKWebExtension.TabChangedProperties) { if let tab { controller.didChangeTabProperties(what, for: tab) } }
    private func visited(_ tab: Tab?) { if let tab, !tab.priv { Store.shared.visit(tab.url, tab.title); keep() } }
    private func tab(of view: WKWebView) -> Tab? { tabs.first { $0.view === view } }

    func desktop(_ tab: Tab) { tab.desktop.toggle(); tab.view?.reload() }

    /// The text of a page, or nil when it can't be read.
    func text(of tab: Tab) async -> String? {
        let got = try? await tab.view?.callAsyncJavaScript("return (document.body?.innerText ?? '').slice(0, 60000)", contentWorld: Self.world) as? String
        return got.flatMap { $0.isEmpty ? nil : $0 }
    }

    func showBlocker() { if let tab = current { blocker?.performAction(for: tab) } }
    func showLists() { if let url = blocker?.optionsPageURL { let tab = Tab(url.absoluteString, title: "uBlock Origin Lite"); add(tab); select(tab) } }

    func clearSites() async {
        for tab in tabs where tab !== current { sleep(tab); tab.saved = nil }
        let all = WKWebsiteDataStore.allWebsiteDataTypes()
        // the store of the blocker's own settings is a different one
        await WKWebsiteDataStore.default().removeData(ofTypes: all, modifiedSince: .distantPast)
        current?.view?.reload()
        say("Deleted")
    }

    func say(_ text: String, _ action: String? = nil, _ act: @escaping () -> Void = {}) { notice = Notice(text: text, action: action, act: act) }

    // MARK: the next start

    private struct Kept: Codable { var url, title: String; var state: Data?; var current: Bool }
    /// Private tabs are never written down.
    func keepNow() {
        keeping?.cancel()
        guard started else { return }
        Store.shared.write("tabs.json", tabs.filter { !$0.priv && $0.url.hasPrefix("http") }.map { Kept(url: $0.url, title: $0.title, state: $0.failed != nil ? nil : $0.view?.interactionState as? Data ?? $0.saved, current: $0 === current) })
    }
    private func keep() {
        keeping?.cancel()
        keeping = Task { try? await Task.sleep(for: .milliseconds(700)); if !Task.isCancelled { keepNow() } }
    }
    private func restore() {
        let old: [Kept] = Store.shared.read("tabs.json") ?? []
        let asked = current
        let again = old.map { ($0.current, Tab($0.url, title: $0.title, saved: $0.state)) }
        tabs.insert(contentsOf: again.map(\.1), at: 0)
        for (_, tab) in again { controller.didOpenTab(tab) }
        if let to = asked ?? again.first(where: \.0)?.1 ?? tabs.last { select(to) } else { open() }
    }
}

// MARK: - pages

extension Web: WKNavigationDelegate {
    func webView(_ view: WKWebView, decidePolicyFor action: WKNavigationAction, preferences: WKWebpagePreferences) async -> (WKNavigationActionPolicy, WKWebpagePreferences) {
        preferences.preferredContentMode = tab(of: view)?.desktop == true ? .desktop : .mobile
        if action.shouldPerformDownload { return (.download, preferences) }
        guard let url = action.request.url, let scheme = url.scheme?.lowercased() else { return (.cancel, preferences) }
        // "allow" alone opens the app of a site instead, and tells it what was opened in a private tab. Two more is WebKit's value for
        // "allow, but no app", which has no name in its interface. Firefox does the same
        if ["http", "https"].contains(scheme) { return (WKNavigationActionPolicy(rawValue: WKNavigationActionPolicy.allow.rawValue + 2) ?? .allow, preferences) }
        if ["about", "blob", "data", "webkit-extension"].contains(scheme) { return (.allow, preferences) }
        // another app only after a touch, and only on the user's word
        if action.navigationType == .linkActivated, scheme != "file", scheme != "javascript" { say("This page wants to open another app", "Open") { UIApplication.shared.open(url) } }
        return (.cancel, preferences)
    }
    func webView(_ view: WKWebView, decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        let how = (response.response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Disposition")?.lowercased() ?? ""
        return how.hasPrefix("attachment") || !response.canShowMIMEType ? .download : .allow
    }
    func webView(_ view: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) { download.delegate = self }
    func webView(_ view: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) { download.delegate = self }

    func webView(_ view: WKWebView, didCommit navigation: WKNavigation!) { guard let tab = tab(of: view) else { return }; tab.failed = nil; tab.url = view.url?.absoluteString ?? "about:blank"; changed(tab, .URL); visited(tab) }
    func webView(_ view: WKWebView, didFinish navigation: WKNavigation!) { keep() }
    func webView(_ view: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        let e = error as NSError
        // called off, or it turned into a download
        if e.domain == NSURLErrorDomain && e.code == NSURLErrorCancelled || e.domain == "WebKitErrorDomain" && [102, 204].contains(e.code) { return }
        log.notice("a page didn't load: \(e.domain, privacy: .public) \(e.code)")
        guard let tab = tab(of: view) else { return }
        if let at = e.userInfo[NSURLErrorFailingURLStringErrorKey] as? String { tab.url = at }
        tab.progress = 1
        tab.failed = switch (e.domain, e.code) {
        case (NSURLErrorDomain, NSURLErrorCannotFindHost), (NSURLErrorDomain, NSURLErrorDNSLookupFailed): "There is no site with this address. Check it for typing errors."
        case (NSURLErrorDomain, NSURLErrorNotConnectedToInternet): "The phone isn't connected to the internet."
        case (NSURLErrorDomain, NSURLErrorTimedOut): "The site didn't answer in time."
        case (NSURLErrorDomain, NSURLErrorCannotConnectToHost): "The site refused the connection."
        case (NSURLErrorDomain, -1206 ... -1200): "The site can't prove that it is what it says, so it wasn't opened. Somebody could be listening."
        case ("WebKitErrorDomain", 104): "uBlock Origin Lite blocked this page."
        default: e.localizedDescription
        }
    }
    // a page whose process ended is loaded again by WebKit, as long as webViewWebContentProcessDidTerminate isn't here
    func webView(_ view: WKWebView, respondTo challenge: URLAuthenticationChallenge) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        let space = challenge.protectionSpace
        guard [NSURLAuthenticationMethodHTTPBasic, NSURLAuthenticationMethodHTTPDigest, NSURLAuthenticationMethodNTLM].contains(space.authenticationMethod), challenge.previousFailureCount < 3 else { return (.performDefaultHandling, nil) }
        guard let tab = tab(of: view), tab === current, let given = await Dialog.signIn(space.host) else { return (.cancelAuthenticationChallenge, nil) }
        return (.useCredential, URLCredential(user: given.0, password: given.1, persistence: .forSession))
    }
}

extension Web: WKUIDelegate {
    func webView(_ view: WKWebView, createWebViewWith c: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard let from = tab(of: view) else { return nil }
        let tab = Tab("about:blank", priv: from.priv)
        add(tab)
        let made = make(tab, c, fresh: false)
        select(tab)
        return made
    }
    func webViewDidClose(_ view: WKWebView) { if let tab = tab(of: view) { close(tab) } }
    func webView(_ view: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async { _ = await window(view, frame, "says", message, no: nil) }
    func webView(_ view: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async -> Bool { await window(view, frame, "asks", message) != nil }
    func webView(_ view: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo) async -> String? { await window(view, frame, "asks", prompt, fields: [("", defaultText ?? "", false)])?.first }
    private func window(_ view: WKWebView, _ frame: WKFrameInfo, _ does: String, _ message: String, no: String? = "Cancel", fields: [(String, String, Bool)] = []) async -> [String]? {
        // a page behind the one in front can't ask: it would look as if the one in front did
        guard let tab = tab(of: view), tab === current else { return nil }
        if Date.now.timeIntervalSince(tab.closed) > 2 { tab.windows = 0 }
        tab.windows += 1
        defer { tab.closed = .now }
        // some pages open one window after another, so that nobody gets away
        return await Dialog.show("\(frame.securityOrigin.host) \(does)", message, yes: "OK", no: no, fields: fields, leave: tab.windows > 2 ? { self.close(tab) } : nil)
    }
}

extension Web: WKDownloadDelegate {
    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename name: String) async -> URL? {
        let name = name.replacingOccurrences(of: "/", with: "_")
        let base = (name as NSString).deletingPathExtension, kind = (name as NSString).pathExtension
        var to = URL.documentsDirectory.appending(path: name), n = 1
        while FileManager.default.fileExists(atPath: to.path) { n += 1; to = .documentsDirectory.appending(path: "\(base) \(n)" + (kind.isEmpty ? "" : "." + kind)) }
        say("Downloading \(name)")
        names[ObjectIdentifier(download)] = to
        return to
    }
    func downloadDidFinish(_ download: WKDownload) {
        guard let file = names.removeValue(forKey: ObjectIdentifier(download)) else { return }
        say("\(file.lastPathComponent) is in Files", "Open") { Dialog.share([file]) }
    }
    func download(_ download: WKDownload, didFailWithError error: any Error, resumeData: Data?) {
        let file = names.removeValue(forKey: ObjectIdentifier(download))
        say("\(file?.lastPathComponent ?? "The file") wasn't downloaded")
    }
}
@MainActor private var names: [ObjectIdentifier: URL] = [:]

// MARK: - what the extension asks

extension Web: WKWebExtensionControllerDelegate, WKWebExtensionWindow {
    func tabs(for context: WKWebExtensionContext) -> [any WKWebExtensionTab] { tabs }
    func activeTab(for context: WKWebExtensionContext) -> (any WKWebExtensionTab)? { current }
    func windowType(for context: WKWebExtensionContext) -> WKWebExtension.WindowType { .normal }
    func windowState(for context: WKWebExtensionContext) -> WKWebExtension.WindowState { .fullscreen }
    func isPrivate(for context: WKWebExtensionContext) -> Bool { false }
    func frame(for context: WKWebExtensionContext) -> CGRect { UIScreen.main.bounds }

    func webExtensionController(_ c: WKWebExtensionController, openWindowsFor context: WKWebExtensionContext) -> [any WKWebExtensionWindow] { [self] }
    func webExtensionController(_ c: WKWebExtensionController, focusedWindowFor context: WKWebExtensionContext) -> (any WKWebExtensionWindow)? { self }
    func webExtensionController(_ c: WKWebExtensionController, openNewTabUsing new: WKWebExtension.TabConfiguration, for context: WKWebExtensionContext) async throws -> (any WKWebExtensionTab)? {
        let tab = Tab(new.url?.absoluteString ?? "")
        add(tab); Dialog.close(); select(tab)
        return tab
    }
    func webExtensionController(_ c: WKWebExtensionController, openOptionsPageFor context: WKWebExtensionContext) async throws { Dialog.close(); showLists() }
    func webExtensionController(_ c: WKWebExtensionController, presentActionPopup action: WKWebExtension.Action, for context: WKWebExtensionContext) async throws {
        guard let popup = action.popupViewController else { return }
        popup.sheetPresentationController?.detents = [.medium(), .large()]
        popup.sheetPresentationController?.prefersGrabberVisible = true
        Dialog.top?.present(popup, animated: true)
    }
}

/// Windows of the system. Every question gets an answer, or the page would hang.
@MainActor enum Dialog {
    static var top: UIViewController? {
        var c = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.rootViewController
        while let next = c?.presentedViewController, !next.isBeingDismissed { c = next }
        return c
    }
    static func close() { if !(top is UIAlertController) { top?.dismiss(animated: true) } }
    static func share(_ what: [Any]) {
        let sheet = UIActivityViewController(activityItems: what, applicationActivities: nil)
        sheet.popoverPresentationController?.sourceView = top?.view
        top?.present(sheet, animated: true)
    }
    /// What was written, or nil when the user said no.
    static func show(_ title: String, _ message: String?, yes: String, no: String?, fields: [(String, String, Bool)] = [], leave: (() -> Void)? = nil) async -> [String]? {
        guard let top else { return nil }
        return await withCheckedContinuation { done in
            let box = UIAlertController(title: title, message: message, preferredStyle: .alert)
            for (hint, text, secret) in fields { box.addTextField { $0.placeholder = hint; $0.text = text; $0.isSecureTextEntry = secret } }
            if let no { box.addAction(UIAlertAction(title: no, style: .cancel) { _ in done.resume(returning: nil) }) }
            box.addAction(UIAlertAction(title: yes, style: .default) { [weak box] _ in done.resume(returning: box?.textFields?.map { $0.text ?? "" } ?? []) })
            if let leave { box.addAction(UIAlertAction(title: "Close this tab", style: .destructive) { _ in done.resume(returning: nil); leave() }) }
            top.present(box, animated: true)
            if box.presentingViewController == nil { done.resume(returning: nil) }     // something else is just coming or going
        }
    }
    static func signIn(_ host: String) async -> (String, String)? {
        await show("Sign in to \(host)", nil, yes: "Sign in", no: "Cancel", fields: [("User name", "", false), ("Password", "", true)]).map { ($0[0], $0[1]) }
    }
}

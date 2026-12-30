import QtQuick
import QtWebEngine
import traevl

// One tab. It rests while hidden: first frozen, and after a while its memory is freed.
WebEngineView {
    id: page
    required property int index
    required property string start      // where to go once the tab is first shown
    required property var win
    required property string job       // the key of the agent's job it belongs to, or nothing
    property bool lent: false          // the user's own tab that a job may use until it ends
    property bool peeking: false       // an agent works in it: it runs and is drawn behind the page the user sees
    readonly property string address: Store.honest(url.toString() || start)
    readonly property bool home: address === ""
    readonly property int zoom: (Lib.keeps ? Cfg.v.zooms : win.zooms)[win.hostOf(address)] ?? Cfg.v.zooms[win.hostOf(address)] ?? Cfg.v.zoom
    property bool seen: false          // an agent's tab that the user has been on
    property Item from                 // the tab to go back to when this one closes
    property Item opener               // the tab whose link opened it in the background
    property bool stayed: false        // an agent wanted to leave this page, but the user has written something on it
    property bool resting: false
    property bool old: false
    property real used: 0              // when it was last looked at
    property bool recent: true         // one of the tabs used last, they stay loaded
    property bool unloaded: false      // its memory is freed until it is shown again
    // Back and Forward from last time: the engine can't load a list of its own, so the addresses around it are kept here
    property var older: []
    property var newer: []
    property bool jumping: false       // on the way to one of them
    readonly property bool canBack: canGoBack || older.length > 0
    readonly property bool canAhead: canGoForward || newer.length > 0 && !canGoBack   // a new page ends the way forward
    readonly property bool asleep: !home && (lifecycleState === WebEngineView.LifecycleState.Discarded || url.toString() === "")
    property bool typed: false         // something is written in it, so its memory stays
    property bool crashed: false
    property bool arrived: false       // the page really loaded, so it belongs in the history
    property var badCert: null         // {host, why, can} when the site can't prove who it is, {host, listed, can} when the filters name it
    property string heading            // the address being opened
    property string asked              // the same before any redirect
    property bool framed: false        // something inside the page has asked for another program
    property string words              // what was typed to get here
    property string guessed            // a host that was typed without http or https in front, so https is only our guess
    property bool refused: false       // by the filters
    property bool broken: false        // an error page is shown instead of the site
    property var fail: null            // {code, name, url} of what went wrong then. It stays until something else comes, not only until it is asked for
    property bool asking: false
    onLoadProgressChanged: if (asking && loadProgress > 10) { asking = false; fail = null }    // 10 is the start, more is an answer
    property var before: null          // what was there when a load began, a download brings it back
    property int agentId: 0            // how an AI agent calls this tab, see Agent.qml
    property var parts: ({})           // the pages inside this page that an agent has seen, by the letters of their refs
    readonly property bool awake: win.staysAwake(address)   // the user wants this site to run all the time
    property bool readable: false      // there is an article on it
    property bool reading: false       // and only that is shown
    property string leaving: ""        // asked whether it may close: this "tab" or "all" of them
    property int loads: 0              // which document it is: an answer about one doesn't hold for the next
    property real came: 0              // when this page appeared
    property string trusting           // the site the user wants to open anyway, for one load
    property var going                 // the request of an agent that led here
    signal menu(var request)

    profile: win.webProfile
    readonly property bool beside: win.split && win.inPair(page)   // two pages share the window, and it is one of them
    readonly property bool shown: (index === win.current || beside) && !win.place && !home
    visible: shown || (peeking && !home)
    z: index === win.current || beside ? 0 : -1
    enabled: index === win.current || beside     // the mouse and the keys are the user's
    onActiveFocusChanged: if (activeFocus && beside && index !== win.current) win.select(index)
    zoomFactor: zoom / 100
    // pages without colours of their own expect white
    backgroundColor: "#ffffff"
    lifecycleState: visible || leaving || awake || uploads || !cold && !unloaded || !Cfg.v.freeze ? WebEngineView.LifecycleState.Active
        : Math.min(recommendedState, unloaded ? WebEngineView.LifecycleState.Discarded : WebEngineView.LifecycleState.Frozen)

    settings.localContentCanAccessFileUrls: trusted
    property bool trusted: false       // a page on this computer that may use other files, see trusts() in Main.qml
    settings.webRTCPublicInterfacesOnly: Cfg.v.hideIp
    settings.fullScreenSupportEnabled: true
    settings.forceDarkMode: Cfg.v.forceDark
    settings.autoLoadImages: Cfg.v.images
    settings.javascriptEnabled: Cfg.v.javascript
    settings.playbackRequiresUserGesture: !Cfg.v.autoplay
    // what a page has at its beginning counts for fingers and wheels, what it has now counts for keys
    // shortcut: after a change from mouse to touchpad or back, open pages keep the old way until they go to another site
    settings.scrollAnimatorEnabled: Cfg.v.smoothScroll && (!win.touchpad || win.keying && !loading)
    settings.pdfViewerEnabled: Cfg.v.pdf
    settings.pluginsEnabled: Cfg.v.pdf
    settings.readingFromCanvasEnabled: Cfg.v.canvas
    settings.dnsPrefetchEnabled: Cfg.v.dnsPrefetch
    settings.screenCaptureEnabled: Cfg.v.askScreen
    settings.focusOnNavigationEnabled: index === win.current

    // Pages do little while they are hidden: lists don't fill and pictures don't load. So it stays awake between two steps.
    function peek() { peeking = true; unpeek.restart() }
    Timer { id: unpeek; interval: 20000; onTriggered: page.peeking = false }
    function wake() { if (start && url.toString() === "") url = start }
    /// All pages of this tab in order, and which of them is open.
    function trail() {
        const list = history.items, count = jumping ? 0 : list.rowCount(), own = []
        let at = 0
        for (let i = 0; i < count; i++) {
            const row = list.index(i, 0)
            own.push(String(list.data(row, 256)))     // QWebEngineHistoryModel::UrlRole and OffsetRole
            if (list.data(row, 258) === 0) at = i
        }
        return { pages: [...older, ...(count ? own : [address]), ...(count > 1 ? [] : newer)], at: older.length + at }
    }
    function step(by) {
        if (by < 0 ? canGoBack : canGoForward) { by < 0 ? goBack() : goForward(); return }
        const all = trail(), to = all.at + by
        if (by < 0 ? canBack : canAhead) jump(to)
    }
    /// To any page of the trail.
    function jump(to) {
        const all = trail(), first = older.length, count = jumping ? 0 : history.items.rowCount()
        if (!all.pages[to] || to === all.at) return
        if (to >= first && to < first + count) { goBackOrForward(to - all.at); return }
        older = all.pages.slice(0, to)
        newer = all.pages.slice(to + 1)
        jumping = true
        url = all.pages[to]
    }
    /// Without an address everything but the open page.
    function forget(address) {
        const all = trail()
        if (address && !all.pages.includes(address)) return
        // the engine can only forget everything, so the pages around this one move into our own lists
        older = address ? all.pages.slice(0, all.at).filter(p => p !== address) : []
        newer = address ? all.pages.slice(all.at + 1).filter(p => p !== address) : []
        history.clear()
    }
    /// The user closes it. A page with something unsaved objects, and one that doesn't answer may have something too.
    function leave(what, then) {
        if (leaving) { then?.("it is closing already"); return }
        leaving = what
        late = false
        told = then ?? null
        patience.restart()
        triggerWebAction(WebEngineView.RequestClose)
    }
    // The tab was opened by a link to a file. Without any page in it there is nothing to show
    readonly property alias onlyFor: fruitless
    Timer { id: fruitless; interval: 400; onTriggered: if (!page.loading && !page.older.length && !page.job && page.history.items.rowCount() === 0 && page.win.tabs.count > 1) page.win.closeTab(page.index) }
    property bool late: false          // it didn't answer in time, so a yes that still comes counts for nothing
    property var told: null            // who wants to know, when it isn't the window
    function answered(why, gone) { const what = leaving, then = told; leaving = ""; told = null; patience.stop(); if (then) { then(why); win.settle(page, why) } else if (!gone) win.leaves(page, what, why) }
    Timer { id: patience; interval: 3000; onTriggered: page.late = true, page.answered("This page doesn't answer, so something on it may not be saved") }
    /// Where may the page stop, if it shows one thing at a time? `on`: down or to the right. Null where nothing moves to that side and the site doesn't use the swipe itself
    // shortcut: only the page itself is asked, not a frame inside it; ask the frame under the fingers when a site needs it
    function askStops(at, across, on, then) {
        if (home) return
        const turn = ++swipes, zoomed = zoomFactor
        unused = () => then(null)
        mainFrame.runJavaScript(`((x, y, across, on) => {
            const root = document.scrollingElement, px = v => parseFloat(v) || 0
            const [from, to, far, room, pos] = across ? ["left", "right", "scrollWidth", "clientWidth", "scrollLeft"] : ["top", "bottom", "scrollHeight", "clientHeight", "scrollTop"]
            const name = side => side[0].toUpperCase() + side.slice(1)
            let box = document.elementFromPoint(x, y), held = false    // the site doesn't want swipes at its edges to do anything
            while (box?.shadowRoot?.elementFromPoint(x, y) && box.shadowRoot.elementFromPoint(x, y) !== box) box = box.shadowRoot.elementFromPoint(x, y)
            for (; box; box = box.assignedSlot ?? box.parentElement ?? box.getRootNode().host) {
                const css = getComputedStyle(box === root ? document.documentElement : box), most = box[far] - box[room], first = across && css.direction === "rtl" ? -most : 0
                const moves = box === root || /auto|scroll/.test(across ? css.overflowX : css.overflowY)
                if ((moves || box === document.body) && (across ? css.overscrollBehaviorX : css.overscrollBehaviorY) !== "auto") held = true
                if (most < 2 || !moves) continue
                const now = box[pos] - first
                if (on ? now > most - 1 : now < 1) continue    // what is around it moves instead
                if (!(across ? /^(x|both|inline) mandatory/ : /^(y|both|block) mandatory/).test(css.scrollSnapType)) return []
                let level = [box], items = []
                while (!items.length && level.length && level.length < 500) {
                    level = level.flatMap(e => [...e.children])
                    items = level.map(e => [e, getComputedStyle(e)]).filter(([e, c]) => c.scrollSnapAlign !== "none")
                }
                const size = box[room], start = (box === root ? 0 : box.getBoundingClientRect()[from] + box["client" + name(from)]) + px(css["scrollPadding" + name(from)])
                const end = start - px(css["scrollPadding" + name(from)]) + size - px(css["scrollPadding" + name(to)])
                const all = items.map(([e, c]) => {
                    const r = e.getBoundingClientRect(), a = r[from] - px(c["scrollMargin" + name(from)]), b = r[to] + px(c["scrollMargin" + name(to)]), how = c.scrollSnapAlign.split(" ")
                    const align = how[across ? how.length - 1 : 0]
                    return { long: b - a, one: c.scrollSnapStop === "always", at: align === "none" ? null : align === "end" ? b - end : align === "center" ? (a + b - start - end) / 2 : a - start }
                }).filter(i => i.at !== null)
                // several small things go past at once, and something longer than the window has to be read
                if (all.some(i => i.long > size + 1) || !all.some(i => i.one || i.long > size / 2)) return []
                return all.map(i => Math.max(-now, Math.min(most - now, i.at)))
            }
            // a map would take the swipe for itself, which shows after everybody has heard of it
            if (across && !held) addEventListener("wheel", e => setTimeout(() => { if (!e.defaultPrevented) console.log(${JSON.stringify(mark + "unused" + turn)}) }), { capture: true, passive: true, once: true })
            return []
        })(${at.x / zoomed}, ${at.y / zoomed}, ${across}, ${on})`, WebEngineScript.ApplicationWorld, found => { if (turn === page.swipes && found?.length) then(found.map(px => px * zoomed)) })
    }
    property int swipes: 0
    property var unused: null
    /// Before it rests: is something written on it, also in the pages inside it, where many editors are?
    function rest() {
        old = typed = unloaded = false
        if (url.toString() === "") return
        const turn = ++rests, open = [], add = frame => { open.push(frame); for (const f of frame.children) add(f) }
        add(mainFrame)
        waiting = open
        // a world of its own, so the page can't change what we ask
        // through the frame: the same call on the view crashes when its tab closes before the answer comes
        for (const frame of open.slice()) frame.runJavaScript(`[...document.querySelectorAll("input,textarea")].some(e => e.type !== "hidden" && (/^(checkbox|radio)$/.test(e.type) ? e.checked !== e.defaultChecked : e.value !== e.defaultValue))
            || [...document.querySelectorAll("select")].some(e => { const all = [...e.options], first = all.filter(o => o.defaultSelected).pop() ?? (e.size > 1 ? null : all.find(o => !o.disabled)); return e.multiple ? all.some(o => o.selected !== o.defaultSelected) : e.selectedIndex !== (first?.index ?? -1) })
            || document.designMode === "on" || !!document.querySelector("[contenteditable]:not([contenteditable=false])")`, WebEngineScript.ApplicationWorld, answer => {
            if (page.visible || turn !== page.rests) return
            if (answer) page.typed = true
            page.waiting = page.waiting.filter(f => f !== frame)
            if (!page.waiting.length) page.lie()
        })
        hush.restart()
    }
    /// The job was stopped, and nothing it has started here goes on.
    function halt() { peeking = false; if (visible) return; rest(); cold = true }
    property int rests: 0
    property var waiting: []           // the parts that haven't said yet
    function lie() { hush.stop(); resting = true; cool.restart(); if (Cfg.v.sleep) nap.restart() }
    // shortcut: files dropped onto a page aren't noticed, until the engine tells
    property bool uploads: false       // it was given a file, which may take longer than the tab is looked at
    property bool cold: false          // hidden for a while, so it stops. Not at once: an upload or a chat may still be going on
    Timer { id: cool; interval: Cfg.v.freezeAfter * 60000; onTriggered: page.cold = true }
    Timer { id: hush; interval: 2000; onTriggered: if (!page.visible) { if (page.waiting.some(f => f.isValid)) page.typed = true; page.lie() } }
    function free() { if (resting && !typed && !awake) unloaded = true }
    function settle() { if (resting && old && !recent && !typed && !awake) unloaded = true }
    onOldChanged: settle()
    onRecentChanged: settle()
    onAwakeChanged: if (awake) unloaded = false; else settle()
    onAsleepChanged: win.tabs.setProperty(index, "asleep", asleep)
    readonly property bool paused: lifecycleState === WebEngineView.LifecycleState.Frozen
    onPausedChanged: win.tabs.setProperty(index, "paused", paused)
    onVisibleChanged: if (visible) { wake(); resting = old = unloaded = cold = false; nap.stop(); cool.stop() } else { if (isFullScreen) triggerWebAction(WebEngineView.ExitFullScreen); rest() }
    Timer { id: nap; interval: Cfg.v.sleep * 60000; onTriggered: page.old = true }
    // a tab that was opened in the background has never been hidden, so it goes to rest once it has loaded
    // shortcut: the engine says neither whether a file was chosen nor when it has arrived
    Timer { id: sent; interval: 7200000; onTriggered: page.uploads = false }
    Timer { id: calm; interval: 2000; onTriggered: if (!page.visible && !page.resting && !page.loading) { if (page.win.agent?.acting) restart(); else page.rest() } }

    /// Mail, phone calls, games: another program, with whatever the site tells it.
    function outside(to) { return !/^(https?|file|about|blob|data|javascript|view-source|devtools|chrome[\w-]*|qrc):/i.test(to) }
    function offer(to, own) {
        if (!shown || !own && framed) return
        if (!own) framed = true     // an advert could go on for ever
        win.elsewhere(`Something on ${win.host() || "this page"} wants to open another program: ${to.slice(0, 80)}`, to)
    }

    // --- filters ---
    onNavigationRequested: request => {
        const to = request.url.toString()
        if (outside(to)) {
            request.reject()
            offer(to, request.isMainFrame)     // which frame would leave, not which one asked for it
            return
        }
        if (request.isMainFrame) { heading = request.url.toString(); trusted = win.trusts(heading); refused = false; if (request.navigationType !== WebEngineNavigationRequest.RedirectNavigation) asked = heading; win.shield(heading, false) }
    }
    readonly property string mark: win.signFor(url.toString())
    Connections {
        target: page.win.blocker
        function onStandIn(top, url, code) {
            if (page.win.hostOf(top) === page.win.hostOf(page.url.toString())) page.mainFrame.runJavaScript(`document.dispatchEvent(new CustomEvent(${JSON.stringify(page.mark)}, { detail: { url: ${JSON.stringify(url)}, run() { ${code}\n } } }))`, WebEngineScript.MainWorld, () => {})
        }
        function onRefused(url) { if (url === page.heading) page.refused = true, page.badCert = { host: page.win.hostOf(url), listed: true, can: true } }
    }
    onJavaScriptConsoleMessage: (level, message) => {
        if (win.logins.hear(page, message)) return
        if (message === mark + "unused" + swipes) { unused(); return }
        if (message.startsWith(mark + "hide")) {
            const rules = win.blocker.hide(url.toString(), message.slice(mark.length + 4))
            if (rules !== "[]") mainFrame.runJavaScript(`self.shieldHide?.(${rules})`, WebEngineScript.ApplicationWorld, () => {})   // without the function the world is ignored
        }
    }

    property real titled: 0
    onTitleChanged: if (title) { titled = Date.now(); win.tabs.setProperty(index, "title", title); renamed() }
    onIconChanged: if (icon.toString()) { win.tabs.setProperty(index, "favicon", icon.toString()); renamed() }
    /// Only at first: a title that counts the seconds would be written to the disk for ever.
    function renamed() { if (arrived && Date.now() - came < 10000) visited.start() }
    // not in onUrlChanged: `address` would still be the one before
    onAddressChanged: { crashed = false; if (reading && bare(address) !== article) { reading = false; mainFrame.runJavaScript("globalThis.reader?.close(true)", WebEngineScript.ApplicationWorld, () => {}) } came = Date.now(); glance.restart(); win.addressChanged(page); win.keepSession(); if (!url.toString().startsWith(iconHost())) win.tabs.setProperty(index, "favicon", "") }
    onLoadingChanged: load => {
        asking = load.status === WebEngineView.LoadStartedStatus
        if (!asking) {
            trusting = ""
            if (jumping) { history.clear(); jumping = false }    // the page that was left is in `older` or `newer`
            if (!visible && !resting) calm.restart()
        }
        if (load.status === WebEngineView.LoadFailedStatus) {
            broken = true
            // "Open only encrypted pages" asked for https and there is none
            if (Cfg.v.https && !badCert && /^http:/.test(asked) && /^https:/.test(load.url.toString())) badCert = { host: win.hostOf(asked), plain: true, can: true }
            // it answers, but not like that, or not at all
            else if (guessed && !badCert && load.url.toString().startsWith("https:") && win.hostOf(load.url.toString()) === guessed && [-100, -101, -102, -107, -113, -118].includes(load.errorCode)) badCert = { host: guessed, plain: true, guessed: true, can: true }
            else if (guessed && load.errorCode === -105) badCert = { host: guessed, plain: true, missing: true }   // node.js looks like an address too
            fail = badCert || load.errorCode >= 0 ? null : { code: load.errorCode, name: load.errorString, url: load.url.toString() }    // above 0 the site has a page of its own for it
        } else if (load.isErrorPage) return
        else if (load.status === WebEngineView.LoadStartedStatus) {
            loads++
            uploads = framed = false
            win.dropAsks(page)
            before = { badCert, broken, arrived }
            arrived = broken = false
            if (!refused) badCert = null    // the refusal can come before or after this
        } else if (load.status === WebEngineView.LoadSucceededStatus) {
            fail = null; guessed = ""; arrived = true; came = Date.now(); visited.restart(); glance.restart()
            if (!trusted && /^file:/.test(url.toString())) mainFrame.runJavaScript(`[...document.querySelectorAll("link[rel~=stylesheet],script[src],img[src]")].map(e => e.href || e.src).some(to => /^file:/.test(to) && to !== location.href)`, WebEngineScript.ApplicationWorld, needs => { if (needs && shown) win.offerFiles(page) })
        }
        else if (before && !badCert) { badCert = before.badCert; broken = before.broken; arrived = before.arrived }
    }
    onCertificateError: error => {
        const host = win.hostOf(error.url.toString()), at = siteOf(error.url.toString())
        // the engine remembers it for this certificate only, another bad one asks again
        if (error.isMainFrame && error.overridable && trusting === at) { trusting = ""; win.main.risky = [...win.risky, host]; error.acceptCertificate(); return }
        error.rejectCertificate()
        if (error.isMainFrame) badCert = { host, at, why: error.description, can: error.overridable }
    }
    // the developer tools show them, here they only bring news of sign-in forms
    onLinkHovered: url => { if (shown) win.linkUnder = Store.honest(url.toString()) }
    onRecentlyAudibleChanged: win.tabs.setProperty(index, "audible", recentlyAudible)
    onAudioMutedChanged: win.tabs.setProperty(index, "muted", audioMuted)
    Timer { id: visited; interval: 700; onTriggered: { if (!page.job || page.lent || page.shown) Lib.visit(page.url.toString(), page.title, page.icon.toString()); page.win.keepSession() } }
    // is there an article? Some sites change the page without loading a new one
    Timer { id: glance; interval: 600; onTriggered: if (!page.home && !page.job && page.arrived) page.mainFrame.runJavaScript(Store.reader(""), WebEngineScript.ApplicationWorld, r => { page.readable = !!r?.[0] || !!r?.[1]; page.reading = !!r?.[1] }) }
    function read() {
        const look = { scheme: Cfg.light ? "light" : "dark", back: Cfg.bg.toString(), text: Cfg.text.toString(), soft: Cfg.text2.toString(), accent: Cfg.accent.toString(), line: Cfg.line.toString(), box: Cfg.surface.toString(), font: JSON.stringify(Cfg.v.font) + ", sans-serif" }
        mainFrame.runJavaScript(Store.reader(JSON.stringify(look)), WebEngineScript.ApplicationWorld, r => {
            reading = r === "open"
            article = bare(address)
            if (!r) { readable = false; win.say("There is no article to read on this page") }
        })
    }
    property string article            // where the one that is shown came from
    function bare(address) { return address.replace(/#.*/, "") }
    property string site: siteOf(start)
    function siteOf(address) { return (address.match(/^\w+:\/\/[^/]+/) ?? [""])[0] }
    function iconHost() { const old = site; site = siteOf(url.toString()); return old || site }

    onNewWindowRequested: request => {
        const to = request.requestedUrl.toString()
        if (to && outside(to)) { offer(to, request.userInitiated); return }    // it needs no tab
        const own = job ? win.agent?.find(job) : null, theirs = shown && !(own?.busy && !own.question && win.agent.free(own))   // the user pressed it, for a sign-in perhaps
        if (job && (peeking || own?.open)) {   // the tab belongs to the job, whoever opens it
            // a page that keeps opening more
            if (!own || !theirs && (own.fresh.filter(o => o.from === page && !o.theirs).length >= 3 || win.agentTabs(job) >= 20)) return
            const tab = win.openFor(job, "")
            request.openIn(tab)
            void tab.devToolsId
            own.fresh = [...own.fresh, { tab, from: page, theirs }]
            if (theirs) { tab.audioMuted = false; win.select(tab.index) }
        } else if (request.userInitiated || Cfg.v.popups) {
            const beside = request.destination === WebEngineNewWindowRequest.InNewWindow ? win.another() : null     // Shift and a click
            const tab = beside ? beside.view : win.open("", request.destination === WebEngineNewWindowRequest.InNewBackgroundTab, true)
            request.openIn(tab)
            // reading this starts the tab on its own. The engine would tie it to this one, and then neither ever rests
            void tab.devToolsId
        } else win.blocked(to)
    }
    onWindowCloseRequested: if (late) late = false; else answered("")
    onFullScreenRequested: request => {
        if (!shown) { request.reject(); return }
        request.accept()
        win.filled(request.toggleOn ? win.host() || "This page" : "")   // it could draw a browser of its own there
    }
    onPermissionRequested: permission => win.askPermission(permission, !!job && !shown, page)
    // what a page behind the user's back wants to show must not land in front of them
    onJavaScriptDialogRequested: request => {
        if (late && request.type === JavaScriptDialogRequest.DialogTypeBeforeUnload) { late = false; request.accepted = true; request.dialogReject(); return }   // the user has been told already
        if (leaving && request.type === JavaScriptDialogRequest.DialogTypeBeforeUnload) {
            request.accepted = true
            request.dialogReject()
            answered("Something you wrote on this page may not be saved")
            return
        }
        if (!job || shown) return
        request.accepted = true
        const mine = lent || seen      // what the user wrote there isn't the agent's to throw away
        if (request.type !== JavaScriptDialogRequest.DialogTypeBeforeUnload || mine) request.dialogReject(); else request.dialogAccept()
        if (request.type === JavaScriptDialogRequest.DialogTypeBeforeUnload && mine) stayed = true
    }
    onFileDialogRequested: request => { if (!job || shown) { uploads = true; sent.restart(); return } request.accepted = true; request.dialogReject() }
    onAuthenticationDialogRequested: request => { if (!job || shown) return; request.accepted = true; request.dialogReject() }
    property WebEngineWebAuthUxRequest keyRequest   // a site waits for a security key, see KeyBar
    onWebAuthUxRequested: request => { if (job && !shown) request.cancel(); else keyRequest = request }
    onDesktopMediaRequested: request => request.selectScreen(request.screensModel.index(0, 0))
    onContextMenuRequested: request => { request.accepted = true; menu(request) }
    onPrintRequested: if (shown) win.offerPrint(page)
    onPdfPrintingFinished: (path, ok) => ok ? win.elsewhere("Saved as PDF in your downloads", path) : win.say("The page couldn't be saved as PDF")
    onFindTextFinished: result => win.found(result)
    onRenderProcessTerminated: (status, code) => { if (status !== WebEngineView.NormalTerminationStatus) crashed = true }
}

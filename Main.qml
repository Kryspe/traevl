import QtCore
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import QtQuick.Layouts
import QtWebEngine
import traevl

ApplicationWindow {
    id: win
    width: 1400
    height: 900
    minimumWidth: 560
    minimumHeight: 400
    visible: true
    // without FramelessWindowHint Qt draws a title bar of its own on desktops that tile windows
    flags: Cfg.v.titleBar === "off" || (Cfg.v.titleBar === "auto" && Store.tiling()) ? Qt.Window | Qt.FramelessWindowHint : Qt.Window
    visibility: full || wide ? Window.FullScreen : Window.AutomaticVisibility
    color: Cfg.bg
    title: (view && !view.home && view.title ? view.title : "New tab") + (Cfg.priv ? " (private)" : "")

    readonly property var browserWindow: win   // for parts that have a `win` of their own
    // The first window has the engine, the filters, the downloads and the agents. Those opened after it have only their own tabs
    // and borrow the rest. When the first one is closed before the others it only hides.
    property var root: null
    readonly property var main: root ?? win
    property var others: []            // only the first one knows them, and which one was used last
    property var last: win
    // whoever comes back to a window clicks where they are used to: a question that waited there must be read first
    onActiveChanged: if (active) { main.last = win; askBar.since = warning.since = toast.since = Date.now() }
    function anyActive() { return windows().some(w => w.active) }
    readonly property bool mine: active || !main.others.length     // the keys go to one window only
    function windows() { return [main, ...main.others] }
    function allPages() { const all = []; for (const w of windows()) for (let i = 0; i < w.tabs.count; i++) all.push(w.pageAt(i)); return all }
    function come() { main.last = win; visible = true; raise(); requestActivate() }
    /// One more window with these tabs, or a new one.
    function another(list) {
        if (root) return root.another(list)
        const part = Qt.createComponent(Qt.resolvedUrl("Main.qml")), w = part.createObject(null, { root: win })
        if (!w) { console.error(part.errorString()); return null }
        others = [...others, w]
        if (list?.length) w.fill(list); else w.newTab()
        return w
    }
    property int current: 0
    property WebTab view: null
    readonly property bool full: view?.isFullScreen ?? false   // a page (a video) asked for the whole screen
    property bool wide: false          // the user did
    property bool peek: false          // the mouse is at the top edge then, so the toolbar shows
    readonly property bool bare: full || (wide && !peek)
    property bool sidePeek: false      // the same at the side, while the sidebar is hidden
    // two pages next to each other. They stay a pair while the user looks at other tabs
    property var pair: null            // {left, right}
    property real cut: 0.5             // how much of the width the left one has
    readonly property bool split: !!pair && !place && !full && (view === pair.left || view === pair.right)
    function inPair(page) { return !!pair && !!page && (pair.left === page || pair.right === page) }
    /// Next to the page that is open. Without `page` the tab used last before this one.
    function sideBySide(page) {
        if (!page) {
            for (let i = 0; i < tabs.count; i++) { const p = pageAt(i); if (p !== view && !p.home && !p.job && inSpace(i) && (!page || p.used > page.used)) page = p }
            if (!page) { say("Open a second page first"); return }
        }
        if (view.home || page === view) return
        place = ""
        pair = { left: view, right: page }
        page.used = Date.now()
        page.wake()
        rankTabs()
        keepSession()
    }
    function alone() { pair = null; keepSession() }
    property string place: ""          // our own page over the tabs: settings, bookmarks, history, downloads, welcome
    property string placeBefore: ""
    onPlaceChanged: {
        if (place) clearView()
        // however the welcome page is left, what was chosen there holds from the first page on
        if (placeBefore === "welcome" && Cfg.needsRestart) { Cfg.set("welcomed", true); Qt.callLater(restart) }
        placeBefore = place
    }
    property string settingsPage: ""
    property bool asking: false
    property string askPart: "ask"    // or "agents"
    property var drafts: ({})          // what is written there but not sent, also while it is closed
    property bool finding: false
    property var reading: null         // {page}: a question waits for its text
    readonly property bool thinking: aiObject.busy || !!reading
    property string linkUnder: ""      // where the link under the mouse leads
    property var risky: root ? root.risky : []             // hosts opened in spite of a bad certificate
    readonly property bool distrusted: !!view?.badCert && !view.badCert.listed && !view.badCert.plain || risky.includes(host())
    property bool inspecting: false
    // for Glide in src/webengine.h: what was used last to scroll, and whether pages may glide
    property bool touchpad: Cfg.first.touchpad
    onTouchpadChanged: Cfg.set("touchpad", touchpad)
    property bool keying: false
    readonly property bool glides: Cfg.v.smoothScroll
    property list<real> stops          // where the page under the fingers may come to rest, in px from where it is
    property bool turns: false         // two fingers to the side go back or forward here
    property real turning: 0           // how much of the way they have come
    property bool turnsOn: false       // they pull the page to the left
    property var turnsPage: null
    readonly property bool turnsBack: turnsOn === (Cfg.v.swipe === "flipped")
    function turned(far) { const page = turnsPage; if (far) page?.step(turnsBack ? -1 : 1); turns = false; turning = 0 }
    function swiping(x, y, across, on) {
        stops = []
        turns = false
        turning = 0
        const page = (split ? [pair.left, pair.right] : [view]).find(p => p && p.visible && p.contains(p.mapFromItem(null, x, y)))
        page?.askStops(page.mapFromItem(null, x, y), across, on, found => {
            if (found) { if (glides) stops = found; return }
            if (!across || Cfg.v.swipe === "off") return
            turnsPage = page
            turnsOn = on
            turns = turnsBack ? page.canBack : page.canAhead
        })
    }
    property bool capturing: false     // the settings are waiting for a new shortcut
    property var webProfile: root ? root.webProfile : null
    property var closed: root ? root.closed : []
    property var lastTabs: []
    property var downloads: root ? root.downloads : []
    property var asks: []              // permissions that sites want
    readonly property int running: downloads.filter(d => d.state === WebEngineDownloadRequest.DownloadInProgress).length
    readonly property alias tabs: tabList
    readonly property alias ai: aiObject
    readonly property alias chat: chatList
    readonly property var blocker: root ? root.blocker : blockerObject
    readonly property var agent: root ? null : agentLoader.item   // only while an AI agent may use the browser
    property int agentIds: 0           // the last number it gave to a tab
    readonly property string agentHook: agent?.hook ?? ""
    onAgentHookChanged: loadScripts()
    readonly property alias logins: loginBar

    readonly property var actions: [
        { id: "newTab", name: "New tab", keys: "Ctrl+T", run: newTab },
        { id: "window", name: "New window", keys: "Ctrl+N", run: () => another() },
        { id: "closeTab", name: "Close tab", keys: "Ctrl+W", run: () => uncover() || askClose(current) },
        { id: "reopen", name: "Reopen closed tab", keys: "Ctrl+Shift+T", run: reopen },
        { id: "nextTab", name: "Next tab", keys: "Ctrl+Tab", more: ["Ctrl+PgDown"], run: () => cycle(1) },
        { id: "previousTab", name: "Previous tab", keys: "Ctrl+Shift+Tab", more: ["Ctrl+PgUp"], run: () => cycle(-1) },
        { id: "address", name: "Go to the address field", keys: "Ctrl+L", more: ["Alt+D", "F6"], run: focusAddress },
        { id: "search", name: "Search the web", keys: "Ctrl+K", run: focusAddress },
        { id: "back", name: "Back", keys: "Alt+Left", run: () => uncover() || view.step(-1) },
        { id: "forward", name: "Forward", keys: "Alt+Right", run: () => uncover() || view.step(1) },
        { id: "reload", name: "Reload", keys: "Ctrl+R", more: ["F5"], run: () => uncover() || reload() },
        { id: "reloadAll", name: "Reload without cache", keys: "Ctrl+Shift+R", more: ["Ctrl+F5"], run: () => uncover() || view.reloadAndBypassCache() },
        { id: "ask", name: "Ask AI", keys: "Ctrl+J", run: () => asking && askPart === "ask" ? hideAsk() : showAsk() },
        { id: "agents", name: "Agents", keys: "Ctrl+Shift+J", run: () => asking && askPart === "agents" ? hideAsk() : showAsk("agents") },
        { id: "find", name: "Find on this page", keys: "Ctrl+F", run: find },
        { id: "findNext", name: "Find the next one", keys: "F3", more: ["Ctrl+G"], run: () => finding ? view.findText(findBox.text) : find() },
        { id: "findPrevious", name: "Find the one before", keys: "Shift+F3", more: ["Ctrl+Shift+G"], run: () => finding ? view.findText(findBox.text, WebEngineView.FindBackward) : find() },
        { id: "bookmark", name: "Bookmark this page", keys: "Ctrl+D", run: mark },
        { id: "reader", name: "Read without distractions", keys: "Ctrl+Alt+R", run: () => { if (!view.home) view.read() } },
        { id: "logins", name: "Fill in a login", keys: "Ctrl+Shift+L", run: () => logins.show("keys") },
        { id: "bookmarks", name: "Bookmarks", keys: "Ctrl+Shift+O", run: () => show("bookmarks") },
        { id: "history", name: "History", keys: "Ctrl+H", run: () => show("history") },
        { id: "downloads", name: "Downloads", keys: "Ctrl+Shift+Y", run: () => show("downloads") },
        { id: "settings", name: "Settings", keys: "Ctrl+,", run: () => settings("") },
        { id: "split", name: "Two pages side by side", keys: "Ctrl+Alt+S", run: () => split ? alone() : sideBySide() },
        { id: "space", name: "Next workspace", keys: "Ctrl+Alt+W", run: () => spaces.length ? goSpace(spaces[(spaces.findIndex(s => s.id === space) + 1) % spaces.length].id) : Cfg.priv || spaceEditor.edit(null) },
        { id: "sidebar", name: "Show or hide the sidebar", keys: "Ctrl+B", run: () => toggleSide() },
        { id: "private", name: "New private window", keys: "Ctrl+Shift+P", run: () => Store.private_window("") },
        { id: "zoomIn", name: "Zoom in", keys: "Ctrl++", more: ["Ctrl+="], run: () => zoom(1) },
        { id: "zoomOut", name: "Zoom out", keys: "Ctrl+-", run: () => zoom(-1) },
        { id: "zoomReset", name: "Normal size", keys: "Ctrl+0", run: () => zoom(0) },
        { id: "print", name: "Save page as PDF", keys: "Ctrl+P", run: () => printPage() },
        { id: "save", name: "Save page as…", keys: "Ctrl+S", run: () => { if (!view.home) saveNext(WebEngineView.SavePage) } },
        { id: "source", name: "Show the source of the page", keys: "Ctrl+U", run: () => { if (/^(https?|file):/.test(view.url)) open("view-source:" + view.url) } },
        { id: "fullscreen", name: "Full screen", keys: "F11", run: fullScreen },
        { id: "devtools", name: "Developer tools", keys: "F12", more: ["Ctrl+Shift+I"], run: () => inspecting = !inspecting },
        { id: "closeWindow", name: "Close window", keys: "Ctrl+Shift+W", run: () => win.close() },
        { id: "quit", name: Cfg.priv ? "Close private window" : "Quit", keys: "Ctrl+Q", run: () => main.quit("") }
    ]
    /// Settings or a list lie over the page: keys that would change the page only put them away.
    function uncover() { const was = place !== ""; place = ""; return was }
    /// Through the user's own tabs, those of agents are left out.
    function cycle(by) { const own = listed(), at = own.indexOf(current); select(own[at >= 0 ? (at + by + own.length) % own.length : by > 0 ? 0 : own.length - 1]) }
    function keysOf(id) { return Cfg.v.keys[id] ?? actions.find(a => a.id === id).keys }
    function entry(id, glyph, off) { const a = actions.find(a => a.id === id); return { name: a.name, glyph, keys: keysOf(id), run: a.run, off } }

    // --- tabs ---
    function pageAt(i) { return pages.itemAt(i) as WebTab }
    function open(url, background, beside) {
        const own = groupEnd(""), first = tabs.count === 0, from = view
        let at = beside || Cfg.v.newTabNext ? Math.min(current + 1, own) : own
        if (background && at < own) while (at < own && pageAt(at).opener === from) at++   // several links stay in the order they were opened
        put(at, url, "")
        if (background) pageAt(at).opener = from
        pageAt(at).used = Date.now()
        if (!background || first) { select(at, true); pageAt(at).from = from }
        else { if (at <= current) current++; pageAt(at).wake(); rankTabs() }
        return pageAt(at)
    }
    function put(at, url, job) { tabs.insert(at, { title: url ? url.replace(/^\w+:\/\/(www\.)?/, "") : "New tab", favicon: "", start: url, pinned: false, audible: false, muted: false, asleep: !!url, paused: false, job, space }) }

    // The user's own tabs come first, then those of each agent's job, together.
    function groupEnd(job) {
        for (let i = tabs.count - 1; i >= 0; i--) if (tabs.get(i).job === job) return i + 1
        return job ? tabs.count : 0
    }

    // --- workspaces: every tab of the user is in one, and only those of the open one are listed ---
    readonly property var spaces: Cfg.priv ? [] : Cfg.v.spaces     // [{id, name}], none or at least two. The first one has the id ""
    property string space: ""
    // when one is removed, or all of them with the settings, its tabs go to the first one that is left
    onSpacesChanged: { for (let i = 0; i < tabs.count; i++) tabs.setProperty(i, "space", spaceOf(tabs.get(i).space)); space = spaceOf(space) }
    function spaceOf(id) { return spaces.some(s => s.id === id) ? id : spaces[0]?.id ?? "" }
    function inSpace(i) { const t = tabs.get(i); return !!t.job || t.pinned || t.space === space }
    /// The places of the user's own tabs that are listed now.
    function listed() { const list = []; for (let i = 0; i < groupEnd(""); i++) if (inSpace(i)) list.push(i); return list }
    /// What is shown when the tab at i has gone: the one after it or before it, but not from the user's tabs into those of an agent.
    function near(i, job) {
        const list = []
        for (let t = 0; t < tabs.count; t++) if (tabs.get(t).job === job && inSpace(t)) list.push(t)
        return list.find(t => t >= i) ?? list.pop() ?? listed().pop() ?? -1
    }
    function lastIn(fits) { let best = -1; for (let i = 0; i < groupEnd(""); i++) if (fits(tabs.get(i)) && (best < 0 || pageAt(i).used > pageAt(best).used)) best = i; return best }
    function goSpace(id) {
        if (id === space) { place = ""; return }
        space = id
        const last = lastIn(t => !t.pinned && t.space === id)
        if (last >= 0) select(last); else newTab()
        keepSession()
    }
    function addSpace(name, page) {
        const id = Date.now().toString(36)
        Cfg.set("spaces", [...(spaces.length ? spaces : [{ id: "", name: "Main" }]), { id, name }])
        if (page && placeOf(page) >= 0) toSpace(page, id); else goSpace(id)
    }
    function renameSpace(id, name) { Cfg.set("spaces", spaces.map(s => s.id === id ? { id, name } : s)) }
    function dropSpace(id) {
        const left = spaces.filter(s => s.id !== id), name = spaces.find(s => s.id === id)?.name
        Cfg.set("spaces", left.length > 1 ? left : [])
        keepSession()
        say(`“${name}” is gone. Its tabs are ${left.length > 1 ? `in “${left[0].name}”` : "with the others"}.`)
    }
    function toSpace(page, id) {
        const i = placeOf(page)
        if (inPair(page)) pair = null
        tabs.setProperty(i, "space", id)
        if (page === view) { const next = near(i, ""); if (next >= 0) select(next, true); else newTab() }
        keepSession()
        say(`Moved to “${spaces.find(s => s.id === id)?.name}”`, "Go there", () => { if (placeOf(page) >= 0) select(placeOf(page)) })
    }
    function spaceMenu(button, s) {
        popup.under(button, [
            ...(s ? [] : [...spaces.map(o => ({ name: o.name, glyph: o.id === space ? "check" : "folder", run: () => goSpace(o.id) })), null, { name: "New workspace…", glyph: "plus", run: () => spaceEditor.edit(null) }]),
            { name: "Rename…", glyph: "pencil", run: () => spaceEditor.edit(s ?? spaces.find(o => o.id === space)) },
            { name: "Remove, keep its tabs", glyph: "trash", run: () => dropSpace(s ? s.id : space) }
        ], true)
    }
    SpaceEditor { id: spaceEditor; parent: Overlay.overlay; win: browserWindow }

    /// A tab for an agent. Whatever the user is doing goes on.
    function openFor(job, url) {
        const at = groupEnd(job)
        put(at, url, job)
        if (at <= current) current++
        const page = pageAt(at)
        page.used = Date.now()
        page.audioMuted = true
        page.wake()
        rankTabs()
        return page
    }
    function give(i, job) {
        const page = pageAt(i)
        job.note("You gave it a tab", page.address)
        job.page = page
        page.lent = true
        moveTo(page, job.key)
    }
    function take(i) {
        const page = pageAt(i)
        if (!page.lent) tabs.setProperty(i, "space", space)   // a lent one goes back where it was
        page.audioMuted = page.lent = false
        moveTo(page, "")
    }
    /// What the user lent to a job is theirs again when it ends.
    function takeLent(job) { for (let i = 0; i < tabs.count; i++) if (tabs.get(i).job === job && pageAt(i).lent) { take(i); i = -1 } }
    function moveTo(page, job) {
        const from = page.index, to = groupEnd(job) - (from < groupEnd(job) ? 1 : 0), before = tabs.get(from).job !== job ? agent?.find(tabs.get(from).job) : null
        tabs.setProperty(from, "pinned", false)
        tabs.setProperty(from, "job", job)
        if (before) {   // whoever had it stops, and there is nothing to allow there any more
            agent.halted(before, page)
            before.questions.filter(q => q.kind === "allow" && q.page === page).forEach(q => q.answer(null))
        }
        if (job && inPair(page)) pair = null
        if (to !== from) tabs.move(from, to, 1)
        findCurrent()
        // without a tab of their own the user would have nowhere to go on
        if (groupEnd("") === 0) { put(0, "", ""); current++ }
        keepSession()
    }
    function closeTabs(job) {
        const list = []
        for (let i = 0; i < tabs.count; i++) if (tabs.get(i).job === job) list.push(pageAt(i))
        if (!askAll(() => closeTabs(job), list)) for (let i = tabs.count - 1; i >= 0; i--) if (tabs.get(i).job === job) closeTab(i)
    }
    /// All of them are asked together, so that no question covers another one.
    function closeOthers(page, those) {
        const list = []
        for (let i = 0; i < tabs.count; i++) if (those ? those.includes(pageAt(i)) : pageAt(i) !== page && !tabs.get(i).pinned && tabs.get(i).job === page.job && inSpace(i)) list.push(pageAt(i))
        select(page.index)
        if (!askAll(() => { if (placeOf(page) >= 0) closeOthers(page, list) }, list)) {
            const before = new Set(closed.map(c => c.id))
            list.forEach(p => closeTab(placeOf(p)))
            const gone = closed.filter(c => !before.has(c.id))
            if (gone.length && !Cfg.priv) say(gone.length === 1 ? "1 tab closed" : `${gone.length} tabs closed`, "Undo", () => { gone.reverse().forEach(c => reopen(true, c)); if (placeOf(page) >= 0) select(page.index) })
        }
    }
    function agentTabs(job) { let n = 0; for (let i = 0; i < tabs.count; i++) if (tabs.get(i).job === job) n++; return n }
    function haltTabs(job) { for (let i = 0; i < tabs.count; i++) if (tabs.get(i).job === job) pageAt(i).halt() }
    function leaveTabs(job) { for (let i = 0; i < tabs.count; i++) if (tabs.get(i).job === job) { take(i); i = -1 } }

    function newTab() {
        open(Cfg.v.startWith === "page" ? Cfg.v.homeUrl : "")
        focusAddress()
    }
    function select(i, opens) {
        popup.close()   // it was about the tab before
        clearView()
        if (!opens && view && view !== pageAt(i)) view.from = null   // whoever walks around doesn't expect to be taken back
        place = ""
        current = i
        view = pageAt(i)
        if (!tabs.get(i).job && !tabs.get(i).pinned) space = tabs.get(i).space
        finding = false
        linkUnder = ""
        view.used = Date.now()
        if (view.job) view.seen = true
        rankTabs()
        view.wake()
        addressChanged(view)
        Qt.callLater(() => strip.positionViewAtIndex(current, ListView.Contain))
        if (!view.home) view.forceActiveFocus()
        keepSession()
    }
    // Before a tab or the window closes, every loaded page is asked. What isn't loaded can't lose anything.
    function mayObject(p) { return !p.home && !p.asleep && !p.crashed && !p.broken }
    function askClose(i) { const p = pageAt(i); if (mayObject(p)) p.leave("tab"); else closeTab(i) }
    property var asked: []             // pages that haven't answered yet, before everything closes
    property var agreed: []            // {page, loads}: those that don't mind
    property var against: []           // {page, loads, why}: those that object
    property var waved: []             // those that aren't asked again, because they agreed or the user said so
    property var goOn: null            // what happens when nothing is in the way any more
    property bool sure: false          // the last tab of a private window is gone
    property string again              // why it closes only to start again: "restart" or "forget", which signs out of all sites
    /// Says whether there is something to wait for. If so, `then` comes later or never. `only` are the pages it is about, without it all.
    function askAll(then, only) {
        const fine = waved, all = []
        waved = []
        for (let i = 0; i < tabs.count; i++) { const p = pageAt(i); if ((!only || only.includes(p)) && mayObject(p) && !fine.some(w => w.page === p && w.loads === p.loads)) all.push(p) }
        if (sure || !all.length) return false
        asked = all
        agreed = fine
        against = []
        // what the user has already decided about stays decided
        goOn = list => { waved = [...fine.filter(w => w.why && !list.some(l => l.page === w.page)), ...list]; then(); waved = [] }   // for this once
        all.forEach(p => p.leave("all"))
        return true
    }
    /// The answer of a page. `what` was going to close, `why` says what would be lost, or nothing.
    function leaves(page, what, why) {
        if (!why && what !== "all") closeTab(page.index)
        else if (asked.includes(page)) settle(page, why)
        else if (why) {
            const loads = page.loads
            select(page.index)
            say(why, "Close anyway", () => { const i = placeOf(page); if (i >= 0) pageAt(i).loads === loads ? closeTab(i) : askClose(i) })
        }
    }
    function placeOf(page) { for (let i = 0; i < tabs.count; i++) if (pageAt(i) === page) return i; return -1 }
    /// Everything waits until each page has answered. Then the user decides once, about all that object.
    function settle(page, why) {
        if (!asked.includes(page)) return
        asked = asked.filter(p => p !== page)
        const said = { page, loads: page.loads, why }
        if (why) against = [...against, said]; else agreed = [...agreed, said]
        if (asked.length) return
        const list = against, fine = agreed, go = goOn
        if (!list.length) { Qt.callLater(() => go(fine)); return }
        quitting = false
        lose = ""
        select(list[0].page.index)
        if (!active) come()
        say(list.length === 1 ? list[0].why : `${list.length} pages may lose what you wrote: ${list.map(a => tabs.get(a.page.index).title.slice(0, 24)).join(", ")}`,
            list.length === 1 ? "Close anyway" : `Close all ${list.length}`, () => go(list))   // the others are asked again: meanwhile somebody may have written in them
    }
    function closeTab(i) {
        const p = pageAt(i), from = p.from, job = tabs.get(i).job, blank = p.home
        if (inPair(p)) pair = null
        dropAsks(p)
        against = against.filter(a => a.page !== p)
        settle(p, "")
        p.answered("", true)
        for (const j of agent?.jobs ?? []) if (j.fresh.length) j.fresh = j.fresh.filter(o => o.tab !== p && o.from !== p)
        if (reading?.page === p) reading = null
        // the tab is remembered when the window really goes
        if (tabs.count === 1 && !leavingAll && (Cfg.priv || goesOn())) { sure = true; win.close(); return }
        if (!p.home && (!job || p.lent || p.seen)) main.closed = [...closed, shut(p, i)].slice(-1000)
        if (tabs.count === 1) { tabs.remove(0); open(""); focusAddress(); return }
        if (i !== current) {    // the user goes on where they are
            tabs.remove(i)
            if (groupEnd("") === 0) put(0, "", "")
            findCurrent()
            rankTabs()
            keepSession()
            return
        }
        const wasPlace = place
        tabs.remove(i)
        const back = placeOf(from)
        if (groupEnd("") === 0) { put(0, "", ""); select(0, true); focusAddress() }   // never into a tab of an agent
        else {
            const next = back >= 0 && ["", job].includes(tabs.get(back).job) && inSpace(back) ? back : near(i, job)
            if (next >= 0) select(next, true)
            else if (blank) select(lastIn(() => true), true)     // the workspace is empty and stays so
            else { open(""); focusAddress() }
        }
        place = wasPlace
    }
    /// What is remembered of a tab that goes. quiet: never written down.
    function shut(p, at) { return { id: `${Date.now()} ${Math.random()}`, url: p.address, title: p.title, trail: p.trail(), at, space: tabs.get(at).space, quiet: !Lib.keeps } }
    function reopen(quietly, which) {
        const last = which ? closed.find(c => c.id === which.id) : closed[closed.length - 1]     // perhaps another window has opened it, or something was deleted from it
        if (!last) return
        main.closed = closed.filter(c => c !== last)
        let page
        if (which) {        // one of many: those used last load behind the open one, as after a start
            const at = groupEnd("")
            put(at, last.url, "")
            if (at <= current) current++
            page = pageAt(at)
            page.used = Date.now()
            rankTabs()
            warm.restart()
        } else page = open(last.url, quietly)
        tabs.setProperty(page.index, "space", spaceOf(last.space ?? space))
        if (page === view) space = tabs.get(page.index).space
        page.older = last.trail.pages.slice(0, last.trail.at)
        page.newer = last.trail.pages.slice(last.trail.at + 1)
        const own = []
        for (let i = 0; i < tabs.count; i++) if (!tabs.get(i).job && !tabs.get(i).pinned) own.push(i)
        moveTab(page.index, Math.max(own[0], Math.min(last.at, own[own.length - 1])))
    }
    function moveTab(from, to) {
        if (to < 0 || to >= tabs.count || tabs.get(from).pinned !== tabs.get(to).pinned || tabs.get(from).job !== tabs.get(to).job) return
        tabs.move(from, to, 1)
        findCurrent()
    }
    function pin(i) {
        const on = !tabs.get(i).pinned
        tabs.setProperty(i, "pinned", on)
        if (!on) tabs.setProperty(i, "space", space)
        let pinned = 0
        for (let n = 0; n < tabs.count; n++) if (tabs.get(n).pinned) pinned++
        tabs.move(i, on ? pinned - 1 : pinned, 1)   // pinned tabs come first
        findCurrent()
        keepSession()
    }
    /// The tabs used last stay loaded, as many as the settings say.
    function lastUsed() {
        return allPages().filter(p => !p.home && !p.job).sort((a, b) => b.used - a.used).slice(0, Cfg.v.keepTabs)
    }
    function staysAwake(address) { const host = hostOf(address).replace(/^www\./, ""); return !!host && awakeSites.some(s => host === s || host.endsWith("." + s)) }
    readonly property var awakeSites: Cfg.v.awake.split(/[\s,]+/).map(s => (/:\/\//.test(s) ? hostOf(s) : s.replace(/[/:].*$/, "")).toLowerCase().replace(/^www\./, "")).filter(s => s)
    function awakeTabs() { return allPages().filter(p => p.awake) }
    function keepAwake(page) {
        const host = hostOf(page.address).replace(/^www\./, "")
        if (!page.awake) { Cfg.set("awake", [...awakeSites, host].join(" ")); say(host + " never sleeps now", "Undo", () => Cfg.set("awake", awakeSites.filter(s => s !== host).join(" "))) }
        else Cfg.set("awake", awakeSites.filter(s => host !== s && !host.endsWith("." + s)).join(" "))
    }
    function rankTabs() { const kept = lastUsed(); for (const p of allPages()) p.recent = kept.includes(p) || !!main.agent?.find(p.job)?.open }
    // after a start they load behind the open one, one at a time so that it stays quick
    Timer { id: warm; interval: 500; repeat: true
        property int waited: 0
        onTriggered: {
            if (win.allPages().some(p => p.loading) && ++waited < 20) return
            waited = 0
            const next = [...win.lastUsed(), ...win.awakeTabs()].find(p => !p.url.toString())
            if (next) next.wake(); else stop()
        } }
    function tabStates() {
        let paused = 0, asleep = 0
        for (let i = 0; i < tabs.count; i++) { if (tabs.get(i).asleep) asleep++; else if (pageAt(i).lifecycleState === WebEngineView.LifecycleState.Frozen) paused++ }
        return `${tabs.count} ${tabs.count === 1 ? "tab" : "tabs"}: ${tabs.count - paused - asleep} running, ${paused} paused, ${asleep} not loaded`
    }
    property var forgotten: []         // addresses that were deleted from the history, "" for all of it: Undo of an earlier step must not bring them back
    /// Pages that are deleted from the history aren't kept in Back either. Without an address all of them.
    function forgetPast(address) {
        forgotten = [...forgotten, address ?? ""]
        for (const p of allPages()) p.forget(address ?? "")
        lastTabs = lastTabs.map(t => {
            const all = t.trail?.pages, at = t.trail?.at, keeps = (p, i) => i === at || p !== address
            return Object.assign({}, t, { trail: address && Array.isArray(all) ? { pages: all.filter(keeps), at: all.slice(0, at).filter(keeps).length } : null })
        })
        const keeps = p => p !== address
        main.closed = address ? closed.filter(c => c.url !== address).map(c => Object.assign({}, c, { trail: { pages: c.trail.pages.filter(keeps), at: c.trail.pages.slice(0, c.trail.at).filter(keeps).length } })) : []
        if (!address) { if (agent) agent.forget(); else if (!Cfg.priv) Store.write("jobs.json", "[]"); forgetDownloads() }
        keepSession()
    }
    /// The whole history with everything that hangs on it, until the user wants it back.
    function clearHistory(word, address, from) {
        if (root) { root.clearHistory(word, address, win); return }
        agent?.write()
        const old = Lib.history, files = Lib.takeFiles(), jobs = Store.read("jobs.json"), had = { closed, lastTabs, downloads, pages: [] }
        for (const p of allPages()) had.pages.push({ page: p, address: p.address, trail: p.trail(), job: p.job, lent: p.lent, muted: p.audioMuted })
        Lib.setHistory(address ? old.filter(h => h.url !== address) : [])
        forgetPast(address)
        for (const p of had.pages) if (p.page.job) p.job = ""     // still with its agent. If the user takes it back later, Undo must not give it away again
        const to = from ?? win, n = forgotten.length     // not in front of a bracket: that would call what the line before gives
        to.say(word, "Undo", () => {   // what has come since stays, and what was deleted since stays away
            const since = forgotten.slice(n)
            if (since.includes("")) { to.say("Everything was deleted since then"); return }
            Lib.addVisits(old.filter(h => (!address || h.url === address) && !since.includes(h.url)), true)
            if (!address) {
                Lib.giveFiles(files)
                if (jobs) { Store.write("jobs.json", jobs); agent?.load() }
                downloads = [...downloads, ...had.downloads.filter(o => !downloads.some(d => d.id === o.id))].sort((a, b) => b.id - a.id)
            }
            const way = t => Array.isArray(t?.pages) ? { pages: t.pages.filter((p, i) => i === t.at || !since.includes(p)), at: t.pages.slice(0, t.at).filter(p => !since.includes(p)).length } : null
            closed = [...had.closed.filter(o => !since.includes(o.url) && (!address || o.url === address || closed.some(c => c.id === o.id))).map(o => Object.assign({}, o, { trail: way(o.trail) })), ...closed.filter(c => !had.closed.some(o => o.id === c.id))].slice(-1000)
            lastTabs = lastTabs.map(t => { const o = had.lastTabs.find(o => o.url === t.url); return o ? Object.assign({}, o, { trail: way(o.trail) }) : t })
            for (const p of had.pages) {
                if (!allPages().includes(p.page)) continue
                if (p.page.address === p.address && (!address || p.trail.pages.includes(address))) { const t = way(p.trail); p.page.older = t.pages.slice(0, t.at); p.page.newer = t.pages.slice(t.at + 1) }
                if (p.job && !p.page.job && agent?.find(p.job)) { p.page.lent = p.lent; p.page.audioMuted = p.muted; moveTo(p.page, p.job) }
            }
            keepSession()
        })
    }
    function freeTabs() { for (let i = 0; i < tabs.count; i++) if (i !== current) pageAt(i).free() }
    function findCurrent() { for (let i = 0; i < tabs.count; i++) if (pageAt(i) === view) { current = i; return } }
    /// The pages behind Back or Forward, the nearest first.
    function wayMenu(button, by) {
        const page = view, all = page.trail(), rows = []
        for (let i = all.at + by; all.pages[i] && rows.length < 12; i += by) { const to = i; rows.push({ name: Lib.history.find(h => h.url === all.pages[to])?.title || Store.honest(all.pages[to]).replace(/^\w+:\/\/(www\.)?/, ""), glyph: by < 0 ? "arrow-left" : "arrow-right", run: () => page.jump(to) }) }
        if (rows.length) popup.under(button, rows, true)
    }
    /// It is loaded again there, so what is written on it is asked about first.
    function moveOut(page) {
        if (askAll(() => { if (placeOf(page) >= 0) moveOut(page) }, [page])) return
        const t = tabOf(placeOf(page)), was = closed
        closeTab(placeOf(page))
        main.closed = was
        another([Object.assign(t, { open: true, side: undefined, job: "" })])
    }
    function tabMenu(i) {
        const page = pageAt(i), act = f => () => { const now = placeOf(page); if (now >= 0) f(now) }   // others may close while the menu is open
        const job = agent?.find(tabs.get(i).job), jobs = agent ? agent.jobs.filter(j => j.open && j !== job).slice(0, 4) : []
        popup.at([
            ...(job ? [{ name: "Take this tab from the agent", glyph: "arrow-back-up", run: act(take) }] : []),
            ...(pageAt(i).home ? [] : jobs.map(j => ({ name: "Give to " + (j.name.length > 34 ? j.name.slice(0, 33) + "…" : j.name), glyph: "sparkles", run: act(i => give(i, j)) }))),
            ...(job || jobs.length ? [null] : []),
            { name: "Reload", glyph: "refresh", run: act(() => page.reload()) },
            { name: "Duplicate", glyph: "copy", run: act(() => open(page.address, false, true)) },
            { name: tabs.get(i).pinned ? "Unpin" : "Pin", glyph: "pin", off: !!job, run: act(pin) },
            { name: tabs.get(i).muted ? "Turn sound on" : "Mute", glyph: "volume-off", run: act(() => page.audioMuted = !page.audioMuted) },
            ...(pageAt(i).home || job ? [] : [{ name: pageAt(i).awake ? "Let this site sleep again" : "Never let this site sleep", glyph: "bolt", run: act(() => keepAwake(page)) }]),
            ...(job || pageAt(i).home || view.home ? [] : [split && inPair(pageAt(i)) ? { name: "Show one page again", glyph: "layout-columns", run: alone } : { name: "Show next to the open page", glyph: "layout-columns", off: i === current, run: act(() => sideBySide(page)) }]),
            null,
            ...(job || pageAt(i).home ? [] : [{ name: "Move to a new window", glyph: "external-link", off: tabs.count < 2, run: act(() => moveOut(page)) }]),
            ...(job || Cfg.priv || tabs.get(i).pinned || pageAt(i).home ? [] : [{ name: "Move to a workspace", glyph: "folder", run: act(i => popup.at([
                ...spaces.filter(s => s.id !== tabs.get(i).space).map(s => ({ name: s.name, glyph: "folder", run: act(() => toSpace(page, s.id)) })),
                ...(spaces.length ? [null] : []), { name: "New workspace…", glyph: "plus", run: act(() => spaceEditor.edit(null, page)) }])) }]),
            { name: "Close", glyph: "x", run: act(askClose) },
            { name: "Close other tabs", off: tabs.count < 2, run: act(() => closeOthers(page)) },
            Object.assign(entry("reopen", "arrow-back-up"), { off: !closed.length })
        ])
    }

    // --- the page ---
    function go(text) {
        if (!text.trim()) return
        place = ""
        clearView()
        // also where the last visit wasn't encrypted: anyone on the network could have made that one up
        const short = Lib.shortcutOf(text), url = short ? blocker.toUrl("? " + short.words, short.url) : blocker.toUrl(text, Cfg.searchUrl)
        view.words = text.trim()
        view.guessed = url === "https://" + text.trim() ? hostOf(url) : ""
        view.url = url
        view.forceActiveFocus()
    }
    function reload() { view.crashed = false; view.reload() }
    function goHome() { Cfg.v.startWith === "page" && Cfg.v.homeUrl ? go(Cfg.v.homeUrl) : newTab() }
    function addressChanged(page) { if (page === view && !address.activeFocus) address.text = page.address }
    /// Goes on in the address field, which knows more.
    function typeAddress(text) { focusAddress(); address.text = text; address.complete(); hints.search(text) }
    function focusAddress() { place = ""; peek = true; address.forceActiveFocus(); address.selectAll() }
    function zoom(by) {
        const steps = [30, 50, 67, 80, 90, 100, 110, 125, 150, 175, 200, 250, 300, 400]
        const size = by === 0 ? Cfg.v.zoom : by > 0 ? steps.find(s => s > view.zoom) ?? 400 : steps.filter(s => s < view.zoom).pop() ?? 30
        const all = Object.assign({}, Lib.keeps ? Cfg.v.zooms : zooms), host = hostOf(view.address)
        if (Lib.keeps && size === Cfg.v.zoom) delete all[host]; else all[host] = size
        if (Lib.keeps) Cfg.set("zooms", all); else zooms = all   // which sites were visited isn't written down then
    }
    property var zooms: ({})           // the size of sites until the end, while no history is kept
    function mark() {
        if (view.home) return
        if (Cfg.priv) { say("A private window keeps nothing, bookmarks neither"); return }
        const had = Lib.isMarked(view.address)
        const url = view.address
        if (had) { removeMark(Lib.bookmarks.find(b => b.url === url)); return }
        Lib.toggleMark(url, view.title, view.icon.toString())
        say("Bookmark added", "Edit", () => editMark(Lib.bookmarks.find(b => b.url === url)))
    }
    function editMark(mark) { if (mark) markEditor.edit(mark) }
    function removeMark(mark) { const old = Lib.bookmarks, made = old.filter(b => b.url !== mark.url); Lib.setBookmarks(made); say("Bookmark removed", "Undo", () => Lib.undoMarks(old, made)) }
    function importMarks() { pickMarks.open() }
    function bringMenu(button) {
        popup.under(button, [...JSON.parse(Store.browsers()).map(b => ({ name: "From " + b.name, glyph: "download", run: () => bringFrom(b) })), { name: "From a bookmarks file", glyph: "file", run: importMarks }])
    }
    function bringFrom(browser) {
        const got = JSON.parse(Store.bring(browser.path)), marks = Lib.bookmarks, visits = Lib.history
        const m = Lib.addMarks(got.marks), v = Lib.addVisits(got.visits), made = Lib.bookmarks, had = new Set(visits.map(h => h.url)), added = new Set(Lib.history.filter(h => !had.has(h.url))), before = main.forgotten.length, some = (n, one) => n + " " + one + (n === 1 ? "" : "s")
        if (!m && !v) { say(got.error || `Everything from ${browser.name} is already here`); return }
        if (place !== "welcome") place = m ? "bookmarks" : "history"
        say(`${some(m, "bookmark")} and ${some(v, "page")} of history added` + (got.error ? ". " + got.error : ""), "Undo", () => {
            const since = main.forgotten.slice(before), now = new Set(Lib.history.map(h => h.url))
            Lib.undoMarks(marks, made)
            // without what was added, unless somebody has been there since. The oldest had to go for it and come back
            Lib.setHistory([...Lib.history.filter(h => !added.has(h)), ...visits.filter(h => !now.has(h.url) && !since.includes(h.url) && !since.includes(""))])
        })
    }
    FileDialog {
        id: pickMarks
        title: "Bookmarks exported from another browser"
        nameFilters: ["Bookmarks (*.html *.htm)", "All files (*)"]
        onAccepted: {
            const list = JSON.parse(Store.importMarks(decodeURIComponent(selectedFile.toString().replace("file://", "")))), old = Lib.bookmarks, n = Lib.addMarks(list), made = Lib.bookmarks
            if (!list.length) win.say("There are no bookmarks in that file. Export them as HTML.")
            else if (!n) win.say("You already have all of them")
            else { win.place = "bookmarks"; win.say(n === 1 ? "1 bookmark added" : n + " bookmarks added", "Undo", () => Lib.undoMarks(old, made)) }
        }
    }
    MarkEditor { id: markEditor; parent: Overlay.overlay; onRemoved: mark => win.removeMark(mark) }
    function fullScreen() {
        if (full) { view.triggerWebAction(WebEngineView.ExitFullScreen); return }
        wide = !wide
        peek = false
        if (wide) say("F11 leaves full screen. The toolbar waits at the top edge.")
    }
    function find() { if (view.home) return; clearView(); place = ""; finding = true; findBox.forceActiveFocus(); findBox.selectAll() }
    function found(result) { findCount.text = findBox.text ? (result.numberOfMatches ? `${result.activeMatch} of ${result.numberOfMatches}` : "Not found") : "" }
    /// Only on their word: it writes a file. And only what asked for it.
    function offerPrint(page) { const loads = page.loads; news("This page wants to be printed", "Save as PDF", () => placeOf(page) >= 0 && page.loads === loads ? printPage(page) : say("That page is gone, so it wasn't saved")) }
    function printPage(page) {
        const view = page ?? win.view
        if (view.home) return
        const name = (view.title || "page").replace(/[\/\\:*?"<>|\x00-\x1f]+/g, " ").trim().slice(0, 80)
        view.printToPdf(downloadFolder() + "/" + (name || "page") + " " + Qt.formatDateTime(new Date(), "yyyy-MM-dd HH-mm-ss") + ".pdf")
    }
    function hostOf(address) { return (Store.honest(address).match(/^\w+:\/\/(?:[^/@]*@)?([^/:?#]+)/) ?? ["", ""])[1] }
    function host() { return hostOf((view?.address ?? "").replace(/^blob:/, "")) }
    function siteAllowed(name) { return !!name && Cfg.v.allowed.split(/\s+/).some(h => covers(h, name)) }
    function covers(host, name) { return !!host && (name === host || name.endsWith("." + host)) }   // the filters see it the same way
    function allowSite(name, on) {
        const rest = Cfg.v.allowed.split(/\s+/).filter(h => h && !covers(h, name))
        Cfg.set("allowed", (on ? [...rest, name] : rest).join(" "))
        view.reload()
    }
    function pageMenu(request) {
        const web = action => () => view.triggerWebAction(action), rows = []
        if (request.misspelledWord) rows.push(...(request.spellCheckerSuggestions.length ? request.spellCheckerSuggestions.slice(0, 5).map(word => ({ name: word, run: () => view.replaceMisspelledWord(word) }))
            : [{ name: "No better word found", off: true }]), null)
        const link = request.linkUrl.toString(), text = request.selectedText.trim(), image = request.mediaType === ContextMenuRequest.MediaTypeImage
        if (link) rows.push({ name: "Open link in new tab", glyph: "plus", run: () => open(link, true, true) },
            { name: "Open link next to this page", glyph: "layout-columns", off: !!view.job, run: () => sideBySide(open(link, true, true)) },
            { name: "Open link in new window", glyph: "external-link", run: () => another([{ url: link, open: true }]) },
            { name: "Open link in private window", glyph: "eye-off", run: () => Store.private_window(link) },
            { name: "Copy link", glyph: "copy", run: web(WebEngineView.CopyLinkToClipboard) },
            { name: "Save link as…", glyph: "download", run: () => saveNext(WebEngineView.DownloadLinkToDisk) }, null)
        if (image) rows.push({ name: "Open image in new tab", glyph: "external-link", run: () => open(request.mediaUrl.toString(), false, true) },
            { name: "Copy image", glyph: "copy", run: web(WebEngineView.CopyImageToClipboard) },
            { name: "Save image", glyph: "download", run: web(WebEngineView.DownloadImageToDisk) }, null)
        if (text) rows.push({ name: "Copy", glyph: "copy", keys: "Ctrl+C", run: web(WebEngineView.Copy) },
            { name: "Search for “" + (text.length > 18 ? text.slice(0, 18) + "…" : text) + "”", glyph: "search", run: () => open(blocker.toUrl(text + " ", Cfg.searchUrl), false, true) },
            { name: "Ask AI about this", glyph: "sparkles", run: () => { showAsk(); askLoader.item?.about(text) } }, null)
        if (request.isContentEditable) rows.push({ name: "Cut", glyph: "", keys: "Ctrl+X", off: !text, run: web(WebEngineView.Cut) },
            { name: "Paste", glyph: "clipboard", keys: "Ctrl+V", run: web(WebEngineView.Paste) },
            { name: "Undo", glyph: "arrow-back-up", keys: "Ctrl+Z", run: web(WebEngineView.Undo) },
            { name: "Select all", keys: "Ctrl+A", run: web(WebEngineView.SelectAll) }, null)
        if (!link && !text && !image && !request.isContentEditable) rows.push(entry("back", "arrow-left", !view.canBack), entry("forward", "arrow-right", !view.canAhead),
            entry("reload", "refresh"), entry("bookmark", "star"), entry("save", "download"), entry("print", "printer"), null,
            { name: "Page source", glyph: "code", run: web(WebEngineView.ViewSource) })
        rows.push({ name: "Inspect", glyph: "code", run: () => { inspecting = true; view.triggerWebAction(WebEngineView.InspectElement) } })
        popup.at(rows)
    }

    // --- our own pages and panels ---
    function show(name) { place = place === name ? "" : name }
    function settings(page) { clearView(); settingsPage = page; place = "settings" }
    function showAsk(part) {
        if (root && part === "agents") { root.come(); root.showAsk(part); return }     // they work in the first window
        if (part === "agents" && !active && !Cfg.priv) come()
        askPart = part ?? "ask"; asking = true; askLoader.item.focusQuestion()
    }
    /// Where Ask AI lies over the page it goes away when something else shall be seen.
    function clearView() { if (width < 760) asking = false }
    function hideAsk() { asking = false; if (!view.home) view.forceActiveFocus() }
    /// An answer to what the user has just done. News is what they didn't ask for: it waits while a question or an Undo is there.
    function say(text, action, run, news) { toast.asked = !news && !!action; toast.text = text; toast.action = action ?? ""; toast.run = run ?? null; toast.since = Date.now(); toast.visible = true; toastTime.restart() }
    function blocked(to) { news("A pop-up window was blocked", "Open it", () => open(to)) }
    function elsewhere(text, what) { news(text, "Open", () => Store.show(what)) }
    function pointTo(page) { last.news(`An agent wants to show you “${page.title || page.address}”`, "Show", () => { if (placeOf(page) >= 0) { select(page.index); come() } }) }
    // Pages on this computer. The engine can't limit them to the files beside them: a page that may load its styles could
    // read whatever the user can. So each folder is asked about once.
    function trusts(url) { const path = url.replace(/[?#].*/, ""); return /^file:/.test(path) && Cfg.v.localPages.split(/\s+/).some(p => p && (path === p || p.endsWith("/") && path.startsWith(p) && !path.slice(p.length).includes("/"))) }
    function offerFiles(page) {
        const path = page.address.replace(/[?#].*/, ""), home = StandardPaths.writableLocation(StandardPaths.HomeLocation) + "/", folder = path.replace(/[^/]*$/, "")
        // the pages beside it too, but not in a folder where everything lands, such as Downloads
        const own = path.startsWith(home) && folder.slice(home.length).split("/").length > 2, short = folder.replace(home, "~/")
        news(`This page needs other files to look right. ${own ? `Allow all pages in ${short.length > 60 ? "…" + short.slice(-59) : short}? They` : "Allow it? It"} can then read your other files too, so only if you trust ${own ? "them" : "it"}`, "Allow", () => {
            if (placeOf(page) < 0 || page.address.replace(/[?#].*/, "") !== path) return
            Cfg.set("localPages", (Cfg.v.localPages + " " + (own ? folder : path)).trim())
            page.reload()
        })
    }
    /// A page can let something appear just where somebody is clicking, or let them click fast: they must have stopped for a moment.
    function steady(item) { const calm = Date.now() - item.since > 500; item.since = Date.now(); return calm }
    function filled(host) { fullNote.host = host; if (host) fullTime.restart() }
    function news(text, action, run) { if (toast.visible && toast.asked) toast.waits = [...toast.waits.filter(w => w[0] !== text), [text, action, run]].slice(-5); else say(text, action, run, true) }
    function copy(text) { clip.text = text; clip.selectAll(); clip.copy(); clip.clear() }
    TextEdit { id: clip; visible: false; textFormat: TextEdit.PlainText }

    function makeDefault() { say(Store.makeDefault() ? "This is your default browser now" : "Your system refused. Install the browser first, so that it knows about it.") }

    // --- questions for the AI ---
    function ask(text) {
        place = ""   // the page we ask about: while covered it is paused and can't be read
        const q = text.trim(), s = Cfg.ai, p = view, page = Cfg.v.aiPage && !p.home, url = page ? p.address : ""
        if (!q || !s || thinking) return
        pour()
        // another page or another company: what was said so far isn't for them
        const to = Cfg.keyOf(s)
        if (url !== chatList.url || to !== chatList.to) { aiObject.forget(); chatList.clear(); chatList.url = url; chatList.to = to }
        chatList.append({ mine: true, body: q, error: "" })
        chatList.append({ mine: false, body: "", error: "" })
        const service = JSON.stringify({ id: s.id, key: Cfg.keyOf(s), kind: s.kind, name: s.name, url: s.url ?? "", model: s.model ?? "", effort: s.effortLevel || "low",
            chars: Cfg.v.aiChars || (Cfg.isLocal(s) ? 6000 : 60000), extra: Cfg.v.aiExtra, igpu: Cfg.v.aiIgpu })
        if (!page) { aiObject.ask(service, q, "", "", ""); return }
        const mine = reading = { page: p }   // of its own: after Stop the same page can be asked about again
        // a world of its own, so the page can't change what we read
        p.mainFrame.runJavaScript("globalThis.reader?.text ?? (document.body ? document.body.innerText : '')", WebEngineScript.ApplicationWorld, body => { if (reading !== mine) return; reading = null; if (!(body ?? "").trim()) { chatList.setProperty(chatList.count - 1, "error", "There is no text to read on this page. Turn “Let it read this page” off to ask without it."); return } aiObject.ask(service, q, url, p.title, body || "") })
    }
    function stopAnswer() { reading = null; aiObject.stop(); pour() }
    property string more               // what came since the answer was last drawn: each time the whole of it is laid out
    function answer(text) { more += text; if (!drip.running) drip.start() }
    Timer { id: drip; interval: 80; onTriggered: win.pour() }
    function pour() {
        const i = chatList.count - 1, text = more
        more = ""
        if (i >= 0 && text) chatList.setProperty(i, "body", chatList.get(i).body + text)
    }
    function forgetChat() { reading = null; more = ""; aiObject.forget(); chatList.clear() }

    // --- what sites ask for ---
    readonly property var wants: ({
        [WebEnginePermission.PermissionType.MediaAudioCapture]: ["askCamera", "use your microphone", "microphone"],
        [WebEnginePermission.PermissionType.MediaVideoCapture]: ["askCamera", "use your camera", "camera"],
        [WebEnginePermission.PermissionType.MediaAudioVideoCapture]: ["askCamera", "use your camera and microphone", "camera"],
        [WebEnginePermission.PermissionType.DesktopVideoCapture]: ["askScreen", "see your screen", "device-desktop"],
        [WebEnginePermission.PermissionType.DesktopAudioVideoCapture]: ["askScreen", "see your screen and hear its sound", "device-desktop"],
        [WebEnginePermission.PermissionType.Notifications]: ["askNotifications", "send you notifications", "bell"],
        [WebEnginePermission.PermissionType.Geolocation]: ["askLocation", "know your location", "map-pin"],
        [WebEnginePermission.PermissionType.ClipboardReadWrite]: ["askClipboard", "read your clipboard", "clipboard"]
    })
    function dropAsks(page) { if (asks.some(a => a.page === page)) asks = asks.filter(a => a.page !== page) }
    function askPermission(permission, away, page) {
        const want = wants[permission.permissionType]
        const kept = Cfg.v.decided[decisionKey(permission)]
        if (away) { permission.deny(); return }   // an agent's page behind the user's back
        if (permission.permissionType === WebEnginePermission.PermissionType.MouseLock) { permission.grant(); return }   // for games. Qt WebEngine 6.12 refuses it on Wayland before it asks us
        if (!want || !Cfg.v[want[0]] || kept === false) permission.deny()
        else if (kept) permission.grant()
        else asks = [...asks, { permission, page }]
    }
    // the engine forgets decisions about the camera and microphone at once, so we keep them
    function decisionKey(p) { return p.origin.toString().replace(/\/$/, "") + " " + p.permissionType }
    function decisions(address) {
        const from = (address?.match(/^\w+:\/\/[^/]+/) ?? [""])[0]
        return Object.keys(Cfg.v.decided).filter(k => !address || k.split(" ")[0] === from).map(k => ({
            origin: k.split(" ")[0], permissionType: +k.split(" ")[1], state: Cfg.v.decided[k] ? WebEnginePermission.State.Granted : WebEnginePermission.State.Denied,
            reset: () => { const rest = Object.assign({}, Cfg.v.decided); delete rest[k]; Cfg.set("decided", rest) } }))
    }
    function keyDone(request) { for (let i = 0; i < tabs.count; i++) if (pageAt(i)?.keyRequest === request) pageAt(i).keyRequest = null }
    function decide(yes, once) {
        const a = asks.find(a => a.page === view)
        if (!a) return
        const p = a.permission
        asks = asks.filter(o => o !== a)
        if (!once && !Cfg.priv && wants[p.permissionType][0] === "askCamera") Cfg.set("decided", Object.assign({}, Cfg.v.decided, { [decisionKey(p)]: yes }))
        if (p.isValid) yes ? p.grant() : p.deny()
        if (yes && p.permissionType === WebEnginePermission.PermissionType.Notifications && !a.page.awake) keepAwake(a.page)   // asleep it couldn't
    }

    // --- downloads ---
    property var rates: root ? root.rates : ({})           // by number: how fast a download goes, and for how many seconds more
    property var fetching: root ? root.fetching : null     // all of them together, for the toolbar
    onRunningChanged: if (!root && !running) { rates = {}; fetching = null }
    Timer { interval: 1000; repeat: true; triggeredOnStart: true; running: !win.root && win.running > 0; onTriggered: win.measure() }
    function measure() {
        const all = downloads.filter(d => d.state === WebEngineDownloadRequest.DownloadInProgress), at = Date.now(), next = {}
        let got = 0, total = 0, speed = 0
        for (const d of all) {
            const was = rates[d.id], now = was ? (d.receivedBytes - was.got) / Math.max(0.2, (at - was.at) / 1000) : 0
            const rate = d.isPaused ? 0 : was?.speed ? was.speed * 0.7 + now * 0.3 : now     // steady enough to read
            next[d.id] = { got: d.receivedBytes, at, speed: rate, left: d.totalBytes > 0 && rate > 0 ? (d.totalBytes - d.receivedBytes) / rate : 0 }
            got += d.receivedBytes; total += d.totalBytes; speed += rate
        }
        rates = next
        const known = all.every(d => d.totalBytes > 0), one = all.length === 1 ? all[0] : null
        fetching = !all.length ? null : { share: known ? got / total : 0, amount: known ? Math.floor(got / total * 100) + " %" : Lib.size(got),
            speed: all.every(d => d.isPaused) ? "Paused" : speed ? Lib.size(speed) + "/s" : "", left: known && speed ? Lib.span((total - got) / speed) : "",
            what: `${one ? fileName(one) : all.length + " downloads"}: ${Lib.size(got)}${known ? " of " + Lib.size(total) : ""}` }
    }
    function downloadFolder() { return Cfg.v.downloadFolder || webProfile.downloadPath }
    function download(request) {
        request.downloadDirectory = downloadFolder()
        fetchedBy[request.id] = request.view?.job ?? ""
        const name = request.downloadFileName, chosen = saveAsked.find(a => a.whole === !!request.isSavePageDownload && (a.whole || request.view === a.page) && Date.now() - a.at < 300000), asks = (Cfg.v.askWhere || chosen) && !request.view?.job
        if (chosen) saveAsked = saveAsked.filter(a => a !== chosen)
        if (asks) { places[request.id] = ""; request.downloadFileName = `.${request.id}-${Date.now().toString(36)}.part` }   // a name of its own: two files can be called the same
        startDownload(request, name)   // at once: the engine drops what isn't accepted right away
        if (asks) saveAs.ask(request, name, (request.view ?? chosen?.page)?.win)
    }
    property var saveAsked: []         // {page, whole, at}: where and when the user chose "Save … as…". The server may take its time
    function saveNext(action) { main.saveAsked = [...main.saveAsked, { page: view, whole: action === WebEngineView.SavePage, at: Date.now() }].slice(-20); view.triggerWebAction(action) }
    property var fetchedBy: ({})       // the job whose page a download came from
    /// Still running, or not yet where it belongs.
    function busy(d) { return d.state === WebEngineDownloadRequest.DownloadInProgress || places[d.id] !== undefined }
    /// While the place isn't settled the file has a name that says nothing.
    function fileName(d) { const to = places[d.id]?.to; return to ? to.replace(/.*\//, "") : /^\.\d+-\w+\.part$/.test(d.downloadFileName) ? d.suggestedFileName : d.downloadFileName }
    property var places: root ? root.places : ({})          // where a download goes, by its number. Empty while the user is still choosing
    function rowOf(d, path, state) {
        const at = path || d.downloadDirectory + "/" + fileName(d), cut = at.lastIndexOf("/")
        return { id: d.id, url: d.url.toString(), downloadFileName: at.slice(cut + 1), downloadDirectory: at.slice(0, cut), receivedBytes: d.receivedBytes, state: state ?? d.state, interruptReasonString: d.interruptReasonString }
    }
    /// It has ended, and the file is where it stays.
    function ended(d, path, why) {
        const row = rowOf(d, path), at = row.downloadDirectory + "/" + row.downloadFileName
        if (path || places[d.id]) downloads = downloads.map(o => o === d ? row : o)
        delete places[d.id]
        Lib.addFile(row)
        if (d.state !== WebEngineDownloadRequest.DownloadCompleted) last.news(row.downloadFileName + " couldn't be downloaded", "Show", () => last.place = "downloads")
        else if (why) last.news(`It is in ${row.downloadDirectory}, because there it couldn't be saved: ${why}`, "Show", () => Store.show(row.downloadDirectory))
        else last.news(row.downloadFileName + " downloaded", "Open", () => Store.show(at))
    }
    function look(d) {
        const to = places[d.id]
        if (d.state === WebEngineDownloadRequest.DownloadCancelled) delete places[d.id]
        else if (d.state === WebEngineDownloadRequest.DownloadInterrupted || d.state === WebEngineDownloadRequest.DownloadCompleted && to === undefined) ended(d)
        else if (d.state === WebEngineDownloadRequest.DownloadCompleted && to) Store.moveFile(d.id, d.downloadDirectory + "/" + d.downloadFileName, to.to, to.over)
    }
    Connections { target: Store; enabled: !win.root; function onMoved(id, path, why) { const d = win.downloads.find(d => d.id === id); if (d) win.ended(d, path, why) } }
    function forgetDownloads() { main.downloads = downloads.filter(busy); Lib.forgetFiles() }
    function startDownload(request, name) {
        downloads = [request, ...downloads]
        // a tab that was only opened for it has nothing to show
        const p = request.view
        if (p && allPages().includes(p)) p.onlyFor.start()
        request.stateChanged.connect(() => {
            downloads = downloads.slice()
            look(request)
        })
        request.accept()
        last.news("Downloading " + name, "Show", () => last.place = "downloads")
    }
    FileDialog {
        id: saveAs
        parentWindow: win.last
        property var queue: []         // one after the other
        fileMode: FileDialog.SaveFile
        function ask(d, name, from) { queue = [...queue, { d, name, from }]; if (queue.length === 1) show() }
        property string folder: ""     // the last one they chose: files often come in groups
        function show() { const from = queue[0].from; parentWindow = win.windows().includes(from) && from.visible ? from : win.last; selectedFile = "file://" + (folder || win.downloadFolder()).split("/").map(encodeURIComponent).join("/") + "/" + encodeURIComponent(queue[0].name); open() }
        function next() { queue = queue.slice(1); if (queue.length) Qt.callLater(show) }
        onAccepted: {
            const d = queue[0].d
            const to = decodeURIComponent(selectedFile.toString().replace("file://", ""))
            folder = to.replace(/\/[^/]*$/, "")
            if (win.places[d.id] === "") { win.places[d.id] = { to, over: Store.exists(to) }; win.look(d) }   // the dialog has asked whether to replace it
            next()
        }
        onRejected: {
            const d = queue[0].d
            delete win.places[d.id]
            win.downloads = win.downloads.filter(o => o !== d)
            if (d.state === WebEngineDownloadRequest.DownloadInProgress) d.cancel()
            else if (d.state === WebEngineDownloadRequest.DownloadCompleted) Store.moveFile(d.id, d.downloadDirectory + "/" + d.downloadFileName, "", false)
            next()
        }
    }

    // --- the tabs of last time ---
    property bool saves: true          // the last lists could be written
    property var closedKept: null      // the list as it was last written
    readonly property bool keepsTabs: !Cfg.priv && Cfg.v.remember
    function keepSession() { if (root) root.keepSession(); else if (keepsTabs) sessionTime.start() }   // not restart: a page that changes its title every second would keep it from ever being saved
    function writeSession(again) {
        sessionTime.stop()
        if (!keepsTabs) return
        const list = []
        let n = 0      // only windows that have something to come back with are counted
        for (const w of windows()) {
            const own = []
            for (let i = 0; i < w.tabs.count; i++) { const t = w.tabOf(i, again); if (t) own.push(n ? Object.assign(t, { window: n }) : t) }
            if (own.length) { list.push(...own); n++ }
        }
        if (!list.length && !tabs.count) return
        // tabs from last time that nobody opened yet wait on
        const have = new Set(list.map(t => t.url))
        list.push(...(list.length ? lastTabs.filter(t => !have.has(t.url)).slice(0, 1000).map(t => Object.assign({}, t, { again: false, open: false })) : lastTabs))
        const fine = Store.write("session.json", JSON.stringify(list))
        if (!fine && saves) last.news("The latest changes couldn't be saved. Is the disk full?")
        saves = fine
        if (closedKept !== closed) { closedKept = closed; Store.write("closed.json", JSON.stringify(closed.filter(c => !c.quiet).slice(-30))) }
    }
    /// A tab as it is written down.
    function tabOf(i, again) {
        const page = pageAt(i), url = page?.address
        return !url ? null : { url, title: tabs.get(i).title, icon: tabs.get(i).favicon, pinned: tabs.get(i).pinned, again: !!again, job: page.lent ? "" : tabs.get(i).job, space: tabs.get(i).space || undefined, open: i === current, side: pair?.left === page ? "left" : pair?.right === page ? "right" : undefined, used: page.used, trail: Lib.keeps ? page.trail() : null }
    }
    Timer { id: sessionTime; interval: 1500; onTriggered: win.writeSession() }
    function restore() {
        const all = lastTabs
        lastTabs = []
        fill(all.filter(t => !t.window))
        for (const n of new Set(all.map(t => t.window).filter(n => n))) another(all.filter(t => t.window === n))
        warm.restart()
        // when a page takes the whole browser down, the next start must not open it again by itself
        Store.write("starting.json", "1")
        safe.restart()
    }
    function fill(list) {
        // they load when they are first shown, only the ones used last do it by themselves
        let open = null
        const sides = {}
        for (const t of list) {
            const job = agent?.find(t.job)?.key ?? "", place = groupEnd(job)
            tabs.insert(place, { title: t.title || t.url, favicon: t.icon ?? "", start: t.url, pinned: !!t.pinned, audible: false, muted: false, asleep: true, paused: false, job, space: spaceOf(t.space) })
            const page = pageAt(place)
            page.used = Number(t.used) || 0
            const pages = Array.isArray(t.trail?.pages) ? t.trail.pages.filter(p => typeof p === "string") : [], at = pages[t.trail?.at] === t.url ? t.trail.at : pages.lastIndexOf(t.url)
            if (at >= 0) { page.older = pages.slice(Math.max(0, at - 50), at); page.newer = pages.slice(at + 1, at + 51) }
            if (t.open || !open) open = page
            if (t.side && !job) sides[t.side] = page
        }
        if (sides.left && sides.right) pair = sides
        if (tabs.count > list.length && pageAt(0).home) tabs.remove(0)
        for (let i = 0; i < tabs.count; i++) if (pageAt(i) === open) select(i)
    }
    Timer { id: safe; interval: 8000; onTriggered: Store.write("starting.json", "0") }
    /// What sites stored themselves can only go while no page uses it.
    function signOut() {
        if (!Cfg.priv) { restart("forget"); return }
        blocker.deleteCookies(webProfile)
        say("Signed out of sites that use cookies")
    }
    // Asked from pages that can be gone when the answer comes, and what was written there goes with them.
    function askSignOut() { say("Sign out of all sites? Drafts and offline files that sites keep here go too.", Cfg.priv ? "Sign out" : "Sign out and restart", signOut) }
    function askForgetAll() {
        say("Delete the history, sign-ins and all that sites stored?", Cfg.priv ? "Delete" : "Delete and restart", () => { Lib.setHistory([]); main.forgetPast(); webProfile.clearHttpCache(); Cfg.set("zooms", {}); main.lastTabs = []; signOut() })
    }
    function askRemove(id, host) { say(`Remove the password for ${host}?`, "Remove", () => Vault.remove(id)) }
    function resetTo(next) {
        const old = Cfg.v
        Cfg.replace(next)
        say("These settings are back to normal", "Undo", () => {     // only these, and only where nobody has chosen something else since
            const now = Object.assign({}, Cfg.v)
            for (const key of Object.keys(next)) if (old[key] !== next[key] && now[key] === next[key]) now[key] = old[key]
            Cfg.replace(now)
        })
    }
    function sortMarks() { const old = Lib.bookmarks, made = [...old].sort((a, b) => a.title.localeCompare(b.title)); Lib.setBookmarks(made); say("Bookmarks sorted", "Undo", () => Lib.undoMarks(old, made)) }
    function forgetLast() { const old = lastTabs; lastTabs = []; keepSession(); say("Forgotten", "Undo", () => { lastTabs = old; keepSession() }) }
    function restart(why) { main.quit(why ?? "restart") }

    // with tabs at the top the sidebar has little in it, so it is remembered apart
    readonly property string sideKey: Cfg.v.tabs === "top" ? "sidebarTop" : "sidebar"
    // half a screen has no room for it: there it lies over the page and goes away again
    readonly property bool narrow: width < (asking ? 1200 : 900) && Cfg.v.tabs !== "top"
    readonly property bool sideFixed: Cfg.v[sideKey] && !narrow
    onNarrowChanged: sidePeek = false
    function toggleSide() { if (narrow) sidePeek = !sidePeek; else Cfg.set(sideKey, !Cfg.v[sideKey]) }

    // --- start and end ---
    readonly property string secret: root ? root.secret : Math.random().toString(36).slice(2) + Math.random().toString(36).slice(2)   // marks messages from our own scripts
    function builtIn(name, code, world) {
        const script = WebEngine.script()
        script.name = name
        script.sourceCode = code
        script.worldId = world
        script.injectionPoint = WebEngineScript.DocumentCreation
        script.runsOnSubFrames = true
        return script
    }
    function signFor(url) { return Store.mark(secret, hostOf(url)) }
    // What the filters run in pages before their own scripts, by host, the latest last. For all pages, because a new site
    // gets a new process, and scripts of a single tab come there too late.
    property var shields: ({})
    function shield(url, frame) {
        if (root) { root.shield(url, frame); return }
        const kind = frame ? "frame " : "page ", key = kind + hostOf(url)
        const known = shields[key], code = known ? "" : blocker.scripts(url, signFor(url), frame)
        if (!known && !code) return     // nothing to do there, or the filters aren't ready yet
        // not [a, b] = []: this JavaScript engine leaves an old value in b
        const made = known ? null : JSON.parse(code)
        const own = known ?? [builtIn("filters", made[0], WebEngineScript.MainWorld), builtIn("hiding", made[1], WebEngineScript.ApplicationWorld)]
        delete shields[key]
        shields[key] = own
        if (known) return
        own.forEach(s => webProfile.userScripts.insert(s))
        const all = Object.keys(shields).filter(k => k.startsWith(kind))
        if (all.length > 8) { shields[all[0]].forEach(s => webProfile.userScripts.remove(s)); delete shields[all[0]] }
    }
    Connections {
        target: blockerObject
        function onFramed(url) { win.shield(url, true) }
        function onListedChanged() { const r = win.refresh; win.refresh = null; if (r && win.allPages().includes(r.page) && r.page.loads === r.loads) r.page.reload(); if (win.scriptState && win.scriptState !== win.scriptsNeed()) win.loadScripts() }   // new filters
    }
    property string scriptState
    function loadScripts() {
        if (root) return root.loadScripts()
        const list = Cfg.v.scripts ? JSON.parse(Store.scripts()) : [], own = []
        scriptState = scriptsNeed()
        if (Cfg.v.gpc) own.push(builtIn("gpc", `Object.defineProperty(Navigator.prototype, "globalPrivacyControl", { get: () => true, enumerable: true, configurable: true })`, WebEngineScript.MainWorld))
        // the seed is made from the secret, which itself never goes to a page
        if (Cfg.v.disguise) own.push(builtIn("disguise", Store.disguise(Store.mark(secret, "disguise"), Cfg.v.allowed), WebEngineScript.MainWorld))
        shields = {}
        if (agentHook) own.push(builtIn("agent", agentHook, WebEngineScript.MainWorld))
        own.push(logins.script())
        // the engine's own frame around the field you type in is bright orange. Where a site has its own, that one stays
        own.push(builtIn("ring", `{ const sheet = new CSSStyleSheet(); sheet.replaceSync(":where(:focus-visible) { outline-color: light-dark(#0f766e, #5eead4) }"); document.adoptedStyleSheets = [...document.adoptedStyleSheets, sheet] }`, WebEngineScript.ApplicationWorld))
        webProfile.userScripts.collection = own.concat(list.map(s => {
            const script = WebEngine.script()
            script.name = s.name
            script.sourceCode = s.code     // a // ==UserScript== header says on which pages it runs
            script.worldId = WebEngineScript.UserWorld
            if (!/@run-at/.test(s.code)) script.injectionPoint = WebEngineScript.DocumentReady
            return script
        }))
        return list.length
    }
    property var extensionManager: null    // made only for people who have extensions
    function addExtension(path) {
        if (root) { root.addExtension(path); return }
        if (!extensionManager) {
            extensionManager = webProfile.extensionManager
            extensionManager.loadFinished.connect(e => {
                if (e.error) { last.news("The extension couldn't be loaded: " + e.error); return }
                extensionManager.setExtensionEnabled(e, true)   // Qt leaves it off
                if (!Cfg.v.extensions.includes(e.path)) Cfg.set("extensions", [...Cfg.v.extensions, e.path])
            })
        }
        extensionManager.loadExtension(path)
    }
    function scriptsNeed() { return JSON.stringify([Cfg.v.scripts, Cfg.v.gpc, Cfg.v.disguise, Cfg.v.blockAds, Cfg.v.allowed, blocker.listed]) }
    function applyBlocking() {
        blocker.https = Cfg.v.https
        blocker.enabled = Cfg.v.blockAds
        blocker.gpc = Cfg.v.gpc
        blocker.blockCookies(Cfg.v.blockCookies)
        blocker.allowSites(Cfg.v.allowed)
        blocker.useLists(Cfg.v.cookieBars, Cfg.v.filterLanguages || Store.languages(), Cfg.v.filterUrls, Cfg.v.filterOwn)
    }
    property string engineAgent        // names Qt WebEngine
    property string plainAgent: root ? root.plainAgent : ""         // the same without it: more sites work and we stand out less
    function applyProfile() {
        blocker.agent = Cfg.v.userAgent ? "" : engineAgent
        webProfile.httpUserAgent = Cfg.v.userAgent || plainAgent
        if (Cfg.v.disguise) webProfile.clientHints.platformVersion = ""     // the exact kernel
        if (Cfg.v.language) webProfile.httpAcceptLanguage = Cfg.v.language
        if (spelledWith !== Cfg.spellWith) spell()
        if (Cfg.v.protectedVideo && !videoAsked && !Cfg.priv) { videoAsked = true; Store.getVideo() }
    }
    property var notes: ({})           // what a click on a notification does, by its number
    property int noteIds: 0
    function tell(title, text, clicked) { notes[++noteIds] = clicked; Store.notify(noteIds, title, text) }
    property bool videoAsked: false
    property string spelledWith: "-"
    function spell() {
        spelledWith = Cfg.spellWith
        const ready = Store.spelling(spelledWith).split(" ").filter(code => code)
        if (!ready.length && !webProfile.spellCheckEnabled) return   // the engine complains when it has no dictionaries at all
        webProfile.spellCheckLanguages = ready
        webProfile.spellCheckEnabled = ready.length > 0
    }
    Connections {
        target: Store
        enabled: !win.root
        function onSpelled(why) { if (!why) win.spell(); else if (win.last.place) win.last.news("The dictionary isn't there: " + why) }
        function onVideo(why) {
            if (why) win.videoAsked = false
            if (!Cfg.v.protectedVideo) return   // turned off meanwhile
            if (why) win.last.news("Widevine isn't there: " + why + ". Turn it on again to try once more.")
            else { Cfg.needsRestart = true; win.last.news("Protected video plays after a restart", "Restart now", () => win.restart()) }
        }
    }
    Connections { target: Cfg; enabled: !win.root; function onVChanged() { win.rankTabs(); if (win.awakeTabs().some(p => !p.url.toString())) warm.restart(); win.applyBlocking(); win.applyProfile(); if (win.scriptState !== win.scriptsNeed()) win.loadScripts() } }

    WebEngineProfilePrototype {
        id: kept
        storageName: "web"
        persistentStoragePath: Store.folder("web")
        cachePath: Store.folder("webcache")
        httpCacheMaximumSize: Cfg.first.cacheMb * 1048576   // can be set only once
    }
    Component { id: forgetful; WebEngineProfile { offTheRecord: true } }
    Component.onCompleted: {
        if (root) return
        webProfile = Cfg.priv || !Cfg.v.remember ? forgetful.createObject(win) : kept.instance()
        if (!blocker.guard(webProfile)) { console.error("no ad blocking or cookie filter, not starting"); Qt.exit(1); return }
        engineAgent = webProfile.httpUserAgent
        plainAgent = engineAgent.replace(/ QtWebEngine\/\S+/, "")
        applyBlocking()
        applyProfile()
        loadScripts()
        webProfile.downloadRequested.connect(download)
        webProfile.presentNotification.connect(n => { 
            const from = n.origin.toString().replace(/\/$/, "") + "/", at = Date.now()
            n.show()
            tell(n.title, `${hostOf(from)}\n${n.message}`.trim(), () => {   // whose it is comes first: the end can be cut off
                // shortcut: the engine doesn't say which tab it was. Of two accounts it is the one whose title changed at that moment
                const fits = []
                for (const p of allPages()) if ((p.address + "/").startsWith(from)) fits.push(p)
                if (fits.length) { const p = fits.sort((a, b) => Math.abs(a.titled - at) - Math.abs(b.titled - at))[0]; last = p.win; p.win.select(p.index) }
                n.click()
            })
        })
        if (!Cfg.priv) for (const path of Cfg.v.extensions) addExtension(path)

        const wanted = Store.wanted()
        lastTabs = keepsTabs ? Lib.read("session.json") : []
        closed = keepsTabs ? Lib.read("closed.json").filter(c => Array.isArray(c.trail?.pages)).map((c, i) => Object.assign({ id: `old ${i}` }, c)) : []
        closedKept = closed
        const fell = keepsTabs && Store.read("starting.json") === "1"
        if (fell) { Store.write("starting.json", "0"); say("The browser didn't start well last time, so your tabs wait here.") }
        else if (lastTabs.length && (Cfg.v.startWith === "tabs" || lastTabs[0].again)) restore()
        else {
            const pinned = lastTabs.filter(t => t.pinned)
            if (pinned.length) { const rest = lastTabs.filter(t => !t.pinned); lastTabs = pinned; restore(); lastTabs = rest }
        }
        if (wanted) open(blocker.toUrl(wanted, Cfg.searchUrl))
        else if (!tabs.count || Cfg.v.startWith !== "tabs" && !tabs.get(0).start) newTab()
        if (!Cfg.v.welcomed && !Cfg.priv && !wanted) place = "welcome"
        if (Cfg.v.openAt) { const part = Cfg.v.openAt; Cfg.set("openAt", ""); settings(part) }
        if (!Cfg.priv) Store.listen()
        const hurt = Cfg.priv ? "" : Store.damaged()
        if (hurt) news(`Couldn't be read and was put aside: ${hurt}`, "Show", () => Store.show(Store.folder(hurt.startsWith("settings") ? "config" : "data")))
    }
    property var refresh: null         // {page, loads}: it waits for the new filters
    property bool quitting: false
    property string lose               // what the user knows will end with the window
    property bool despite: false       // they know that the disk is full
    /// What is lost without any page noticing.
    function unfinished(stays) {
        const made = logins.questions.find(q => q.made), files = stays ? 0 : downloads.filter(busy).length
        return [logins.making.length || made ? `The new password for ${(logins.making[0] ?? made).host} isn't saved yet` : logins.importing.length ? "Passwords are still being imported" : logins.saving.length ? "A password is still being saved" : "",
            files ? files === 1 ? "A download isn't finished" : `${files} downloads aren't finished` : "", stays && agent?.working ? "An agent is still working in this window" : ""].filter(Boolean).join(". ")
    }
    property bool leavingAll: false
    function goesOn(without) { return windows().some(w => !(without ?? [win]).includes(w) && w.visible) }
    /// Everything ends. With several windows the pages of each are asked, one window after the other, and none closes before all agree.
    /// `known` is what they know will be lost, `given` the pages {page, loads, why} they have given up. After each such answer it
    /// begins again: they took their time, and meanwhile somebody may have written elsewhere, or closed or opened a window.
    function quit(starts, known, given, over) {
        if (root) { root.quit(starts, known, given, over); return }
        const all = windows().filter(w => w.visible), lost = given ?? [], of = w => lost.filter(g => g.page?.win === w)
        if (all.length === 1) {
            const w = all[0]
            w.again = starts
            w.waved = of(w)
            if (known !== undefined) w.lose = known
            if (starts || known !== undefined) w.quitting = true
            w.despite = !!over
            w.close()
            return
        }
        const lack = () => [...new Set(windows().filter(w => w.visible).map((w, i) => w.unfinished(i > 0)).filter(Boolean))].join(". "), ends = lack(), count = all.reduce((n, w) => n + w.tabs.count, 0)
        if (Cfg.v.confirmClose && !starts && known === undefined) { last.say(`Close ${count} tabs in ${all.length} windows?`, "Close them", () => quit(starts, "")); return }
        if (ends && ends !== known) { last.say(ends, "Close anyway", () => quit(starts, ends, lost, over)); return }
        const step = i => {
            const w = all[i]
            if (!w) {
                // the pages took their time, too: a download can have begun, or a window
                if (lack() && lack() !== known || goesOn(all)) quit(starts, known ?? "", lost, over)
                else if (finish(starts, known ?? "", over)) Qt.exit(0)
                return
            }
            w.waved = of(w)
            const asks = w.askAll(() => {
                const more = w.waved.filter(g => g.why && !lost.some(o => o.page === g.page && o.loads === g.loads))
                if (more.length) quit(starts, known ?? "", [...lost, ...more], over); else step(i + 1)
            })
            if (!asks) step(i + 1)
        }
        step(0)
    }
    /// This window goes, the others stay. Its tabs can be opened again there.
    function part() {
        for (const j of agent?.jobs ?? []) if (j.open) j.stop()     // first: what was lent to them is the user's again
        const had = []
        for (let i = 0; i < tabs.count; i++) { const p = pageAt(i); if (!p.home && (!p.job || p.seen)) had.push(shut(p, i)) }
        main.closed = [...closed, ...had].slice(-1000)
        if (main.last === win) main.last = windows().find(w => w !== win && w.visible)
        sure = quitting = false
        lose = ""
        if (root) { root.others = root.others.filter(w => w !== win); root.keepSession(); Qt.callLater(() => win.destroy()); return true }
        const was = closed
        leavingAll = true       // the last tab leaves an empty one
        for (let i = tabs.count - 1; i >= 0; i--) if (!pageAt(i).home) closeTab(i)
        leavingAll = false
        closed = was
        place = ""
        visible = false         // it comes back when an agent starts something, see Agents.add
        keepSession()
        return false
    }
    onClosing: event => {
        const stays = goesOn()
        if (Cfg.v.confirmClose && tabs.count > 1 && !quitting) {
            event.accepted = false
            say(`Close ${tabs.count} tabs?`, "Close them", () => { quitting = true; win.close() })
            return
        }
        const starts = again, over = despite, anew = lost => { again = starts; quitting = true; lose = lost; despite = over; win.close() }
        again = ""
        despite = false
        const ends = unfinished(stays), known = lose
        if (ends && ends !== known) { event.accepted = quitting = sure = false; waved = []; say(ends, "Close anyway", () => anew(ends)); return }
        if (askAll(() => anew(known))) { event.accepted = false; return }
        if (stays) { event.accepted = part(); return }
        if (!main.finish(starts, known, over)) event.accepted = quitting = sure = false
        else if (root) Qt.callLater(Qt.exit, 0)      // the first one is hidden and would stay
    }
    /// The last step, when nobody objects any more. Says whether the window may go.
    function finish(starts, known, over) {
        writeSession(starts)
        agent?.write()
        Cfg.flush()
        Lib.flush()
        if (!Store.saved() && !over) {
            last.say("The latest changes couldn't be saved. Is the disk full?", "Close anyway", () => quit(starts, known, [], true))
            return false
        }
        // only now: what sites store after a restart that was called off would be deleted too
        if (starts === "forget") {
            blocker.deleteCookies(webProfile)
            if (!Store.forgetSites()) { last.say("Signed out of sites that use cookies. The others are still signed in: this couldn't be written down. Is the disk full?"); return false }
        }
        if (safe.running) Store.write("starting.json", "0")
        for (const d of downloads.filter(busy))
            if (d.state === WebEngineDownloadRequest.DownloadCompleted) Lib.addFile(rowOf(d, Store.keepFile(d.downloadDirectory + "/" + d.downloadFileName, fileName(d))))   // it is here, only not yet where they want it
            else Lib.addFile(rowOf(d, "", WebEngineDownloadRequest.DownloadInterrupted))
        if (starts) Store.restart()   // only now: it waits for this one to end
        return true
    }
    Connections {
        target: Store
        enabled: !win.root
        function onOpened(address) {
            const w = address ? win.last : win.visible ? win.another() : win    // started once more, on another workspace perhaps
            if (address) w.view.home ? w.go(address) : w.open(win.blocker.toUrl(address, Cfg.searchUrl))
            w.come()
        }
        function onNotified(id, clicked) {
            const n = win.notes[id]
            delete win.notes[id]
            if (!clicked || !n) return
            n()
            win.last.come()
        }
    }

    Blocker { id: blockerObject }
    // shortcut: each window asks by itself, so an Ollama that was started from one ends with it. One for all when somebody minds
    Ai {
        id: aiObject
        onToken: text => win.answer(text)
        onBusyChanged: if (!busy) win.pour()
        onFailed: why => { if (chatList.count) chatList.setProperty(chatList.count - 1, "error", why) }
    }
    Loader { id: agentLoader; active: !win.root && Cfg.v.agent && !Cfg.priv; sourceComponent: Agents { win: browserWindow } }
    ListModel { id: chatList; property string url; property string to }
    ListModel { id: tabList }

    // The page gets these first, as in other browsers: Ctrl+B makes text bold in an editor. What it doesn't use comes back.
    readonly property var pageFirst: actions.filter(a => ["back", "forward", "ask", "find", "bookmark", "reader", "logins", "bookmarks", "history", "downloads", "settings", "split", "sidebar", "zoomIn", "zoomOut", "zoomReset", "print", "search", "findNext", "findPrevious", "save", "source"].includes(a.id))
    function allKeys(a) { return [keysOf(a.id), ...(Cfg.v.keys[a.id] === undefined ? a.more ?? [] : [])] }
    readonly property string pageKeys: pageFirst.reduce((all, a) => [...all, ...allKeys(a)], []).join("\n")
    onPageKeysChanged: Store.pageFirst(pageKeys)
    Instantiator {
        model: win.actions
        Shortcut {
            required property var modelData
            sequences: win.allKeys(modelData)
            context: Qt.ApplicationShortcut
            enabled: win.mine && !win.capturing
            onActivated: modelData.run()
        }
    }
    Instantiator {
        model: 9
        Shortcut {
            required property int index
            sequence: "Ctrl+" + (index + 1)
            context: Qt.ApplicationShortcut
            enabled: win.mine
            onActivated: { const own = win.listed(); if (index === 8) win.select(own[own.length - 1]); else if (index < own.length) win.select(own[index]) }
        }
    }
    Shortcut {
        sequence: "Escape"
        context: Qt.ApplicationShortcut
        enabled: win.mine && !win.capturing && (win.finding || win.place !== "" || win.full || win.sidePeek) && !popup.opened && !markEditor.opened && !logins.listing
        onActivated: if (win.sidePeek) win.sidePeek = false; else if (win.finding) { win.finding = false; win.view.findText(""); win.view.forceActiveFocus() } else if (win.place) win.place = ""; else win.fullScreen()
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        Rectangle {
            id: toolbar
            visible: !win.bare
            Layout.fillWidth: true
            Layout.preferredHeight: Cfg.rowHeight + 2 * Cfg.gap
            color: Cfg.surface

            RowLayout {
                anchors { fill: parent; leftMargin: Cfg.gap; rightMargin: Cfg.gap }
                spacing: Cfg.gap / 2
                component Tool: Btn { property string label; quiet: true; text: Cfg.v.toolbarLabels && win.width > 1100 ? label : ""; hint: label }

                Rectangle {
                    visible: Cfg.priv
                    Layout.preferredWidth: privRow.width + 20
                    Layout.preferredHeight: Cfg.rowHeight - 6
                    radius: Cfg.radius
                    color: Cfg.text
                    Row { id: privRow; anchors.centerIn: parent; spacing: 6; Icon { name: "eye-off"; color: Cfg.bg; size: 16; anchors.verticalCenter: parent.verticalCenter } Txt { text: "Private"; color: Cfg.bg; font.weight: 600 } }
                }
                Btn { quiet: true; glyph: "layout-sidebar"; on: win.sideFixed || win.sidePeek; hint: "Sidebar (" + win.keysOf("sidebar") + ")"; onClicked: win.toggleSide() }
                Btn { quiet: true; glyph: "arrow-left"; hint: "Back (" + win.keysOf("back") + ")"; enabled: win.place !== "" || (win.view?.canBack ?? false); onClicked: win.uncover() || win.view.step(-1); TapHandler { acceptedButtons: Qt.RightButton; onTapped: win.wayMenu(parent, -1) } }
                Btn { quiet: true; glyph: "arrow-right"; hint: "Forward (" + win.keysOf("forward") + ")"; enabled: win.view?.canAhead ?? false; onClicked: win.view.step(1); TapHandler { acceptedButtons: Qt.RightButton; onTapped: win.wayMenu(parent, 1) } }
                Btn {
                    readonly property bool loading: win.view?.loading ?? false
                    quiet: true
                    glyph: loading ? "x" : "refresh"
                    hint: loading ? "Stop loading" : "Reload (" + win.keysOf("reload") + ")"
                    enabled: !(win.view?.home ?? true)
                    onClicked: loading ? win.view.stop() : win.reload()
                }
                Tool { visible: Cfg.v.btnHome && win.width >= 760; glyph: "home"; label: "Home"; onClicked: win.goHome() }

                Field {
                    id: address
                    Layout.fillWidth: true
                    Layout.minimumWidth: 160
                    leftPadding: Cfg.rowHeight + 4
                    rightPadding: Cfg.rowHeight * (1 + (loginButton.visible ? 1 : 0) + (win.view?.readable ? 1 : 0)) + 4
                    placeholderText: "Search with " + Cfg.searchName + " or type an address"
                    // red: anyone on the network can read this page
                    readonly property bool plain: win.distrusted || /^http:/.test(win.view?.address ?? "") && !Cfg.isLocal({ url: win.view.address })
                    color: Cfg.v.plainRed && !activeFocus && plain ? Cfg.bad : Cfg.text
                    onAccepted: {
                        const s = hints.at(hints.index), empty = win.view?.home && !win.view.job ? win.view : null
                        if (!(s?.tab >= 0)) { win.go(s ? s.url : added && text === added ? Lib.safeOf(added) : text); return }
                        win.select(s.tab)
                        if (empty) win.closeTab(win.placeOf(empty))   // it was only opened to look for this
                    }
                    property string typed      // by the user, without what we added
                    property string added      // the whole, while it has something from us
                    /// The host they are typing, if they know one: "gith" goes to github.com. Not while they delete.
                    function complete() {
                        added = ""
                        const more = text.length > typed.length && cursorPosition === text.length ? Lib.hostLike(text) : ""
                        typed = text
                        if (more) { text += more.slice(typed.length); added = text; select(text.length, typed.length) }
                    }
                    onActiveFocusChanged: {
                        typed = added = ""
                        if (activeFocus) { win.place = ""; selectAll() }
                        // left alone, it always says where the page really is
                        else { text = win.view?.address ?? ""; showName(); hints.close() }
                    }
                    /// Whose page it is stands at the end of the name: www.mybank.cz.login.evil.com is evil.com.
                    function showName() { cursorPosition = 0; cursorPosition = text.match(/^(?:blob:)?\w+:\/\/[^\/?#]*/)?.[0].length ?? 0 }
                    onTextChanged: if (!activeFocus) showName()
                    onWidthChanged: if (!activeFocus) showName()
                    onTextEdited: { complete(); hints.search(typed) }
                    Keys.onEscapePressed: { hints.close(); win.view.home ? address.clear() : win.view.forceActiveFocus() }
                    Keys.onDownPressed: hints.move(1)
                    Keys.onUpPressed: hints.move(-1)

                    Btn {
                        quiet: true
                        x: 2; y: 2; width: height; height: parent.height - 4
                        glyphSize: 17
                        glyph: address.activeFocus || (win.view?.home ?? true) ? "search" : address.plain ? "lock-open" : !win.view.broken && /^https:/.test(win.view.address) ? "lock" : "info-circle"
                        danger: !address.activeFocus && address.plain
                        hint: "About this site"
                        enabled: !(win.view?.home ?? true)
                        onClicked: site.show(this)
                    }
                    Btn {
                        visible: Cfg.v.btnBookmark && !(win.view?.home ?? true)
                        readonly property bool marked: Lib.isMarked(win.view?.address ?? "")
                        quiet: true
                        x: parent.width - width - 2; y: 2; width: height; height: parent.height - 4
                        glyphSize: 17
                        glyph: marked ? "star-filled" : "star"
                        on: marked
                        hint: marked ? "Remove bookmark" : "Bookmark this page (" + win.keysOf("bookmark") + ")"
                        onClicked: win.mark()
                    }
                    Btn {
                        visible: win.view?.readable ?? false
                        quiet: true
                        x: parent.width - width * (1 + (Cfg.v.btnBookmark ? 1 : 0) + (loginButton.visible ? 1 : 0)) - 2; y: 2; width: height; height: parent.height - 4
                        glyphSize: 17
                        glyph: "book"
                        on: win.view?.reading ?? false
                        hint: (on ? "Back to the whole page" : "Read without distractions") + " (" + win.keysOf("reader") + ")"
                        onClicked: win.view.read()
                    }
                    Btn {
                        id: loginButton
                        visible: logins.here.length > 0
                        quiet: true
                        x: parent.width - width * (Cfg.v.btnBookmark ? 2 : 1) - 2; y: 2; width: height; height: parent.height - 4
                        glyphSize: 17
                        glyph: "key"
                        hint: "Fill in a login (" + win.keysOf("logins") + ")"
                        onClicked: logins.show("keys")
                    }
                    Popup {
                        id: hints
                        property var found: []
                        property int index: -1
                        function at(i) { return opened ? found[i] : undefined }
                        function search(text) {
                            const open = []
                            for (let i = 0; i < tabList.count; i++) { const p = win.pageAt(i); if (!p.home && i !== win.current) open.push({ url: p.address, title: tabList.get(i).title, tab: i }) }
                            const short = Lib.shortcutOf(text)
                            found = [...(short ? [{ kind: "search", url: text, title: short.words, site: short.site, tab: -1 }] : []), ...Lib.suggest(text, open)]
                            index = -1
                            found.length ? open_() : close()
                        }
                        function open_() { if (!opened) open() }
                        function move(by) { index = Math.max(-1, Math.min(found.length - 1, index + by)) }
                        y: address.height + 4
                        width: address.width
                        padding: 6
                        closePolicy: Popup.CloseOnPressOutsideParent
                        background: Rectangle { color: Cfg.surface2; radius: Cfg.radius; border.color: Cfg.line }
                        contentItem: Column {
                            Repeater {
                                model: hints.found
                                AbstractButton {
                                    id: hint
                                    required property var modelData
                                    required property int index
                                    width: parent.width
                                    height: Cfg.rowHeight
                                    focusPolicy: Qt.NoFocus
                                    Accessible.name: modelData.title
                                    onClicked: { hints.index = index; address.accepted() }
                                    background: Rectangle { radius: Cfg.radius; color: hints.index === hint.index || hint.hovered ? Cfg.surface3 : "transparent" }
                                    contentItem: RowLayout {
                                        spacing: 10
                                        Icon { name: ({ tab: "external-link", bookmark: "star", history: "clock", search: "search" })[hint.modelData.kind]; Layout.leftMargin: 6 }
                                        Txt { text: hint.modelData.title; Layout.maximumWidth: hint.width * 0.5 }
                                        Txt { text: hint.modelData.kind === "tab" ? "Switch to this tab" : hint.modelData.kind === "search" ? "Search on " + hint.modelData.site : hint.modelData.url; size: 13; color: Cfg.text3; Layout.fillWidth: true }
                                    }
                                }
                            }
                        }
                    }
                }

                Btn { visible: Cfg.v.btnZoom && win.width >= 760 && !!win.view && win.view.zoom !== Cfg.v.zoom; quiet: true; text: (win.view?.zoom ?? 100) + " %"; hint: "Back to normal size"; onClicked: win.zoom(0) }
                Tool {
                    visible: Cfg.v.btnShield
                    readonly property bool off: !Cfg.v.blockAds || win.siteAllowed(win.host())
                    glyph: off ? "shield-off" : "shield"
                    badge: { win.blocker.total; const n = win.blocker.blockedOn(win.host()); return !off && n ? n : "" }
                    label: off ? "Ads are not blocked here" : "Blocked ads and trackers"
                    text: ""
                    onClicked: win.view.home ? win.settings("privacy") : site.show(this)
                }
                Tool {
                    visible: Cfg.v.btnDownloads && (win.downloads.length > 0 || Cfg.v.toolbarLabels || win.width > 900)
                    id: fetched
                    readonly property var now: win.fetching
                    property real widest: 0    // the buttons beside it shouldn't move with every number
                    onNowChanged: widest = now ? Math.max(widest, implicitWidth) : 0
                    Layout.minimumWidth: widest
                    glyph: "download"; label: now?.what ?? "Downloads"; on: win.place === "downloads" || win.running > 0; badge: win.running > 1 ? win.running : ""
                    text: now ? [now.amount, win.width > 800 ? now.speed : "", win.width > 1000 ? now.left : ""].filter(Boolean).join(" · ") : Cfg.v.toolbarLabels && win.width > 1100 ? label : ""
                    onClicked: win.show("downloads")
                    Rectangle { visible: !!fetched.now; x: 4; y: parent.height - 3; width: (parent.width - 8) * (fetched.now?.share ?? 0); height: 2; radius: 1; color: Cfg.accent; Behavior on width { NumberAnimation { duration: 300 } } }
                }
                Btn {
                    readonly property int asks: win.agent?.asking.length ?? 0
                    readonly property int working: win.agent?.working ?? 0
                    readonly property bool held: Cfg.v.agentPaused || working > 0 && win.agent.jobs.every(j => j.phase !== "working" || j.paused)
                    visible: !!win.agent && (win.agent.connected || asks + working > 0)
                    quiet: !asks
                    main: asks > 0
                    on: win.asking && win.askPart === "agents" || working > 0 && !held
                    glyph: "robot"
                    text: win.width < 900 ? "" : asks ? "Agent needs you" : held ? working > 1 || Cfg.v.agentPaused ? "Agents paused" : "Agent paused" : working > 1 ? working + " agents working" : working ? "Agent is working" : "Agent connected"
                    hint: "What agents do here (" + win.keysOf("agents") + ")"
                    onClicked: win.asking && win.askPart === "agents" ? win.hideAsk() : win.showAsk("agents")
                }
                Btn { visible: Cfg.v.btnAi; glyph: "sparkles"; text: win.width > 760 ? "Ask AI" : ""; hint: "Ask AI (" + win.keysOf("ask") + ")"; on: win.asking && win.askPart === "ask"; onClicked: win.asking && win.askPart === "ask" ? win.hideAsk() : win.showAsk() }
                Btn { id: menuButton; quiet: true; glyph: "dots-vertical"; hint: "Menu"; onClicked: win.mainMenu() }
            }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Cfg.lineSoft }
            Rectangle {   // how far the page has loaded
                anchors.bottom: parent.bottom
                visible: win.view?.loading ?? false
                width: parent.width * (win.view?.loadProgress ?? 0) / 100
                height: 2
                color: Cfg.accent
            }
        }

        RowLayout {     // tabs at the top
            visible: Cfg.v.tabs === "top" && !win.bare
            Layout.fillWidth: true
            Layout.leftMargin: Cfg.gap
            Layout.rightMargin: Cfg.gap
            Layout.topMargin: 4
            Layout.bottomMargin: 4
            spacing: 4
            Btn { visible: win.spaces.length > 0; quiet: true; glyph: "folder"; text: win.spaces.find(s => s.id === win.space)?.name ?? ""; hint: "Workspaces (" + win.keysOf("space") + ")"; onClicked: win.spaceMenu(this) }
            Btn { visible: strip.long; quiet: true; glyph: "chevron-right"; rotation: 180; enabled: !strip.atXBeginning; hint: "Earlier tabs"; onClicked: strip.shift(-1) }
            ListView {
                id: strip
                readonly property int shown: { win.space; let n = 0; for (let i = 0; i < tabList.count; i++) if (win.inSpace(i)) n++; return n }
                readonly property bool long: contentWidth > win.width - Cfg.rowHeight - 4 * Cfg.gap
                function shift(by) { slide.stop(); slide.to = Math.max(0, Math.min(contentWidth - width, contentX + by * width * 0.6)); slide.start() }
                NumberAnimation { id: slide; target: strip; property: "contentX"; duration: 160; easing.type: Easing.OutCubic }
                WheelHandler { acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad; onWheel: e => { slide.stop(); strip.contentX = Math.max(0, Math.min(Math.max(0, strip.contentWidth - strip.width), strip.contentX - (e.angleDelta.y || e.angleDelta.x))) } }
                Layout.preferredWidth: Math.min(contentWidth, win.width - Cfg.rowHeight * (long ? 3 : 1) - (long ? 6 : 4) * Cfg.gap)
                Layout.preferredHeight: Cfg.rowHeight
                orientation: ListView.Horizontal
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: Cfg.v.tabs === "top" ? tabList : null
                currentIndex: win.current
                delegate: TabRow { win: browserWindow; flat: true; wide: pinned ? Cfg.rowHeight + 6 : Math.max(150, Math.min(220, (win.width - 70) / Math.max(1, strip.shown) - 4)); onMenu: browserWindow.tabMenu(index) }
            }
            Btn { visible: strip.long; quiet: true; glyph: "chevron-right"; enabled: !strip.atXEnd; hint: "Later tabs"; onClicked: strip.shift(1) }
            Btn { quiet: true; glyph: "plus"; hint: "New tab (" + win.keysOf("newTab") + ")"; onClicked: win.newTab() }
            Item { Layout.fillWidth: true }
        }

        ListView {
            visible: Cfg.v.bookmarksBar && Lib.bookmarks.length > 0 && !win.bare
            Layout.fillWidth: true
            Layout.preferredHeight: Cfg.rowHeight
            Layout.leftMargin: Cfg.gap
            orientation: ListView.Horizontal
            clip: true
            model: visible ? [...Lib.folders.map(f => ({ title: f })), ...Lib.bookmarks.filter(b => !b.folder)] : null
            delegate: Btn {
                required property var modelData
                quiet: true; glyph: modelData.url ? "world" : "folder"; glyphSize: 15; pic: modelData.icon ?? ""
                TapHandler { enabled: !!parent.modelData.url; acceptedButtons: Qt.MiddleButton; onTapped: win.open(parent.modelData.url, true) }
                TapHandler { enabled: !!parent.modelData.url; acceptedModifiers: Qt.ControlModifier; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: win.open(parent.modelData.url, true) }
                text: modelData.title.length > 24 ? modelData.title.slice(0, 23) + "…" : modelData.title
                hint: modelData.url ?? modelData.title
                onClicked: modelData.url ? win.go(modelData.url) : popup.under(this, Lib.bookmarks.filter(b => b.folder === modelData.title).map(b => ({ name: b.title, glyph: "world", pic: b.icon ?? "", run: () => win.go(b.url), aside: () => win.open(b.url, true) })))
            }
        }

        RowLayout {
            id: middle
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0
            layoutDirection: Cfg.v.tabs === "right" ? Qt.RightToLeft : Qt.LeftToRight

            Item {
              id: sideSlot
              readonly property bool over: !win.sideFixed      // it lies over the page, which keeps its size
              visible: (win.sideFixed || win.sidePeek) && !win.bare
              Layout.preferredWidth: over ? 0 : Cfg.v.sidebarWidth
              Layout.fillHeight: true
              z: 5
              Rectangle {
                id: side
                width: Cfg.v.sidebarWidth
                height: parent.height
                x: sideSlot.over && Cfg.v.tabs === "right" ? -width : 0
                color: Cfg.surface
                MouseArea { anchors.fill: parent; enabled: sideSlot.over; hoverEnabled: true; acceptedButtons: Qt.AllButtons; onWheel: wheel => wheel.accepted = true }   // nothing goes through to the page below

                ColumnLayout {
                    anchors { fill: parent; margins: Cfg.gap }
                    spacing: 4

                    Btn { visible: Cfg.v.tabs !== "top"; Layout.fillWidth: true; glyph: "plus"; text: "New tab"; hint: "New tab (" + win.keysOf("newTab") + ")"; onClicked: win.newTab() }
                    Flow {   // workspaces
                        visible: win.spaces.length > 0 && Cfg.v.tabs !== "top"
                        Layout.fillWidth: true
                        spacing: 4
                        Repeater {
                            model: win.spaces
                            Btn {
                                required property var modelData
                                quiet: true
                                on: modelData.id === win.space
                                text: modelData.name
                                onClicked: win.goSpace(modelData.id)
                                TapHandler { acceptedButtons: Qt.RightButton; onTapped: win.spaceMenu(parent, parent.modelData) }
                            }
                        }
                        Btn { quiet: true; glyph: "plus"; glyphSize: 15; hint: "New workspace"; onClicked: spaceEditor.edit(null) }
                    }
                    Flow {   // pinned tabs
                        visible: Cfg.v.tabs !== "top"
                        Layout.fillWidth: true
                        spacing: 4
                        Repeater {
                            model: tabList
                            AbstractButton {
                                id: pinnedTab
                                required property int index
                                required property string title
                                required property string favicon
                                required property bool pinned
                                required property bool asleep
                                visible: pinned
                                width: Cfg.rowHeight + 8; height: Cfg.rowHeight
                                Accessible.name: title
                                onClicked: win.select(index)
                                TapHandler { acceptedButtons: Qt.RightButton; onTapped: win.tabMenu(pinnedTab.index) }
                                background: Rectangle { radius: Cfg.radius; color: pinnedTab.index === win.current && !win.place ? Cfg.accentSoft : pinnedTab.hovered ? Cfg.surface3 : Cfg.surface2; border.width: pinnedTab.visualFocus ? 2 : 0; border.color: Cfg.text }
                                contentItem: Item {
                                    opacity: pinnedTab.asleep ? 0.45 : 1
                                    Image { id: pinPic; anchors.centerIn: parent; width: 18; height: 18; source: pinnedTab.favicon; sourceSize { width: 36; height: 36 } }
                                    Txt { anchors.centerIn: parent; visible: pinPic.status !== Image.Ready; text: pinnedTab.title.slice(0, 1).toUpperCase(); color: Cfg.accent; font.weight: 600 }
                                }
                                Tip { visible: pinnedTab.hovered; text: pinnedTab.title }
                            }
                        }
                    }
                    ListView {
                        id: list
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        model: Cfg.v.tabs === "top" ? null : tabList
                        currentIndex: win.current
                        ScrollBar.vertical: Bar {}
                        delegate: TabRow { win: browserWindow; onMenu: browserWindow.tabMenu(index) }
                        section.property: "job"
                        section.delegate: JobHead { win: browserWindow; width: list.width }
                    }
                    ColumnLayout {
                        visible: Cfg.v.showNav
                        spacing: 0
                        Layout.fillWidth: true
                        Rectangle { Layout.fillWidth: true; Layout.bottomMargin: 6; Layout.preferredHeight: 1; color: Cfg.lineSoft }
                        Repeater {
                            model: [{ id: "bookmarks", name: "Bookmarks", glyph: "bookmarks" }, { id: "history", name: "History", glyph: "history" }, { id: "downloads", name: "Downloads", glyph: "download" }, { id: "settings", name: "Settings", glyph: "settings" }]
                            AbstractButton {
                                id: nav
                                required property var modelData
                                readonly property bool on: win.place === modelData.id
                                Layout.fillWidth: true
                                implicitHeight: Cfg.rowHeight
                                Accessible.name: modelData.name
                                onClicked: modelData.id === "settings" && !on ? win.settings("") : win.show(modelData.id)
                                HoverHandler { cursorShape: Qt.PointingHandCursor }
                                background: Rectangle { radius: Cfg.radius; color: nav.on ? Cfg.accentSoft : nav.hovered ? Cfg.surface2 : "transparent"; border.width: nav.visualFocus ? 2 : 0; border.color: Cfg.text }
                                leftPadding: 10
                                contentItem: RowLayout {
                                    spacing: 9
                                    Icon { name: nav.modelData.glyph; color: nav.on ? Cfg.accent : Cfg.text2 }
                                    Txt { text: nav.modelData.name; color: nav.on ? Cfg.accent : Cfg.text2; font.weight: 500; Layout.fillWidth: true }
                                }
                            }
                        }
                    }
                }
                // by x, not by anchors: while the side changes both would hold and stretch it over everything
                Rectangle { anchors { top: parent.top; bottom: parent.bottom } x: Cfg.v.tabs === "right" ? 0 : parent.width - 1; width: 1; color: Cfg.lineSoft }
                MouseArea {   // drag the edge
                    anchors { top: parent.top; bottom: parent.bottom }
                    x: Cfg.v.tabs === "right" ? 0 : parent.width - width
                    width: 5
                    cursorShape: Qt.SplitHCursor
                    onPositionChanged: mouse => { const at = mapToItem(sideSlot.parent, mouse.x, 0).x; Cfg.set("sidebarWidth", Math.max(170, Math.min(420, Math.round(Cfg.v.tabs === "right" ? sideSlot.parent.width - at : at)))) }
                }
              }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                Rectangle {   // a site wants something
                    id: askBar
                    readonly property var from: win.asks.find(a => a.page === win.view)?.permission ?? null   // each on its own tab
                    property double since: 0
                    onFromChanged: since = Date.now()
                    readonly property var want: from ? win.wants[from.permissionType] : null
                    readonly property bool screen: want?.[0] === "askScreen"      // asked every time
                    readonly property bool camera: want?.[0] === "askCamera"
                    visible: !!want
                    Layout.fillWidth: true
                    Layout.preferredHeight: askRow.implicitHeight + 16
                    color: Cfg.accentSoft
                    GridLayout {
                      id: askRow
                      anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 14; rightMargin: 10 }
                      columns: width < 640 ? 1 : 2     // the buttons get a line of their own
                      columnSpacing: 10
                      RowLayout {
                        spacing: 10
                        Icon { name: askBar.want?.[2] ?? ""; color: Cfg.accent }
                        Txt { text: askBar.want ? `${Store.honest(askBar.from.origin.toString()).replace(/^\w+:\/\/|\/$/g, "")} wants to ${askBar.want[1]}` : ""; Layout.fillWidth: true; wrapMode: Text.Wrap }
                      }
                      RowLayout {
                        Layout.fillWidth: false
                        Layout.alignment: Qt.AlignRight
                        spacing: 10
                        Btn { text: "Block"; onClicked: if (win.steady(askBar)) win.decide(false) }
                        Btn { visible: askBar.camera; text: "Allow this time"; onClicked: if (win.steady(askBar)) win.decide(true, true) }
                        Btn { main: true; text: askBar.screen ? "Allow this time" : askBar.camera ? "Always allow" : "Allow"; onClicked: if (win.steady(askBar)) win.decide(true) }
                      }
                    }
                }
                KeyBar { win: browserWindow; Layout.fillWidth: true }
                AgentBar { win: browserWindow; Layout.fillWidth: true }
                Logins { id: loginBar; win: browserWindow; anchor: address; Layout.fillWidth: true }
                Rectangle {   // find on this page
                    visible: win.finding && !win.place
                    Layout.fillWidth: true
                    Layout.preferredHeight: Cfg.rowHeight + 12
                    color: Cfg.surface2
                    RowLayout {
                        anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                        Field {
                            id: findBox
                            Layout.preferredWidth: 300
                            Layout.minimumWidth: 100
                            placeholderText: "Find on this page"
                            onTextEdited: win.view.findText(text)
                            Keys.onReturnPressed: event => win.view.findText(text, event.modifiers & Qt.ShiftModifier ? WebEngineView.FindBackward : 0)
                        }
                        Txt { id: findCount; color: Cfg.text2; Layout.preferredWidth: 90 }
                        Btn { glyph: "arrow-up"; hint: "Previous"; onClicked: win.view.findText(findBox.text, WebEngineView.FindBackward) }
                        Btn { glyph: "arrow-up"; rotation: 180; hint: "Next"; onClicked: win.view.findText(findBox.text) }
                        Item { Layout.fillWidth: true }
                        Btn { quiet: true; glyph: "x"; hint: "Close"; onClicked: { win.finding = false; win.view.findText(""); win.view.forceActiveFocus() } }
                    }
                }

                SplitView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    orientation: Cfg.v.devtools === "bottom" ? Qt.Vertical : Qt.Horizontal
                    handle: Rectangle { implicitWidth: 5; implicitHeight: 5; color: SplitHandle.hovered || SplitHandle.pressed ? Cfg.accent : Cfg.lineSoft }

                    Item {
                        SplitView.fillWidth: true
                        SplitView.fillHeight: true
                        clip: true
                        Keys.onPressed: event => {   // the engine hands over what the page left
                            const keys = Store.keys(event.key, event.modifiers), a = win.pageFirst.find(a => win.allKeys(a).includes(keys))
                            if (a) { event.accepted = true; a.run() }
                        }

                        Repeater {
                            id: pages
                            model: tabList
                            WebTab {
                                id: one
                                readonly property bool second: beside && browserWindow.pair.right === one
                                x: second ? divider.x + divider.width : 0
                                width: second ? parent.width - x : beside ? divider.x : parent.width
                                height: parent.height
                                win: browserWindow
                                onMenu: request => { if (index !== browserWindow.current) browserWindow.select(index); browserWindow.pageMenu(request) }
                            }
                        }
                        Rectangle {
                            id: divider
                            visible: win.split
                            width: 5
                            height: parent.height
                            x: Math.round((parent.width - width) * win.cut)
                            color: grip.containsMouse || grip.pressed ? Cfg.accent : Cfg.lineSoft
                            MouseArea {
                                id: grip
                                anchors { fill: parent; leftMargin: -2; rightMargin: -2 }
                                hoverEnabled: true
                                cursorShape: Qt.SplitHCursor
                                onPositionChanged: mouse => { if (pressed) win.cut = Math.max(0.2, Math.min(0.8, mapToItem(divider.parent, mouse.x, 0).x / divider.parent.width)) }
                                onDoubleClicked: win.cut = 0.5
                            }
                        }
                        MouseArea {   // the side buttons of a mouse, the engine leaves them to us
                            anchors.fill: parent
                            z: 2
                            acceptedButtons: Qt.BackButton | Qt.ForwardButton | Qt.ExtraButton3 | Qt.ExtraButton4   // some mice send the last two, which mean forward and back
                            enabled: !win.place
                            onPressed: mouse => (win.split ? mouse.x < divider.x ? win.pair.left : win.pair.right : win.view).step([Qt.BackButton, Qt.ExtraButton4].includes(mouse.button) ? -1 : 1)
                        }
                        Rectangle {   // two fingers to the side: back or forward, when it is filled
                            property real come: win.turning
                            readonly property bool enough: win.turning >= 1
                            Behavior on come { NumberAnimation { duration: 80 } }
                            visible: come > 0.01 && !!win.turnsPage
                            z: 3
                            width: 44; height: 44; radius: 22
                            x: !win.turnsPage ? 0 : win.turnsOn ? win.turnsPage.x + win.turnsPage.width - come * (width + 16) : win.turnsPage.x - width + come * (width + 16)
                            y: (parent.height - height) / 2
                            color: enough ? Cfg.accent : Cfg.surface2
                            border { width: 1; color: enough ? Cfg.accent : Cfg.lineSoft }
                            Icon { anchors.centerIn: parent; name: win.turnsBack ? "arrow-left" : "arrow-right"; color: parent.enough ? Cfg.accentText : Cfg.text2 }
                        }
                        Rectangle {   // which of the two the toolbar and the keys belong to
                            visible: win.split
                            x: win.view?.x ?? 0
                            width: win.view?.width ?? 0
                            height: 2
                            z: 1
                            color: Cfg.accent
                        }
                        Loader { anchors.fill: parent; active: !win.place && (win.view?.home ?? false); sourceComponent: Component { Rectangle { color: Cfg.bg; Home { anchors.fill: parent; win: browserWindow } } } }   // an agent's page may be drawn behind it
                        Loader {
                            anchors.fill: parent
                            active: win.place !== ""
                            sourceComponent: win.place === "settings" ? settingsPart : win.place === "welcome" ? welcomePart : libraryPart
                            Component { id: settingsPart; SettingsPage { win: browserWindow } }
                            Component { id: welcomePart; Welcome { win: browserWindow } }
                            Component { id: libraryPart; LibraryPage { win: browserWindow } }
                        }
                        Rectangle {
                            visible: !win.place && (win.view?.crashed ?? false)
                            x: win.view?.x ?? 0; width: win.view?.width ?? 0; height: parent.height
                            color: Cfg.bg
                            Column {
                                anchors.centerIn: parent
                                spacing: 14
                                Icon { name: "alert-triangle"; size: 36; color: Cfg.bad; anchors.horizontalCenter: parent.horizontalCenter }
                                Txt { text: "This page has crashed"; size: 20; font.weight: 600 }
                                Btn { main: true; text: "Load it again"; anchors.horizontalCenter: parent.horizontalCenter; onClicked: win.reload() }
                            }
                        }
                        Fault {
                            win: browserWindow
                            visible: !browserWindow.place && !!fail && !browserWindow.view.badCert && !browserWindow.view.crashed
                            x: browserWindow.view?.x ?? 0; width: browserWindow.view?.width ?? 0; height: parent.height
                        }
                        Rectangle {
                            id: warning
                            readonly property var bad: win.view?.badCert ?? null
                            property double since: 0
                            onBadChanged: since = Date.now()
                            visible: !win.place && !!bad
                            x: win.view?.x ?? 0; width: win.view?.width ?? 0; height: parent.height
                            color: Cfg.bg
                            ColumnLayout {
                                anchors.centerIn: parent
                                width: Math.min(parent.width - 48, 560)
                                spacing: 12
                                Icon { name: "alert-triangle"; size: 36; color: Cfg.bad }
                                Txt { text: warning.bad?.listed ? "This page is on a blocking list" : warning.bad?.missing ? `There is no ${warning.bad.host}` : warning.bad?.guessed ? "This site may have no encrypted version" : warning.bad?.plain ? "This site has no encrypted version" : "This connection isn't safe"; size: 24; font.weight: 700; Layout.fillWidth: true; wrapMode: Text.Wrap }
                                Txt { Layout.fillWidth: true; wrapMode: Text.Wrap; lineHeight: 1.2; color: Cfg.text2
                                    text: warning.bad?.missing ? "No site has that name, or you are offline." : warning.bad?.listed ? `The filters name ${warning.bad.host} as advertising, tracking or a harmful site. Some links in newsletters and shops lead through such addresses.` : warning.bad?.guessed ? `${warning.bad.host} didn't answer to an encrypted connection. Without one, anyone on the network can read what it shows you and what you type there.` : warning.bad?.plain ? `You chose to open only encrypted pages. Anyone on the network could read what ${warning.bad.host} shows you and what you type there.` : `${warning.bad?.host ?? ""} can't prove who it is. Its certificate may only be out of date, but someone could also be pretending to be this site to read what you type.` }
                                Txt { visible: text !== ""; text: warning.bad?.why ?? ""; size: 13; color: Cfg.text3; Layout.fillWidth: true; wrapMode: Text.Wrap }
                                Txt { visible: !(warning.bad?.can ?? true); text: "This site forbids opening it without a valid certificate."; color: Cfg.text2; Layout.fillWidth: true; wrapMode: Text.Wrap }
                                Flow {
                                    Layout.fillWidth: true; Layout.topMargin: 8; spacing: 10
                                    Btn { visible: warning.bad?.missing ?? false; main: true; glyph: "search"; text: `Search for “${(win.view?.words ?? "").slice(0, 40)}”`; onClicked: win.go("? " + win.view.words) }
                                    Btn { main: !warning.bad?.missing; text: win.view?.canBack ? "Go back" : "Close"; onClicked: win.view.canBack ? win.view.step(-1) : win.closeTab(win.current) }
                                    Btn { visible: warning.bad?.can ?? false; danger: true; text: warning.bad?.guessed ? "Open without encryption" : warning.bad?.plain ? "Open it until I close the browser" : "Open it anyway"; onClicked: { if (!win.steady(warning)) return; if (warning.bad.guessed) { win.view.guessed = ""; win.view.url = win.view.asked.replace(/^https:/, "http:"); return } if (warning.bad.plain) { win.blocker.letThrough("http:" + warning.bad.host); win.view.url = win.view.asked; return } if (warning.bad.listed) win.blocker.letThrough(warning.bad.host); else win.view.trusting = warning.bad.at; win.view.reload() } }
                                }
                            }
                        }
                        Rectangle {   // where a link leads
                            visible: win.linkUnder !== "" && !win.place && (win.view?.visible ?? false)
                            anchors { left: parent.left; bottom: parent.bottom }
                            width: Math.min(linkText.implicitWidth + 20, parent.width * 0.7)
                            height: linkText.height + 10
                            color: Cfg.surface2
                            border.color: Cfg.lineSoft
                            Txt { id: linkText; x: 10; y: 5; width: parent.width - 20; size: 13; color: Cfg.text2; elide: Text.ElideMiddle; text: win.linkUnder.slice(0, 600) }
                        }
                        Rectangle {   // on its own, so that no other message takes its place
                            id: fullNote
                            property string host
                            visible: win.full && fullTime.running && !!host
                            z: 9
                            anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 20 }
                            width: Math.min(fullText.implicitWidth + 28, parent.width - 40)
                            height: Cfg.rowHeight + 10
                            radius: Cfg.radius
                            color: Cfg.surface3
                            border.color: Cfg.line
                            Txt { id: fullText; anchors { left: parent.left; right: parent.right; margins: 14; verticalCenter: parent.verticalCenter } elide: Text.ElideLeft; text: `${fullNote.host} fills the screen. Esc leaves it.` }
                            Timer { id: fullTime; interval: 4000 }
                        }
                        Rectangle {   // short messages
                            id: toast
                            parent: askPane.over && askPane.visible ? askLoader : fullNote.parent     // where it can be seen
                            z: 9
                            property alias text: toastText.text
                            property string action
                            property var run
                            property double since: 0
                            property bool asked: false
                            visible: false
                            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 20 }
                            width: toastRow.width + 24
                            height: Math.max(Cfg.rowHeight, toastText.height) + 14
                            radius: Cfg.radius
                            color: Cfg.surface3
                            border.color: Cfg.line
                            Row {
                                id: toastRow
                                anchors.centerIn: parent
                                spacing: 14
                                Txt { id: toastText; anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, 520, Math.max(120, toast.parent.width - toastButtons.width - 60)); wrapMode: Text.Wrap; Accessible.role: Accessible.AlertMessage; Accessible.name: text }
                                Row { id: toastButtons; anchors.verticalCenter: parent.verticalCenter; spacing: 14
                                Btn { visible: toast.action; text: toast.action; on: true; onClicked: { if (!win.steady(toast)) return; toast.visible = false; toast.run() } }
                                Btn { quiet: true; glyph: "x"; hint: "Close"; onClicked: toast.visible = false } }
                            }
                            Timer { id: toastTime; interval: Math.max(6000, toast.text.length * 75); onTriggered: toast.visible = false }
                            onVisibleChanged: if (!visible && waits.length) { const [text, action, run] = waits[0]; waits = waits.slice(1); Qt.callLater(() => win.news(text, action, run)) }
                            property var waits: []     // news that nobody asked for, while something can still be taken back
                        }
                    }
                    Loader {
                        active: win.inspecting && !win.place && !(win.view?.home ?? true)
                        visible: active
                        SplitView.preferredWidth: 520
                        SplitView.preferredHeight: 320
                        SplitView.minimumWidth: 240
                        SplitView.minimumHeight: 140
                        sourceComponent: Component { WebEngineView { profile: win.webProfile; inspectedView: win.view; onWindowCloseRequested: win.inspecting = false } }
                    }
                }
            }

            Item {
              id: askPane
              visible: askLoader.active && !win.full
              readonly property bool over: win.width < 760      // no room for both, so it lies over the page
              Layout.preferredWidth: over ? 0 : Math.min(Cfg.v.aiWidth, win.width - 300)
              Layout.fillHeight: true
              z: 6
              Loader {
                id: askLoader
                active: win.asking
                width: parent.over ? win.width : parent.width
                height: parent.height
                x: parent.over && Cfg.v.tabs !== "right" ? -width : 0
                MouseArea { anchors.fill: parent; enabled: askLoader.parent.over; hoverEnabled: true; acceptedButtons: Qt.AllButtons; onWheel: wheel => wheel.accepted = true }
                sourceComponent: win.askPart === "agents" ? agentsPart : askPartOne
                Component { id: askPartOne; AskPanel { win: browserWindow } }
                Component { id: agentsPart; AgentPanel { win: browserWindow } }
              }
            }
        }
    }

    function mainMenu() {
        popup.under(menuButton, [
            entry("newTab", "plus"), entry("window", "external-link"), entry("private", "eye-off"), entry("reopen", "arrow-back-up", !closed.length), ...(Cfg.priv ? [] : [{ name: "New workspace…", glyph: "folder", run: () => spaceEditor.edit(null) }]), null,
            entry("bookmarks", "bookmarks"), entry("history", "history"), entry("downloads", "download"), null,
            entry("find", "file-search", view.home), entry("zoomIn", "zoom-in", view.home), entry("zoomOut", "zoom-out", view.home), entry("print", "printer", view.home), entry("fullscreen", "maximize"), entry("devtools", "code", view.home), null,
            entry("settings", "settings"), { name: "Help and about", glyph: "help", run: () => settings("about") }, entry("quit", "x")
        ])
    }
    Pop {
        id: popup
        parent: Overlay.overlay
        function at(list) { rows = list; const p = spot.point.position; x = p.x; y = Math.max(8, Math.min(p.y, win.height - implicitHeight - 8)); open() }
        function under(item, list, left) { rows = list; const p = item.mapToItem(null, left ? 0 : item.width - width, item.height + 4); x = p.x; y = p.y; open() }
    }
    onSidePeekChanged: spot.been = false
    Timer { id: edgeTime; interval: 120; onTriggered: { win.sidePeek = true; spot.been = true; spot.atEdge() } }   // not for a mouse that only passes by
    Timer { id: awayTime; interval: spot.hovered ? 300 : 1000; onTriggered: win.sidePeek = false }
    HoverHandler {
        id: spot
        blocking: false
        parent: win.contentItem
        onHoveredChanged: atEdge()
        property bool been: false      // in the list of tabs since it came. It can be opened from the other end of the window
        property real last: 999        // how far from the edge it was, also when it has left the window there: nobody stops on the last pixel
        function atEdge() {
            if (hovered) last = Cfg.v.tabs === "right" ? win.width - point.position.x : point.position.x
            if (win.sideFixed || win.bare || Cfg.v.tabs === "top") { edgeTime.stop(); awayTime.stop(); win.sidePeek = false }
            else if (!win.sidePeek) { if (last >= (hovered ? 2 : 30)) edgeTime.stop(); else if (!edgeTime.running) edgeTime.start() }
            else if (popup.opened || hovered && last < side.width + 6) { been = true; awayTime.stop() }
            else if (been && !awayTime.running) awayTime.start()
        }
        onPointChanged: { atEdge(); if (win.wide) win.peek = point.position.y < (win.peek ? middle.y + 6 : 2)
            || win.peek && side.visible && (Cfg.v.tabs === "right" ? point.position.x > win.width - side.width - 6 : point.position.x < side.width + 6) || address.activeFocus || popup.opened || site.opened }
    }

    Popup {   // about this site
        id: site
        parent: toolbar
        function show(button) { x = Math.max(8, Math.min(button.mapToItem(toolbar, 0, 0).x, toolbar.width - width - 8)); open() }
        y: toolbar.height
        width: 380
        padding: 18
        focus: true
        background: Rectangle { color: Cfg.surface2; radius: Cfg.radius; border.color: Cfg.line }
        property var given: []
        onAboutToShow: given = win.webProfile.listPermissionsForOrigin(win.view.address).filter(p => win.wants[p.permissionType]).concat(win.decisions(win.view.address))
        contentItem: ColumnLayout {
            spacing: 12
            Txt { text: win.host(); size: 18; font.weight: 600; Layout.fillWidth: true; elide: Text.ElideLeft }
            RowLayout {
                spacing: 10
                Icon { name: address.plain ? "lock-open" : win.view?.broken ? "info-circle" : "lock"; color: address.plain ? Cfg.bad : win.view?.broken ? Cfg.text2 : Cfg.ok }
                Txt { text: win.distrusted ? "Not safe. The site couldn't prove who it is, so don't type anything private here." : win.view?.broken ? "The page didn't load, so nothing can be said about its connection." : address.plain ? "Not encrypted. Others on the network can read this page and what you type." : /^https:/.test(win.view?.address ?? "") ? "The connection is encrypted." : "This page is on your computer."; wrapMode: Text.Wrap; Layout.fillWidth: true }
            }
            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Cfg.lineSoft }
            RowLayout {
                spacing: 10
                ColumnLayout {
                    spacing: 0
                    Txt { text: "Block ads and trackers here"; Layout.fillWidth: true }
                    Txt { text: { win.blocker.total; return win.blocker.blockedOn(win.host()) + " blocked on this site since the browser started" } size: 13; color: Cfg.text3; Layout.fillWidth: true }
                }
                Toggle { enabled: Cfg.v.blockAds; checked: Cfg.v.blockAds && !win.siteAllowed(win.host()); onToggled: win.allowSite(win.host(), !checked); Accessible.name: "Block ads and trackers here" }
            }
            Txt { text: "Turn it off when the page doesn't work properly."; size: 13; color: Cfg.text3; Layout.fillWidth: true; wrapMode: Text.Wrap }
            RowLayout {
                visible: Cfg.v.blockAds
                spacing: 10
                Txt { text: "Hide cookie questions on all sites"; Layout.fillWidth: true }
                Toggle { checked: Cfg.v.cookieBars; onToggled: { win.main.refresh = { page: win.view, loads: win.view.loads }; Cfg.set("cookieBars", checked) } Accessible.name: "Hide cookie questions on all sites" }
            }
            Repeater {
                model: site.given
                RowLayout {
                    id: grant
                    required property var modelData
                    Txt { text: (modelData.state === WebEnginePermission.State.Granted ? "May " : "May not ") + win.wants[grant.modelData.permissionType][1]; Layout.fillWidth: true }
                    Btn { text: "Ask again"; onClicked: { grant.modelData.reset(); site.close() } }
                }
            }
            Btn { quiet: true; glyph: "settings"; text: "Privacy settings"; onClicked: { site.close(); win.settings("privacy") } }
        }
    }
}

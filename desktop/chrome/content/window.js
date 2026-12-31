"use strict"
// The window itself: the bar at the top, the list at the side, what the keys do, and how it starts.
const { BrowserUtils } = ChromeUtils.importESModule("resource://gre/modules/BrowserUtils.sys.mjs"), { PlacesUtils } = ChromeUtils.importESModule("resource://gre/modules/PlacesUtils.sys.mjs")
const places = ChromeUtils.importESModule("chrome://traevl/content/places.sys.mjs")
const Line = ChromeUtils.importESModule("chrome://traevl/content/line.sys.mjs"); window.Standard = Line.Standard
const { Pace } = ChromeUtils.importESModule("chrome://traevl/content/pace.sys.mjs")
const openWindow = ({ urls = [], restore = null, private: hidden = false, first = false } = {}) => { const box = restore?.box, args = { urls, restore, first }; args.wrappedJSObject = args; return Services.ww.openWindow(null, OWN + "window.xhtml", "_blank", "chrome,all,dialog=no,resizable" + (hidden || PRIVATE && !restore && !first ? ",private" : "") + (box ? `,left=${box[0]},top=${box[1]},outerWidth=${box[2]},outerHeight=${box[3]}` : ""), args) }
window.openWindow = openWindow
const newTab = () => { Tabs.add(Cfg.v.startWith === "page" && Cfg.v.homeUrl || null); focusAddress() }
const focusAddress = window.focusAddress = () => { Side.peek(false); $("address").focus(); $("address").select() }
/** One of our own pages: the tab that shows it already, or a new one. */
const openPage = window.openPage = (name, part = "") => { const at = OWN + "own.html#" + name, t = Tabs.all.find(t => !t.job && (t.url === at || t.url.startsWith(at + "/"))), url = at + (part && "/" + part); if (t) { if (part && t.url !== url) Tabs.go(url, t); Tabs.pick(t) } else if (Tabs.active.home) Tabs.go(url); else Tabs.add(url) }
const openExtensions = window.openExtensions = () => { const t = Tabs.all.find(t => t.url === "about:addons"); t ? Tabs.pick(t) : Tabs.add("about:addons") }
const goHome = () => Cfg.v.startWith === "page" && Cfg.v.homeUrl ? Tabs.go(toUrl(Cfg.v.homeUrl)) : Tabs.active.home ? focusAddress() : Tabs.go(HOME)

/** Our pages hand over what somebody began to type there. */
window.typeAddress = text => { const a = $("address"); focusAddress(); a.value = text; a.setSelectionRange(text.length, text.length); Hints.search() }; window.goHome0 = goHome

// --- what can be done, and the keys for it. All of them can be changed in the settings. ---
const Keys = window.Keys = {
    // `page`: the page may use the key for itself, as Google Docs does with Ctrl+K
    all: [
        ["newTab", "New tab", "Ctrl+T", newTab], ["window", "New window", "Ctrl+N", () => openWindow()], ["closeTab", "Close tab", "Ctrl+W", () => Tabs.askClose(Tabs.active)], ["reopen", "Reopen closed tab", "Ctrl+Shift+T", () => Tabs.reopen()],
        ["nextTab", "Next tab", "Ctrl+Tab Ctrl+PgDown", () => Tabs.cycle(1)], ["previousTab", "Previous tab", "Ctrl+Shift+Tab Ctrl+PgUp", () => Tabs.cycle(-1)], ["address", "Go to the address field", "Ctrl+L Alt+D F6", focusAddress], ["search", "Search the web", "Ctrl+K", focusAddress, "page"],
        ["back", "Back", "Alt+Left", () => step(-1), "page"], ["forward", "Forward", "Alt+Right", () => step(1), "page"], ["reload", "Reload", "Ctrl+R F5", () => reload(), "page"], ["reloadAll", "Reload without cache", "Ctrl+Shift+R Ctrl+F5", () => reload(Tabs.active, true), "page"],
        ["ask", "Ask AI", "Ctrl+J", () => window.Ask?.toggle("ask"), "page"], ["agents", "Agents", "Ctrl+Shift+J", () => window.Ask?.toggle("agents"), "page"], ["find", "Find on this page", "Ctrl+F", () => Find.start(), "page"], ["findNext", "Find the next one", "F3 Ctrl+G", () => Find.next(), "page"], ["findPrevious", "Find the one before", "Shift+F3 Ctrl+Shift+G", () => Find.next(true), "page"],
        ["bookmark", "Bookmark this page", "Ctrl+D", () => Marks.toggle(), "page"], ["reader", "Read without distractions", "Ctrl+Alt+R", () => read(), "page"], ["logins", "Fill in a login", "Ctrl+Shift+L", () => window.Logins?.open()], ["bookmarks", "Bookmarks", "Ctrl+Shift+O", () => openPage("bookmarks"), "page"], ["history", "History", "Ctrl+H", () => openPage("history"), "page"], ["downloads", "Downloads", "Ctrl+Shift+Y", () => openPage("downloads"), "page"], ["settings", "Settings", "Ctrl+,", () => openPage("settings"), "page"],
        ["split", "Two pages side by side", "Ctrl+Alt+S", () => { if (Tabs.split) return Tabs.alone(); const t = Tabs.recent(t => t !== Tabs.active && Tabs.here(t)); t ? Tabs.beside(t) : toast("Open another tab first, then it can stand beside this one") }], ["space", "Next workspace", "Ctrl+Alt+W", () => { const s = Tabs.spaces; s.length ? Tabs.goSpace(s[(s.findIndex(x => x.id === Tabs.space) + 1) % s.length].id) : PRIVATE || Tabs.nameSpace() }], ["sidebar", "Show or hide the sidebar", "Ctrl+B", () => Side.toggle(), "page"], ["private", "New private window", "Ctrl+Shift+P", () => openWindow({ private: true })],
        ["zoomIn", "Zoom in", "Ctrl++ Ctrl+=", () => Zoom.by(1), "page"], ["zoomOut", "Zoom out", "Ctrl+-", () => Zoom.by(-1), "page"], ["zoomReset", "Normal size", "Ctrl+0", () => Zoom.by(0), "page"], ["print", "Save page as PDF", "Ctrl+P", () => printPdf(), "page"], ["paper", "Print on paper", "Ctrl+Alt+P", () => printPaper(), "page"], ["save", "Save page as…", "Ctrl+S", () => { if (!Tabs.active.home) saveBrowser(Tabs.active.linkedBrowser) }, "page"], ["source", "Show the source of the page", "Ctrl+U", () => source(), "page"], ["fullscreen", "Full screen", "F11", () => { window.fullScreen = !window.fullScreen; if (window.fullScreen) toast("F11 leaves full screen. The toolbar waits at the top edge.") }], ["devtools", "Developer tools", "F12 Ctrl+Shift+I", () => Dev.toggle(), "page"], ["closeWindow", "Close window", "Ctrl+Shift+W", () => leaveWindow()], ["panic", "Wipe everything and close", "Ctrl+Alt+Shift+K", () => parts.panic()], ["quit", PRIVATE ? "Close private window" : "Quit", "Ctrl+Q", () => PRIVATE ? leaveWindow() : quit()],
    ].map(([id, name, keys, run, page]) => ({ id, name, keys, run, page: !!page })),
    of(id) { return (Cfg.v.keys[id] ?? this.all.find(a => a.id === id).keys).split(" ")[0] },
    entry(id, icon, off) { const a = this.all.find(a => a.id === id); return { name: a.name, icon, keys: this.of(id), run: a.run, off } },
    text(e) { const k = { " ": "Space", ArrowLeft: "Left", ArrowRight: "Right", ArrowUp: "Up", ArrowDown: "Down", PageUp: "PgUp", PageDown: "PgDown", Escape: "Esc" }[e.key] ?? (e.key.length === 1 ? e.key.toUpperCase() : e.key); return (e.ctrlKey ? "Ctrl+" : "") + (e.altKey ? "Alt+" : "") + (e.metaKey ? "Meta+" : "") + (e.shiftKey && (e.key.length > 1 || /\p{L}/u.test(e.key)) ? "Shift+" : "") + k },
    find(e) { if (/^(Control|Shift|Alt|Meta|AltGraph)$/.test(e.key) || e.getModifierState?.("AltGraph") || !(e.ctrlKey || e.altKey || e.metaKey || /^F\d+$/.test(e.key))) return null; const t = this.text(e), code = e.ctrlKey && /^Digit\d$/.test(e.code) ? "Ctrl+" + e.code.at(-1) : ""; return this.all.find(a => (Cfg.v.keys[a.id] ?? a.keys).split(" ").some(k => k === t || k === code)) },
    pressed(e) {
        if (Keys.catching) { e.preventDefault(); e.stopPropagation(); return Keys.catching(e) } // the settings wait for new keys
        if (e.target.closest?.("#dialogs")) return; const a = Keys.find(e), page = e.target.localName === "browser"
        if (!a) { if (e.ctrlKey && !e.altKey && !e.shiftKey && /^Digit[1-9]$/.test(e.code) && !e.isReplyEventFromRemoteContent) { const l = Tabs.listed(), t = e.code === "Digit9" ? l.at(-1) : l[e.code.at(-1) - 1]; if (t) { Tabs.pick(t); e.preventDefault(); e.stopPropagation() } } return }
        if (a.page && page && e.target.isRemoteBrowser && !e.isReplyEventFromRemoteContent) return e.requestReplyFromRemoteContent()
        if (e.defaultPrevented) return; e.preventDefault(); e.stopPropagation(); a.run()
    },
}
const step = d => { const b = Tabs.active.linkedBrowser; Tabs.active.fault = null; d < 0 ? b.canGoBack && b.goBack() : b.canGoForward && b.goForward() }

// --- bookmarks ---
const Marks = window.Marks = {
    async look(tab = Tabs.active) { const url = tab.url, on = /^(https?|file|ftp):/.test(url) && !!await PlacesUtils.bookmarks.fetch({ url }).catch(() => null); if (tab.url === url && tab.marked !== on) { tab.marked = on; if (tab === Tabs.active) Bar.show() } },
    async toggle(tab = Tabs.active) {
        const B = PlacesUtils.bookmarks, url = tab.url; if (!/^(https?|file):/.test(url)) return
        const had = []; await B.fetch({ url }, b => had.push(b)); if (had.length) { await this.remove(had.map(b => b.guid)) }
        else { const b = await B.insert({ parentGuid: B.toolbarGuid, url, title: tab.title }); toast("Bookmark added", "Edit", () => this.edit(b)) }
    },
    async edit(b, folder = "") {
        const r = await Dialogs.card({ title: "Bookmark", fields: [{ name: "Name", value: b.title }, { name: "Address", value: b.url.href ?? b.url }, { name: "Folder", value: folder }], text: "Name, address and folder. An empty folder means the bookmarks bar, “School / Physics” one inside another.", buttons: ["Save", "Cancel", "Delete"] }), [title, url, to] = r.values.map(s => s.trim()); if (r.button === 2) return this.remove([b.guid]); if (r.button) return
        try { await PlacesUtils.bookmarks.update({ guid: b.guid, title, url: toUrl(url), ...(to !== folder && { parentGuid: await places.folderFor(to), index: -1 }) }) } catch { toast("That isn't an address") }
    },
    async remove(guids) { const B = PlacesUtils.bookmarks, had = []; for (const g of guids) { const b = await B.fetch(g); if (b) { had.push(b); await B.remove(g) } } if (had.length) toast("Bookmark removed", "Undo", async () => { for (const b of had) await B.insert({ guid: b.guid, parentGuid: b.parentGuid, index: b.index, url: b.url, title: b.title }) }) },
    async row() {
        const n = $("marks"); n.hidden = !Cfg.v.bookmarksBar || PRIVATE && false; if (n.hidden) return; const list = []; await PlacesUtils.bookmarks.fetch({ parentGuid: PlacesUtils.bookmarks.toolbarGuid }, b => list.push(b))
        const tree = await PlacesUtils.promiseBookmarksTree(PlacesUtils.bookmarks.toolbarGuid)
        n.replaceChildren(...(tree?.children ?? []).slice(0, 40).filter(b => b.uri || b.children).map(b => { const e = b.uri ? btn("", b.title + "\n" + b.uri, ev => openLinkIn(b.uri, BrowserUtils.whereToOpenLink(ev)), { text: b.title || hostOf(b.uri), cls: "q" }) : btn("folder", b.title, (ev, x) => Menu.at(rowsOf(b), x), { text: b.title, cls: "q" }); if (b.uri) { e.prepend(make("img", { className: "pic", alt: "", src: "page-icon:" + b.uri })); e.onauxclick = ev => { if (ev.button === 1) Tabs.add(b.uri, { active: false }) } } return e }))
    },
}
const rowsOf = b => b.children?.length ? b.children.filter(c => c.uri || c.children).map(c => ({ name: cut(c.title || c.uri, 60), icon: c.uri ? "world" : "folder", ...(c.uri ? { run: e => openLinkIn(c.uri, BrowserUtils.whereToOpenLink(e)) } : { rows: rowsOf(c) }) })) : [{ name: "Empty", off: true }]

// --- the bar at the top ---
const Bar = window.Bar = {
    make() {
        const hold = (b, by) => { b.oncontextmenu = e => { e.preventDefault(); this.way(b, by) }; return b }, t = n => Cfg.v.toolbarLabels ? { text: n, cls: "q" } : {}
        $("bar").replaceChildren(...[btn("layout-sidebar", `Show or hide the sidebar (${Keys.of("sidebar")})`, () => Side.toggle(), { id: "toggle" }), ...(Cfg.v.showNav ? [hold(btn("arrow-left", `Back (${Keys.of("back")}). Right click shows where to.`, () => step(-1), { id: "back" }), -1), hold(btn("arrow-right", `Forward (${Keys.of("forward")})`, () => step(1), { id: "forward" }), 1)] : []), btn("refresh", `Reload (${Keys.of("reload")})`, () => { const x = Tabs.active; x.busy ? x.linkedBrowser.satTop() : reload() }, { id: "reload" }), Cfg.v.btnHome && btn("home", "Start page", goHome, { id: "home" }), PRIVATE && make("span", { id: "priv" }, icon("eye-off"), "Private"),
            make("div", { id: "where" }, btn("lock", "This site", (e, b) => siteCard(b), { id: "site" }), make("input", { id: "address", ariaLabel: "Address or search", placeholder: "Search or type an address", spellcheck: false, autocomplete: "off", role: "combobox" }), btn("book", `Read without distractions (${Keys.of("reader")})`, () => read(), { id: "reader" }), Cfg.v.btnBookmark && btn("star", `Bookmark this page (${Keys.of("bookmark")})`, () => Marks.toggle(), { id: "star" }), make("div", { id: "hints", role: "listbox", hidden: true })),
            Cfg.v.btnZoom && btn("", "Back to the normal size", () => Zoom.by(0), { id: "zoom", text: "", cls: "q" }), this.exts ??= make("div", { id: "buttons" }), Cfg.v.btnDownloads && btn("download", `Downloads (${Keys.of("downloads")})`, () => openPage("downloads"), { id: "fetching", ...t("Downloads") }), ...(Cfg.v.btnAi ? [Cfg.v.agent && !PRIVATE && btn("robot", `Agents (${Keys.of("agents")})`, () => window.Ask?.toggle("agents"), { id: "agents", ...t("Agents") }), btn("sparkles", `Ask AI (${Keys.of("ask")})`, () => window.Ask?.toggle("ask"), { id: "askAi", ...t("Ask AI") })] : []), btn("dots-vertical", "Menu", (e, b) => this.menu(b), { id: "more" })].filter(Boolean))
        Hints.listen(); this.show(); this.loads()
    },
    show() {
        const t = Tabs.active; if (!t || !$("address")) return; const b = t.linkedBrowser, a = $("address"), url = t.home ? "" : t.own ? "" : t.busy && t.url === "about:blank" ? t.wants?.startsWith(OWN) ? "" : t.wants ?? "" : t.fault?.url || honest(t.asleep ? t.url : b.currentURI), un = url
        if (document.activeElement !== a) { a.value = t.url.startsWith("about:reader") ? ReaderMode.getOriginalUrl(t.url) ?? un : un; a.classList.toggle("plain", Cfg.v.plainRed && /^http:/.test(url) && !/^http:\/\/(localhost|127\.|\[::1\]|[^/]*\.test)/.test(url)) }
        const set = (id, name, on = true) => { const e = $(id); if (!e) return; e.hidden = !on; if (name && e.firstChild.textContent !== ICONS[name]) e.firstChild.textContent = ICONS[name] }, S = Ci.nsIWebProgressListener, st = t.asleep ? 0 : b.securityUI?.state ?? 0, safe = !!(st & S.STATE_IS_SECURE)
        if ($("back")) { $("back").disabled = !b.canGoBack; $("forward").disabled = !b.canGoForward } set("reload", t.busy ? "x" : "refresh"); set("site", t.home || t.own ? "search" : t.fault ? "alert-triangle" : safe ? "lock" : /^http:/.test(t.url) ? "lock-open" : "world")
        set("reader", "book", t.article || t.url.startsWith("about:reader")); $("reader").classList.toggle("on", t.url.startsWith("about:reader")); set("star", t.marked ? "star-filled" : "star", /^(https?|file):/.test(t.url)); $("star")?.classList.toggle("on", !!t.marked)
        const z = Zoom.of(t); if ($("zoom")) { $("zoom").hidden = z === (t.own ? 100 : Cfg.v.zoom); $("zoom").textContent = z + " %" } if (t.looked !== t.url) { t.looked = t.url; t.marked = false; Marks.look(t) } Ask.turned(); Fault.draw(); this.load(); Side.buttons()
    },
    load() { const t = Tabs.active; $("load").style.setProperty("--done", t.busy ? t.done * 100 + "%" : "0%") },
    loads() { const b = $("fetching"), n = Loads.now; if (!b) return; b.querySelector("#share")?.remove(); const text = n ? [n.amount, n.speed, n.left].filter(Boolean).join(" · ") : Cfg.v.toolbarLabels ? "Downloads" : ""; let s = b.querySelector("span:not(.i)"); if (!s) b.append(s = make("span")); s.textContent = text; s.hidden = !text; b.setAttribute("tooltiptext", n?.what ?? `Downloads (${Keys.of("downloads")})`); if (n) b.append(make("span", { id: "share", style: `width: calc((100% - 8px) * ${n.share})` })); b.classList.toggle("on", !!n) },
    /** The pages behind Back or Forward, the nearest first. */
    way(b, by) { const h = Tabs.active.linkedBrowser.browsingContext?.sessionHistory, rows = []; for (let i = h.index + by; i >= 0 && i < h.count && rows.length < 12; i += by) { const e = h.getEntryAtIndex(i), to = i; rows.push({ name: cut(e.title || honest(e.URI), 70), icon: by < 0 ? "arrow-left" : "arrow-right", run: () => Tabs.active.linkedBrowser.gotoIndex(to) }) } if (rows.length) Menu.at(rows, b) },
    menu(b) { const e = Keys.entry.bind(Keys), page = Tabs.active.home; Menu.at([e("newTab", "plus"), !PRIVATE && e("window", "external-link"), e("private", "eye-off"), e("reopen", "arrow-back-up", !Session.closed.length), null, e("find", "file-search", page), e("print", "download", page), e("paper", "printer", page), e("save", "file", page), e("reader", "book", page), null, e("zoomIn", "zoom-in"), e("zoomOut", "zoom-out"), e("fullscreen", "maximize"), e("split", "layout-columns"), null, e("bookmarks", "bookmarks"), e("history", "history"), e("downloads", "download"), window.Logins && e("logins", "key"), { name: "Extensions", icon: "puzzle", run: () => openExtensions() }, null, e("devtools", "code"), e("settings", "settings"), null, { ...e("panic", "trash"), run: async () => { if ((await Dialogs.card({ title: "Wipe everything and close?", text: "History, sign-ins, open tabs and all that sites stored are deleted. Bookmarks, saved passwords, extensions and settings stay.", buttons: ["Wipe", "Stay"] })).button === 0) parts.panic() } }, e("quit", "x")].filter(x => x !== false), b) },
}
const { ContentBlockingAllowList: Allow } = ChromeUtils.importESModule("moz-src:///toolkit/components/antitracking/ContentBlockingAllowList.sys.mjs")
/** The site: is the connection safe, what may it do, what has it stored. */
function siteCard(under) {
    const t = Tabs.active, b = t.linkedBrowser; if (t.home || t.own || t.asleep) return focusAddress(); const P = Services.perms, p = b.contentPrincipal, h = honestHost(b.currentURI) || t.title, safe = !!(b.securityUI?.state & Ci.nsIWebProgressListener.STATE_IS_SECURE), cert = b.securityUI?.secInfo?.serverCert, web = /^https?:/.test(t.url)
    const names = { "desktop-notification": "Notifications", geolocation: "Your location", camera: "Camera", microphone: "Microphone", popup: "Pop-up windows", "persistent-storage": "Keeping files", "local-network": "Your network", "loopback-network": "This computer", midi: "MIDI", xr: "Headset", "autoplay-media": "Playing by itself" }, own = web ? P.getAllForPrincipal(p).filter(x => names[x.type]) : []
    card(under, make("h2", {}, h), make("p", {}, web ? safe ? `Encrypted. ${cert ? "Proven by " + (cert.issuerOrganization || cert.issuerCommonName) + "." : ""}` : "Not encrypted: everyone on the way can read and change it." : "A page on this computer."),
        own.map(x => lineSwitch(names[x.type], x.capability === P.ALLOW_ACTION, on => P.addFromPrincipal(p, x.type, on ? P.ALLOW_ACTION : P.DENY_ACTION))), web && lineSwitch("Protection against tracking", !Allow.includes(b), on => { on ? Allow.remove(b) : Allow.add(b); reload(t) }, "Turn it off when something on this site doesn't work"), web && lineSwitch("Never let this site sleep", t.awake, on => Tabs.keepAwake(t, on)),
        web && btn("trash", "", () => { $("card").hidePopup(); Services.clearData.deleteDataFromSite(b.contentPrincipal.baseDomain || h, p.originAttributes, true, Ci.nsIClearDataService.CLEAR_COOKIES_AND_SITE_DATA | Ci.nsIClearDataService.CLEAR_ALL_CACHES, () => { toast(h + " remembers nothing any more"); reload(t) }) }, { text: "Delete what this site stored" }))
}

// --- what the address field offers while somebody types ---
const Hints = window.Hints = {
    list: [], at: -1, turn: 0,
    listen() {
        const a = $("address"); a.oninput = e => this.search(e.inputType?.startsWith("delete")); a.onfocus = () => { setTimeout(() => { if (document.activeElement === a) a.select() }, 0) }; a.onblur = () => { this.hide(); Bar.show() }
        a.onkeydown = e => {
            if (e.key === "ArrowDown" || e.key === "ArrowUp") { e.preventDefault(); if (!this.list.length) return this.search(true); this.pick((this.at + (e.key === "ArrowDown" ? 1 : -1) + this.list.length + 1) % (this.list.length + 1)) }
            else if (e.key === "Escape") { if (!$("hints").hidden) this.hide(); else { a.blur(); Tabs.active.linkedBrowser.focus() } } else if (e.key === "Enter") this.go(this.list[this.at] ?? { url: toUrl(a.value), words: a.value }, e.altKey ? "tab" : "current"); else return
            e.stopPropagation()
        }
    },
    typed: "", pick(i) { this.at = i >= this.list.length ? -1 : i; [...$("hints").children].forEach((r, n) => r.setAttribute("aria-selected", n === this.at)); $("address").value = this.at < 0 ? this.typed : this.list[this.at].kind === "search" ? this.typed : honest(this.list[this.at].url) },
    go(h, where) { const a = $("address"); if (!h.url || !(h.words ?? "x").trim()) return; this.hide(); if (h.tab && h.tab.index >= 0) { a.blur(); return Tabs.pick(h.tab) } Tabs.active.typed = h.words; where === "tab" ? Tabs.add(h.url) : Tabs.go(h.url); a.blur(); Tabs.active.linkedBrowser.focus() },
    hide() { this.turn++; this.list = []; this.at = -1; $("hints").hidden = true },
    async search(deleted) {
        const a = $("address"), text = this.typed = a.value, words = text.trim().toLowerCase(), turn = ++this.turn; if (!words) return this.hide()
        const like = s => "%" + s.replace(/[%_\\]/g, "\\$&") + "%", parts = words.split(/\s+/).slice(0, 5), found = [], seen = new Set(), add = x => { if (found.length < 7 && !seen.has(x.url)) { seen.add(x.url); found.push(x) } }
        const fits = t => parts.every(w => (t.title + " " + t.url).toLowerCase().includes(w)); for (const t of Tabs.all) if (t !== Tabs.active && !t.own && !t.job && found.length < 2 && fits(t)) add({ kind: "tab", url: t.url, title: t.title, tab: t })
        let host = ""
        try {
            const db = await PlacesUtils.promiseDBConnection(), rows = await db.executeCached(`SELECT h.url, IFNULL(b.title, h.title) AS title, b.id AS mark FROM moz_places h LEFT JOIN moz_bookmarks b ON b.fk = h.id WHERE (h.hidden = 0 OR b.id NOT NULL) AND ${[0, 1, 2, 3, 4].map(i => `(:w${i} = '' OR h.url LIKE :w${i} ESCAPE '\\' OR h.title LIKE :w${i} ESCAPE '\\' OR b.title LIKE :w${i} ESCAPE '\\')`).join(" AND ")} GROUP BY h.id ORDER BY h.frecency DESC LIMIT 12`, Object.fromEntries([0, 1, 2, 3, 4].map(i => ["w" + i, parts[i] ? like(parts[i]) : ""])))
            for (const r of rows) if (/^(https?|file|ftp):/.test(r.getResultByName("url"))) add({ kind: r.getResultByName("mark") ? "bookmark" : "history", url: r.getResultByName("url"), title: r.getResultByName("title") || "" })
            if (!deleted && /^[^\s/:?]+$/.test(words)) { const o = await db.executeCached("SELECT host FROM moz_origins WHERE host LIKE :a ESCAPE '\\' OR host LIKE :b ESCAPE '\\' ORDER BY frecency DESC LIMIT 1", { a: like(words).slice(1), b: "www." + like(words).slice(1) }); host = o[0]?.getResultByName("host").replace(/^www\./, "") ?? "" }
        } catch (e) { Cu.reportError(e) }
        if (turn !== this.turn || document.activeElement !== a) return
        if (host.startsWith(words) && host !== words && a.value === text && a.selectionEnd === text.length) { a.value = text + host.slice(words.length); a.setSelectionRange(text.length, a.value.length) }
        const url = toUrl(text), web = /^[a-z-]+:/.test(url) && !url.startsWith(Cfg.searchUrl.split("%s")[0]); if (!web || /\s/.test(text.trim())) found.unshift({ kind: "search", url, title: text.trim(), words: text }); else if (!web) found.push({ kind: "search", url: toUrl("? " + text), title: text })
        this.list = found.slice(0, 8); this.at = -1; const glyph = { tab: "layout-sidebar", bookmark: "star", history: "history", search: "search" }
        $("hints").replaceChildren(...this.list.map(h => { const r = make("div", { className: "hint", role: "option", ariaSelected: "false" }, icon(glyph[h.kind]), make("b", {}, h.title || Services.io.newURI(h.url).displaySpec), make("small", {}, h.kind === "search" ? "with " + Cfg.searchName : h.kind === "tab" ? "Go to the open tab" : honest(h.url).replace(/^https?:\/\/(www\.)?/, ""))); r.onmousedown = e => { e.preventDefault(); this.go(h, e.button === 1 || e.ctrlKey ? "tab" : "current") }; return r })); $("hints").hidden = !this.list.length
    },
}

// --- the list at the side, or at the top ---
const atTop = () => Cfg.v.tabs === "top"
const Side = window.Side = {
    make() {
        const side = !atTop(), low = (n, i, run) => btn(i, "", run, { text: n, cls: "q" }), box = side ? $("side") : $("strip"), lists = [make("div", { className: "pins", role: "tablist", ariaLabel: "Pinned tabs" }), make("div", { className: "tabs", role: "tablist", ariaLabel: "Tabs", tabIndex: -1 })], fresh = btn("plus", Keys.of("newTab"), newTab, side ? { text: "New tab", id: "new", cls: "" } : { id: "new" }), space = btn("folder", "Workspaces", (e, b) => Tabs.spaceMenu(b), { id: "space", text: "", cls: "q" })
        $("side").replaceChildren(); $("strip").replaceChildren(); $("strip").hidden = side; lists[1].ondblclick = e => { if (e.target === lists[1]) newTab() }
        if (side) box.append(fresh, space, ...lists, ...[["Bookmarks", "bookmarks"], ["History", "history"], ["Downloads", "download"], ["Settings", "settings"]].map(([n, i]) => Object.assign(low(n, i, () => openPage(n.toLowerCase())), { className: "q low" })), this.edge()); else box.append(space, ...lists, fresh)
        this.show(); Tabs.order(); Tabs.all.forEach(t => Tabs.name(t))
    },
    space() { const b = $("space"), s = Tabs.spaces.find(s => s.id === Tabs.space); if (!b) return; b.hidden = !s; b.lastChild.textContent = s?.name ?? "" },
    buttons() { const u = Tabs.active.url; for (const b of document.querySelectorAll("#side .low")) b.classList.toggle("on", u.startsWith(OWN + "own.html#" + b.lastChild.textContent.toLowerCase())) },
    show() { const on = !atTop() && Cfg.v.sidebar; $("middle").classList.toggle("right", Cfg.v.tabs === "right"); $("side").style.setProperty("--side", Cfg.v.sidebarWidth + "px"); if (!on && !$("side").classList.contains("over")) $("side").hidden = true; if (on) { $("side").hidden = false; $("side").classList.remove("over") } $("toggle").hidden = atTop() },
    toggle() { this.peek(false); Cfg.set("sidebar", !Cfg.v.sidebar) },
    /** Hidden, it comes out when the pointer is at the edge, and goes again when it leaves. */
    peek(on) { if (Cfg.v.sidebar || atTop()) return; $("side").classList.toggle("over", on); $("side").hidden = !on },
    edge() { const e = make("div", { id: "edge" }); e.onpointerdown = d => { e.setPointerCapture(d.pointerId); const r = $("side").getBoundingClientRect(), right = Cfg.v.tabs === "right"; let w = Cfg.v.sidebarWidth; e.onpointermove = m => { w = Math.round(Math.max(160, Math.min(480, right ? r.right - m.clientX : m.clientX - r.left))); $("side").style.setProperty("--side", w + "px") }; e.onpointerup = () => { e.onpointermove = null; Cfg.set("sidebarWidth", w) } }; return e },
}

// The buttons of extensions, and the popup under them.
const Buttons = window.Buttons = {
    draw(action) {
        const id = action.extension.id, d = action.getContextData(Tabs.active), { icon } = ChromeUtils.importESModule("resource://gre/modules/ExtensionParent.sys.mjs").ExtensionParent.IconDetails.getPreferredIcon(d.icon ?? {}, action.extension, 16 * devicePixelRatio)
        let b = [...$("buttons").children].find(x => x.extension === id)
        if (!b) { b = Object.assign(make("button", { className: "q" }, make("img", { alt: "" }), make("b")), { extension: id }); b.onclick = e => action.click(window, e); $("buttons").append(b) }
        const [img, badge] = b.children, colour = c => `rgba(${c[0]},${c[1]},${c[2]},${c[3] / 255})`
        if (img.src !== icon) img.src = icon
        b.setAttribute("tooltiptext", d.title); b.ariaLabel = d.title; b.disabled = !d.enabled; badge.textContent = d.badgeText ?? ""; badge.hidden = !d.badgeText
        badge.style.background = colour(d.badgeBackgroundColor); badge.style.color = colour(action.getProperty(Tabs.active, "badgeTextColor") ?? d.badgeDefaultColor ?? [255, 255, 255, 255])
    },
    drop(id) { [...$("buttons").children].find(x => x.extension === id)?.remove() },
    open(extension, url) {
        const p = $("popup"); if (p.state !== "closed") p.hidePopup()
        const b = document.createXULElement("browser"), style = (w, h) => Object.assign(b.style, { width: w + "px", minWidth: w + "px", height: h + "px", minHeight: h + "px" })
        for (const [k, v] of Object.entries({ type: "content", disableglobalhistory: "true", messagemanagergroup: "webext-browsers", "webextension-view-type": "popup", remote: "true", remoteType: extension.remoteType, maychangeremoteness: "true", initialBrowsingContextGroupId: extension.policy.browsingContextGroupId })) b.setAttribute(k, v)
        style(30, 30)
        const start = () => {
            ChromeUtils.importESModule("resource://gre/modules/ExtensionParent.sys.mjs").ExtensionParent.apiManager.emit("extension-browser-inserted", b)
            const mm = b.messageManager; mm.addMessageListener("Extension:BrowserResized", ({ data }) => style(data.width, data.height))
            mm.loadFrameScript("chrome://extensions/content/ext-browser-content.js", false, true)
            mm.sendAsyncMessage("Extension:InitBrowser", { allowScriptsToClose: true, maxWidth: 800, maxHeight: 600, stylesheets: [] })
        }
        const close = { close: () => p.hidePopup() }
        b.addEventListener("DidChangeBrowserRemoteness", start); b.addEventListener("DOMWindowClose", () => p.hidePopup())
        p.addEventListener("popupshown", () => { p.replaceChildren(b); start(); b.fixupAndLoadURIString(url, { triggeringPrincipal: extension.principal }); b.focus() }, { once: true }) // a page can only be made once the panel is on the screen
        p.addEventListener("popuphidden", () => { p.replaceChildren(); extension.forgetOnClose(close) }, { once: true }); extension.callOnClose(close)
        p.openPopup([...$("buttons").children].find(x => x.extension === extension.id) ?? $("buttons"), "bottomright topright")
    },
}


/** The addresses Firefox's command line hands to a new window: a list, or one with its details. A single text is only its start page. */
function asked([a, more] = []) {
    const list = a instanceof Ci.nsIArray ? a : null, text = x => x instanceof Ci.nsISupportsString ? x.data : typeof x === "string" ? x : ""
    const fine = u => u && !/^(javascript|data|chrome|resource):/i.test(u) // any program can start us with any text
    if (!list) return more === undefined ? [] : [text(a)].filter(fine); const first = list.queryElementAt(0, Ci.nsISupports)
    return (first instanceof Ci.nsIArray ? [...Array(first.length).keys()].map(i => first.queryElementAt(i, Ci.nsISupportsString).data) : [text(first)]).filter(fine)
}

// --- leaving ---
let sure = false
const manyFine = async l => { const n = l.filter(t => !t.job && !t.home).length; return !Cfg.v.confirmClose || n < 2 || (await Dialogs.card({ title: `Close ${n} tabs?`, text: Cfg.v.remember && !PRIVATE ? "They come back the next time you open the browser." : "They won't come back.", buttons: ["Close", "Stay"] })).button === 0 }
/** Closes the window after every page that may lose something has been asked. */
async function leaveWindow() { if (sure) return true; if (!await manyFine(Tabs.all)) return false; for (const t of [...Tabs.all]) if (!await Tabs.mayGo(t)) return false; sure = true; Session.leave(window); window.close(); return true }
async function quit() { if (!await manyFine([...Services.wm.getEnumerator("navigator:browser")].flatMap(w => w.Tabs?.all ?? []))) return; for (const w of Services.wm.getEnumerator("navigator:browser")) for (const t of [...w.Tabs?.all ?? []]) if (!await w.Tabs.mayGo(t)) return; Session.save(); Services.startup.quit(Ci.nsIAppStartup.eAttemptQuit) }

// Firefox's own menu code for extensions looks for these when a window opens, and the engine's helpers for the rest.
window.SidebarController = { promiseInitialized: Promise.resolve(), currentID: null, browser: null }
window.TabContextMenu = { contextTab: null }
window.gBrowser = { get selectedBrowser() { return Tabs.active?.linkedBrowser }, get selectedTab() { return Tabs.active }, get browsers() { return Tabs.all.map(t => t.linkedBrowser) }, get tabs() { return Tabs.all }, getTabForBrowser: b => Tabs.of(b) ?? null, getBrowserForTab: t => t.linkedBrowser, getTabDialogBox: b => ({ open: (url, o, ...args) => { const w = openDialog(url, "_blank", "chrome,centerscreen,resizable", ...args); return { closedPromise: new Promise(r => { const o = { observe(s, t) { if (t === "domwindowclosed" && s === w) { Services.ww.unregisterNotification(o); r() } } }; Services.ww.registerNotification(o) }), dialog: w } } }), getIcon: t => t.icon, setIcon: (t, url) => Tabs.icon(t.linkedBrowser, url), getCachedFindBar: () => Find.bar, getFindBar: async () => Find.bar }
window.gBrowserInit = { delayedStartupFinished: true, isAdoptingTab: () => false }

addEventListener("DOMContentLoaded", () => { window.browserDOMWindow = doors; window.wear0 = wear(window) }, { once: true })
window.XULBrowserWindow = { // the engine tells where a link under the pointer leads
    QueryInterface: ChromeUtils.generateQI(["nsIXULBrowserWindow"]), setOverLink(url) { const l = $("link"); clearTimeout(this.time); if (url) { l.textContent = cut(honest(url), 300); l.hidden = false } else this.time = setTimeout(() => { l.hidden = true }, 80) },
    showTooltip(x, y, text, dir, b) { const t = $("aHTMLTooltip"); t.label = text; t.style.direction = dir; t.openPopupAtScreen(x, y, false, null) }, hideTooltip() { $("aHTMLTooltip").hidePopup() }, onBeforeLinkTraversal: (target, uri, node) => target, get tabCount() { return Tabs.all.length },
}
addEventListener("load", async () => {
    window.docShell.treeOwner.QueryInterface(Ci.nsIInterfaceRequestor).getInterface(Ci.nsIAppWindow).XULBrowserWindow = window.XULBrowserWindow
    Pace.watch(window); Bar.make(); Side.make(); const cutter = make("div", { id: "cut" }); $("pages").append(cutter); cutter.onpointerdown = e => { cutter.setPointerCapture(e.pointerId); const r = $("pages").getBoundingClientRect(); cutter.onpointermove = m => { Tabs.cut = Math.max(20, Math.min(80, (m.clientX - r.left) / r.width * 100)); $("pages").style.setProperty("--cut", Tabs.cut + "%") }; cutter.onpointerup = () => { cutter.onpointermove = null } }
    $("pages").addEventListener("focusin", e => { const t = Tabs.of(e.target); if (t && t !== Tabs.active && Tabs.split?.includes(t)) Tabs.pick(t) })
    addEventListener("keydown", Keys.pressed, { capture: true, mozSystemGroup: true }); addEventListener("close", e => { if (!sure) { e.preventDefault(); leaveWindow() } }); addEventListener("unload", () => { if (!sure) Session.leave(window) }, { once: true })
    addEventListener("AppCommand", e => { if (e.command === "Back") step(-1); if (e.command === "Forward") step(1) }); addEventListener("mouseup", e => { if (e.button === 3 || e.button === 4) step(e.button === 3 ? -1 : 1) }, true)
    addEventListener("mousemove", e => { if (document.documentElement.classList.contains("bare") && !document.fullscreenElement && window.fullScreen) { if (e.clientY < 3) document.documentElement.classList.remove("bare") } else if (window.fullScreen && !document.fullscreenElement && e.clientY > 90 && document.activeElement !== $("address")) document.documentElement.classList.add("bare"); if (!Cfg.v.sidebar) { const x = Cfg.v.tabs === "right" ? innerWidth - 1 - e.clientX : e.clientX; if (x < 3 && $("side").hidden) Side.peek(true); else if ($("side").classList.contains("over") && x > Cfg.v.sidebarWidth + 24 && $("menu").state === "closed" && $("tabContextMenu").state === "closed") Side.peek(false) } })
    addEventListener("fullscreen", () => { if (!window.fullScreen && !document.fullscreenElement) document.documentElement.classList.remove("bare") }); addEventListener("MozSwipeGestureMayStart", e => { const b = Tabs.active.linkedBrowser; const [l, r] = Cfg.v.swipe === "flipped" ? [e.DIRECTION_RIGHT, e.DIRECTION_LEFT] : [e.DIRECTION_LEFT, e.DIRECTION_RIGHT]; e.allowedDirections = (b.canGoBack ? l : 0) | (b.canGoForward ? r : 0); e.preventDefault() }, true); addEventListener("MozSwipeGesture", e => { step((e.direction === e.DIRECTION_LEFT) !== (Cfg.v.swipe === "flipped") ? -1 : 1); e.preventDefault() }, true); for (const n of ["Start", "Update", "End"]) addEventListener("MozSwipeGesture" + n, e => e.preventDefault(), true)
    $("tip").addEventListener("popupshowing", e => { const n = e.target.triggerNode?.closest?.("[tooltiptext]"), text = n?.getAttribute("tooltiptext"); if (!text) return e.preventDefault(); e.target.label = text })
    const marks = () => { for (const t of Tabs.all) if (t === Tabs.active) Marks.look(t); else t.looked = ""; Marks.row() }; PlacesUtils.observers.addListener(["bookmark-added", "bookmark-removed", "bookmark-title-changed", "bookmark-moved", "bookmark-url-changed"], marks); addEventListener("unload", () => PlacesUtils.observers.removeListener(["bookmark-added", "bookmark-removed", "bookmark-title-changed", "bookmark-moved", "bookmark-url-changed"], marks), { once: true })
    Cfg.on(c => { const any = (...k) => k.some(x => c.includes(x)); if (any("services", "aiService", "aiPage", "aiPrompts", "aiFont", "aiEnter")) Ask.changed(); if (any("agentAsk", "agent")) Agents.draw(); if (any("toolbarLabels", "showNav", "btnHome", "btnBookmark", "btnDownloads", "btnAi", "btnZoom", "keys", "agent")) Bar.make(); if (any("tabs", "keys")) Side.make(); if (any("sidebar", "sidebarWidth", "tabs")) Side.show(); if (any("closeButtons")) Tabs.all.forEach(t => Tabs.name(t)); if (any("spaces")) { for (const t of Tabs.all) t.space = Tabs.spaceOf(t.space); Tabs.space = Tabs.spaceOf(Tabs.space); Tabs.order() } if (any("zoom", "zooms")) Tabs.all.forEach(t => Zoom.apply(t)); if (any("bookmarksBar")) Marks.row(); if (any("keepTabs", "awake")) Tabs.rank(); if (any("titleBar")) title(); Bar.show() }, window)
    const title = () => document.documentElement.setAttribute("customtitlebar", !Cfg.v.titleBar); title()
    // what to show: addresses from the command line, a window's own tabs, what was open the last time, or a new tab
    await parts.ready; await Hub.load(); const arg = window.arguments?.[0], own = arg?.wrappedJSObject, line = arg instanceof Ci.nsICommandLine ? Line.read(arg) : null
    if (line?.hidden) { openWindow({ urls: line.urls, private: true }); return window.close() }
    const last = PRIVATE || own && !own.first ? [] : own?.first && Session.last || await Session.read(), test = Services.env.get("TRAEVL_URL"), urls = own?.urls ?? line?.urls ?? asked(window.arguments); if (test && !own) urls.push(...test.split(" "))
    if (own?.restore) Tabs.restore(own.restore); else if (last.length && Cfg.v.startWith === "tabs") { Tabs.restore(last[0]); for (const w of last.slice(1)) openWindow({ restore: w }) }
    urls.forEach((u, i) => Tabs.add(u, { active: !i })); if (!Tabs.all.length) { newTab() }
    Loads.start(); Marks.row(); setInterval(() => { if (Tabs.all.length > 1) Tabs.look() }, 60000)
    if (Services.env.get("TRAEVL_FULL")) { $("side").hidden = true; window.fullScreen = true }
    dump("window ready\n")
    // Extensions wait with their background pages until the first window is there.
    requestIdleCallback(() => { Services.obs.notifyObservers(window, "browser-delayed-startup-finished"); Services.obs.notifyObservers(window, "extensions-late-startup") })
}, { once: true })

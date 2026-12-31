"use strict"
// Tabs, groups, workspaces and two pages side by side. Extensions see the tabs through ext/tracker.js.
const { E10SUtils } = ChromeUtils.importESModule("resource://gre/modules/E10SUtils.sys.mjs")
const { SessionHistory } = ChromeUtils.importESModule("resource://gre/modules/sessionstore/SessionHistory.sys.mjs")
const { Session } = ChromeUtils.importESModule("chrome://traevl/content/session.sys.mjs")
window.Session = Session
const SYSTEM = Services.scriptSecurityManager.getSystemPrincipal(), OWN = "chrome://traevl/content/", HOME = OWN + "home.html"
const TINTS = { accent: "var(--accent)", blue: "#4f8fd0", violet: "#9370d0", red: "#d0606a", green: "#3f9e62", grey: "#7d8a88" } // of groups
const hostOf = url => { try { return new URL(url).hostname.replace(/^www\./, "") } catch { return "" } }

class Tab extends EventTarget {
    id = Session.id(); window = window; linkedBrowser = null; pinned = false; opener = null; from = null; icon = ""; sound = false; muted = false; capture = ""; used = Date.now(); space = ""; group = ""; job = ""; asleep = null; rests = false; fault = null; article = false; loads = 0; busy = false; done = 0
    get browser() { return this.linkedBrowser } // the engine uses both names
    get tagName() { return "tab" } get documentGlobal() { return this.window } get ownerDocument() { return this.window.document } // the developer tools take it for Firefox's element
    get index() { return Tabs.all.indexOf(this) }
    get url() { return this.asleep ? this.asleep.url : this.linkedBrowser.currentURI?.spec ?? "about:blank" }
    get home() { return this.url === HOME || this.url === "about:blank" && !this.busy && !this.linkedBrowser.browsingContext?.sessionHistory?.count } // the start page
    get own() { return this.url.startsWith(OWN) } // one of our pages: settings, history and so on
    get title() { return (this.asleep ? this.asleep.title : this.linkedBrowser.contentTitle) || (this.home ? "New tab" : this.url === "about:blank" ? this.wants?.replace(/^\w+:\/\/(www\.)?/, "") || "New tab" : honest(this.url).replace(/^\w+:\/\/(www\.)?/, "")) }
    get awake() { const h = hostOf(this.url); return !!h && Tabs.awakeSites().some(s => h === s || h.endsWith("." + s)) }
}

const Tabs = window.Tabs = {
    all: [], active: null, listeners: new Set(), split: null, cut: 50, space: "",
    of(browser) { return this.all.find(t => t.linkedBrowser === browser) },
    tell(type, detail) { window.dispatchEvent(new CustomEvent(type, { detail })) },
    last(job) { return this.all.findLastIndex(t => t.job === job) + 1 || (job ? this.all.length : 0) }, // the user's tabs first, then those of each agent together
    /** What a new page is put into. */
    put(tab, { remoteType, openWindowInfo } = {}) {
        const b = tab.linkedBrowser = document.createXULElement("browser"), local = remoteType === E10SUtils.NOT_REMOTE
        const set = { type: "content", messagemanagergroup: "browsers", context: "contentAreaContextMenu", tooltip: "aHTMLTooltip", autocompletepopup: "PopupAutoComplete", maychangeremoteness: "true", nodefaultsrc: "true", flex: "1", ...(!local && { remote: "true", remoteType: remoteType || E10SUtils.DEFAULT_REMOTE_TYPE }), ...(tab.userContextId && { usercontextid: tab.userContextId }) }
        for (const [k, v] of Object.entries(set)) b.setAttribute(k, v)
        if (openWindowInfo) b.openWindowInfo = openWindowInfo
        $("pages").append(b); b.docShellIsActive = false; this.listen(tab); return b
    },
    add(url, { active = true, index, pinned = false, opener = null, userContextId, principal = SYSTEM, openWindowInfo = null, remoteType, state, job = "", space, beside, blank, group } = {}) {
        const tab = new Tab, first = !this.active; if (!url && !openWindowInfo && !state && !blank) url = HOME
        Object.assign(tab, { opener, from: active ? this.active : null, pinned: !!pinned, job, userContextId: +(userContextId ?? 0) || 0, space: space ?? opener?.space ?? this.space, wants: url })
        tab.row = this.row(tab)
        const own = this.last(job), pins = this.all.filter(t => t.pinned).length, here = this.active?.index + 1 || 0
        let at = index ?? (opener && !job || beside || Cfg.v.newTabNext ? Math.min(opener ? opener.index + 1 : here, own) : own)
        if (index == null && !active && opener) while (at < own && this.all[at].opener === opener) at++ // several links stay in the order they were opened
        at = job ? own : Math.max(Math.min(at, own), pinned ? 0 : pins); if (pinned) at = Math.min(at, pins)
        else if (!job) { tab.group = group ?? (state ? this.adopt(state.group) : opener ? opener.group : beside || Cfg.v.newTabNext ? this.active?.group ?? "" : ""); at = this.place(at, tab.group); tab.space = this.members(tab.group)[0]?.space ?? tab.space }
        this.all.splice(at, 0, tab)
        if (state) this.rest(tab, state)
        else this.put(tab, { openWindowInfo, remoteType: remoteType ?? ChromeUtils.predictRemoteTypeForURI(url || "about:blank", { useRemoteTabs: true, useRemoteSubframes: true, preferredRemoteType: E10SUtils.DEFAULT_REMOTE_TYPE }) })
        this.order(); this.name(tab)
        if (active || first) this.pick(tab, () => this.tell("TabOpen", { tab })); else this.tell("TabOpen", { tab })
        if (url && !state) this.go(url, tab, principal)
        this.rank(); Session.touch(); return tab
    },
    listen(tab) {
        const b = tab.linkedBrowser, tell = what => this.tell("TabChange", { tab, what }), send = name => (...x) => { for (const l of this.listeners) try { l[name]?.(b, ...x) } catch (e) { Cu.reportError(e) } }
        const filter = Cc["@mozilla.org/appshell/component/browser-status-filter;1"].createInstance(Ci.nsIWebProgress), W = Ci.nsIWebProgressListener, all = Ci.nsIWebProgress.NOTIFY_ALL, now = () => tab === this.active
        const change = send("onLocationChange"), state = send("onStateChange")
        tab.progress = { QueryInterface: ChromeUtils.generateQI(["nsIWebProgressListener", "nsIWebProgressListener2", "nsISupportsWeakReference"]),
            onLocationChange: (p, r, uri, flags) => {
                change(p, r, uri, flags); if (!p.isTopLevel) return
                if (!(flags & W.LOCATION_CHANGE_SAME_DOCUMENT)) { this.sounds(tab); tab.loads++; tab.article = false; tab.capture = ""; tab.icon = tab.own ? "" : tab.icon; Asks.left(b); tab.fault = flags & W.LOCATION_CHANGE_ERROR_PAGE ? Fault.read(b) : null; if (now()) { Find.close(); tellAt("") } }
                Zoom.apply(tab); this.name(tab); this.show(); Session.touch()
            },
            onStateChange: (p, r, flags, status) => {
                state(p, r, flags, status); if (!p.isTopLevel || !(flags & W.STATE_IS_NETWORK)) return
                if (flags & W.STATE_START) { tab.busy = true; tab.done = 0.05; tab.fresh = false } else { tab.busy = false; tab.done = 0; const n = tab.loads; setTimeout(() => { if (!tab.fresh && !tab.busy && tab.loads === n) this.icon(b, "") }, 1000); this.tell("PageDone", { tab }) }
                this.name(tab); this.show()
            },
            onProgressChange: (p, r, a, c, sum, of) => { if (of > 0) { tab.done = Math.max(tab.done, Math.min(0.95, sum / of)); if (now()) this.load() } },
            onProgressChange64(...x) { this.onProgressChange(...x) }, onRefreshAttempted: () => true, onStatusChange() {}, onContentBlockingEvent() {}, onSecurityChange: p => { if (p.isTopLevel && now()) this.show() } }
        filter.addProgressListener(tab.progress, all)
        const hook = () => { try { b.webProgress.removeProgressListener(filter) } catch {} b.webProgress.addProgressListener(filter, all) }
        tab.filter = filter; hook(); b.addEventListener("DidChangeBrowserRemoteness", hook)
        b.addEventListener("pagetitlechanged", () => { this.name(tab); tell("title"); Session.touch() })
        b.addEventListener("DidChangeBrowserRemoteness", () => this.sounds(tab)); this.sounds(tab)
        b.addEventListener("DOMWindowClose", e => { e.preventDefault(); this.close(tab) })
        b.addEventListener("oop-browser-crashed", e => { if (e.isTopFrame === false) return; tab.fault = { crash: true }; this.show() })
        b.addEventListener("DOMUpdateBlockedPopups", () => blockedPopups(tab))
        if (b.isRemoteBrowser) return // the page tells us itself where the pointer is
    },
    icon(b, url) { const tab = this.of(b); if (!tab) return; if (url) tab.fresh = true; if (tab.icon === url) return; tab.icon = url; this.name(tab); this.tell("TabChange", { tab, what: "icon" }); Session.touch() },
    go(url, tab = this.active, principal = SYSTEM) { tab.fault = null; this.wake(tab, true); tab.wants = url; tab.linkedBrowser.fixupAndLoadURIString(url, { triggeringPrincipal: principal, loadFlags: principal === SYSTEM ? Ci.nsIWebNavigation.LOAD_FLAGS_FROM_EXTERNAL & 0 : 0 }) },

    // --- choosing and closing ---
    pick(tab, opened, closing) {
        if (tab === this.active) return
        const before = this.active; if (before && !opened && !closing) before.from = null // whoever walks around doesn't expect to be taken back
        if (before) before.used = Date.now()
        this.wake(tab); this.active = tab; tab.used = Date.now(); if (tab.job) tab.seen = true
        this.choose(); if (!tab.job && !tab.pinned && tab.space !== this.space) { this.space = tab.space; this.order() } else if (this.groups.some(g => g.shut)) this.order()
        Find.close(); $("link").hidden = true; tellAt(""); if (document.fullscreenElement) document.exitFullscreen()
        this.lay(before); this.show(); Asks.draw(); Dialogs.draw(); tab.row.scrollIntoView({ block: "nearest" })
        opened?.(); this.tell("TabSelect", { tab, before: closing ? undefined : before }); this.rank(); Session.touch()
        if (opened ? tab.wants !== HOME : document.activeElement !== $("address")) tab.linkedBrowser.focus() // a new page gets the keyboard at once, the start page leaves it to the address
    },
    /** Which pages are on the screen: the open one, and the one beside it. */
    lay(before) {
        const pair = this.split && this.split.includes(this.active) ? this.split : null, on = pair ?? [this.active]
        $("pages").classList.toggle("two", !!pair); $("pages").style.setProperty("--cut", this.cut + "%")
        for (const t of new Set([before, ...(this.shown ?? []), ...on])) {
            if (!t || t.asleep) continue; const b = t.linkedBrowser, i = on.indexOf(t)
            b.toggleAttribute("beside", i >= 0 && t !== this.active); if (t === this.active) b.setAttribute("primary", "true"); else b.removeAttribute("primary")
            if (pair && i >= 0) b.setAttribute("slot", i ? "right" : "left"); else b.removeAttribute("slot")
            const live = i >= 0 || !!t.lively; if (b.docShellIsActive !== live) b.docShellIsActive = live; if (i >= 0 && t.rests) this.freeze(t, false)
            t.row.setAttribute("aria-selected", t === this.active); t.row.classList.toggle("beside", i >= 0 && t !== this.active)
        }
        this.shown = on; if (this.all.some(t => t.job)) Hub.mark()
    },
    beside(tab) { if (tab === this.active || tab.job) return; this.wake(tab); this.split = [this.active, tab]; this.lay(); this.show() },
    alone() { this.split = null; this.lay(); this.show() },
    near(tab) { const l = this.all.filter(t => t !== tab && t.job === tab.job && this.here(t) && !this.folded(t)), at = tab.index; return l.find(t => t.index > at) ?? l.at(-1) ?? this.listed().filter(t => t !== tab).at(-1) ?? this.recent(t => t !== tab && this.here(t)) },
    close(tab, { quiet } = {}) {
        if (tab.index < 0) return; const state = this.one(tab), home = tab.home
        if (this.split?.includes(tab)) { this.split = null; if (tab !== this.active) this.lay(tab) }
        if (!this.all.some(t => t !== tab && !t.job) && !tab.job) { if (this.all.length === 1 && (PRIVATE || Session.windowsCount?.() > 1)) return window.close(); this.add(null, { active: tab === this.active, space: this.space }); if (tab === this.active) focusAddress() }
        if (tab === this.active) this.pick(this.all.includes(tab.from) && tab.from !== tab && this.here(tab.from) ? tab.from : this.near(tab) ?? this.recent(t => t !== tab), null, true)
        if (!quiet && !home && !PRIVATE && (!tab.job || tab.lent || tab.seen)) Session.closing(state)
        Asks.left(tab.linkedBrowser, true); this.tell("TabClose", { tab }); this.all.splice(tab.index, 1); this.chosen.delete(tab); this.drop(tab); tab.row.remove(); this.order(); this.rank(); Session.touch()
    },
    drop(tab) { try { tab.linkedBrowser.webProgress.removeProgressListener(tab.filter) } catch {} tab.linkedBrowser.remove() },
    /** Asks the page first, where something may be lost. Says whether all of them went. */
    async askClose(...list) {
        const fine = []
        for (const t of list) { if (await this.mayGo(t)) fine.push(t); else if (list.length > 1) return false }
        for (const t of fine) this.close(t); return fine.length === list.length
    },
    async mayGo(tab) { const b = tab.linkedBrowser; if (tab.asleep || tab.fault || !b.isConnected || !b.hasBeforeUnload || tab.asking) return !tab.asking; tab.asking = true; try { return (await b.asyncPermitUnload()).permitUnload } catch { return true } finally { tab.asking = false } },
    others(tab, below) { return this.all.filter(t => t !== tab && !t.pinned && t.job === tab.job && this.here(t) && (!below || t.index > tab.index)) },
    async closeAll(list, stay) { const n = Session.closed.length; if (stay) this.pick(stay); const now = this.active; if (await this.askClose(...list) && Session.closed.length > n) toast(list.length === 1 ? "1 tab closed" : list.length + " tabs closed", "Undo", () => { let t; while (Session.closed.length > n) t = this.reopen(true); this.pick(this.all.includes(now) ? now : t) }) },
    reopen(quietly, which = Session.closed.at(-1)) {
        const i = Session.closed.indexOf(which); if (i < 0) return; Session.closed.splice(i, 1)
        const tab = this.add(null, { active: false, state: which, index: which.at, space: this.spaceOf(which.space) }); if (!quietly) this.pick(tab); return tab
    },
    move(tab, to, group = tab.group) {
        const from = tab.index, pins = this.all.filter(t => t.pinned && t !== tab).length, own = this.last("") - (tab.job ? 0 : 1); if (tab.job) return
        this.all.splice(from, 1); tab.group = tab.pinned ? "" : group; this.all.splice(tab.pinned ? Math.min(to, pins) : this.place(Math.max(Math.min(to, own), pins), group), 0, tab); this.order(); Session.touch()
        if (tab.index !== from) this.tell("TabMove", { tab, from })
    },
    /** To the job of an agent, or back to the user. */
    hand(tab, job) { if (tab.job === job) return; if (job && this.split?.includes(tab)) this.alone(); const from = tab.index; tab.pinned = false; tab.group = ""; tab.job = job; this.all.splice(from, 1); this.all.splice(this.last(job), 0, tab); if (!this.all.some(t => !t.job)) this.add(null, { active: false, space: this.space }); this.order(); this.name(tab); if (tab.index !== from) this.tell("TabMove", { tab, from }); this.rank(); Session.touch() },
    pin(tab, on = !tab.pinned) { if (tab.pinned === on || tab.job) return; tab.pinned = on; if (!on) tab.space = this.space; this.move(tab, on ? Infinity : 0); this.tell("TabChange", { tab, what: "pinned" }) },
    cycle(by) { const own = this.listed(), at = own.indexOf(this.active); this.pick(own[at >= 0 ? (at + by + own.length) % own.length : by > 0 ? 0 : own.length - 1]) },
    mute(tab, on = !tab.muted) { if (tab.asleep || tab.muted === on) return; tab.muted = on; this.sounds(tab); this.name(tab); this.tell("TabChange", { tab, what: "muted" }) },
    /** Sound belongs to a controller, and a page that comes from another process brings a new one, which knows nothing about being muted. */
    sounds(tab) {
        const c = tab.linkedBrowser.browsingContext?.mediaController; if (!c) return; if (c.isMuted !== tab.muted) tab.muted ? c.mute() : c.unmute(); if (tab.controller === c) return; tab.controller = c
        const hear = () => { if (tab.controller !== c || tab.sound === c.isAudible) return; tab.sound = c.isAudible; this.name(tab); this.tell("TabChange", { tab, what: "sound" }) }
        c.addEventListener("audiblechange", () => c.isAudible ? hear() : setTimeout(hear, 300)); hear() // a short gap, as between two songs, isn't silence
    },
    /** It is loaded again there, so what is written on it is asked about first. */
    async moveOut(tab) { if (!await this.mayGo(tab)) return; const s = { ...this.one(tab), pinned: false, group: null }; this.close(tab, { quiet: true }); openWindow({ restore: { tabs: [s], active: 0, space: s.space } }) },

    // --- groups: some tabs of one workspace under a name, always next to each other. Each belongs to one window ---
    groups: [], // [{id, name, colour, shut, row}]
    groupOf(t) { return this.groups.find(g => g.id === t.group) },
    members(id) { return id ? this.all.filter(t => t.group === id) : [] },
    folded(t) { return t !== this.active && !!this.groupOf(t)?.shut },
    adopt(g) { if (!g?.id) return ""; if (!this.groups.some(o => o.id === g.id)) this.groups.push({ id: String(g.id), name: String(g.name ?? ""), colour: g.colour in TINTS ? g.colour : "accent", shut: !!g.shut }); return String(g.id) },
    /** Where a tab may stand so that no group is torn: with its own one, never inside another. */
    place(at, group) {
        const first = this.all.findIndex(t => t.group && t.group === group); if (first >= 0) return Math.max(first, Math.min(at, this.all.findLastIndex(t => t.group === group) + 1))
        while (at > 0 && this.all[at]?.group && this.all[at].group === this.all[at - 1].group) at++; return at
    },
    /** Into a group. Without one, into a new one that stands where the first of them does. */
    gather(list, g) {
        const fresh = !g; if (fresh) { const used = this.groups.map(g => g.colour); this.groups.push(g = { id: crypto.randomUUID(), name: "", colour: Object.keys(TINTS).find(c => !used.includes(c)) ?? "accent", shut: false }) }
        for (const t of list) if (t.group !== g.id) this.move(t, this.members(g.id).length ? Infinity : t.index, g.id)
        this.choose(); if (fresh) this.nameGroup(g); return g
    },
    leave(list) { for (const t of [...list].reverse()) if (t.group) this.move(t, this.all.findLastIndex(o => o.group === t.group), ""); this.choose() },
    ungroup(g) { for (const t of this.members(g.id)) t.group = ""; this.order(); Session.touch() },
    fold(g, shut = !g.shut) { g.shut = shut; this.order(); Session.touch() },
    /** The name is written right where it stands. */
    nameGroup(g) {
        const b = g.row?.querySelector("button"); if (!b) return; let open = true
        const f = make("input", { value: g.name, placeholder: "Name the group", ariaLabel: "Name of the group", maxLength: 40, spellcheck: false }), end = (keep, back) => { if (!open) return; open = false; if (keep) g.name = f.value.trim(); f.replaceWith(b); this.order(); Session.touch(); if (back) this.active.linkedBrowser.focus() }
        f.onkeydown = e => { if (e.key === "Enter" && !e.isComposing) end(true, true); else if (e.key === "Escape") { e.stopPropagation(); end(false, true) } }; b.replaceWith(f); setTimeout(() => { f.focus(); f.select(); f.onblur = () => end(true) }, 50) // the menu gives the focus back first
    },
    groupRow(g) {
        if (!g.row) {
            const r = g.row = make("div", { className: "group own" }, btn("chevron-down", "", () => { if (!r.moved) this.fold(g) }, { text: "", cls: "q" }), make("span"))
            r.oncontextmenu = e => { e.preventDefault(); this.groupMenu(g, e) }; this.drags(r, e => e.target.localName !== "input", (o, way) => this.shift(g, o, way))
        }
        const b = g.row.querySelector("button"), n = this.members(g.id).length; g.row.style.setProperty("--tint", TINTS[g.colour]); g.row.lastChild.textContent = g.shut ? n : ""
        if (b) { b.firstChild.textContent = ICONS[g.shut ? "chevron-right" : "chevron-down"]; b.lastChild.textContent = g.name || "Group"; b.ariaExpanded = !g.shut; b.ariaLabel = `Group ${g.name}, ${n === 1 ? "1 tab" : n + " tabs"}` }
        return g.row
    },
    groupMenu(g, where) {
        const own = this.members(g.id)
        Menu.at([{ name: "New tab in the group", icon: "plus", run: () => { this.add(null, { group: g.id }); focusAddress() } }, { name: "Rename…", icon: "pencil", run: () => this.nameGroup(g) }, { name: "Colour", icon: "palette", rows: Object.entries(TINTS).map(([c, tint]) => ({ name: c[0].toUpperCase() + c.slice(1), tint, keys: c === g.colour ? "✓" : "", run: () => { g.colour = c; this.order(); Session.touch() } })) },
            this.spaceRow(own), null, { name: "Ungroup", icon: "minus", run: () => this.ungroup(g) }, { name: own.length === 1 ? "Close its tab" : `Close its ${own.length} tabs`, icon: "x", run: () => this.closeAll(own) }].filter(x => x !== false), where)
    },
    /** A tab is dragged over a line. The head of a group is its door: in from outside, out from inside. A closed group is passed as a whole. */
    dragOver(tab, r) {
        const t = this.all.find(t => t.row === r), g = this.groups.find(g => g.row === r); if (t) { if (!t.job && t.pinned === tab.pinned) this.move(tab, t.index, t.group); return } if (!g || tab.pinned) return
        const own = this.members(g.id), first = own[0].index; if (tab.group === g.id) this.move(tab, first, ""); else if (g.shut) this.move(tab, tab.index < first ? own.at(-1).index : first, ""); else this.move(tab, first, g.id)
    },
    /** A whole group is dragged over a line, `way` says down or up. */
    shift(g, r, way) {
        const t = this.all.find(t => t.row === r), other = this.groups.find(o => o.row === r) ?? (t && this.groupOf(t)), block = other ? this.members(other.id) : t && !t.job && !t.pinned ? [t] : [], own = this.members(g.id); if (!block.length || other === g) return
        const down = block[0].index > own[0].index, was = own.map(t => t.index); if (down !== way > 0) return
        const rest = this.all.filter(t => !own.includes(t)); rest.splice(rest.indexOf(down ? block.at(-1) : block[0]) + (down ? 1 : 0), 0, ...own); this.all.splice(0, Infinity, ...rest); this.order(); Session.touch(); own.forEach((tab, i) => this.tell("TabMove", { tab, from: was[i] }))
    },

    // --- several at once: Ctrl or Shift and a click ---
    chosen: new Set(),
    choose(list = []) { for (const t of this.chosen) { t.row.classList.remove("chosen"); t.row.ariaDescription = "" } this.chosen = new Set(list); for (const t of list) { t.row.classList.add("chosen"); t.row.ariaDescription = "Chosen" } },
    alsoChoose(tab, all) {
        const l = this.listed().filter(t => !t.pinned), a = l.indexOf(this.active), b = l.indexOf(tab); if (all) return this.choose(l.slice(Math.min(a < 0 ? b : a, b), Math.max(a, b) + 1))
        const now = new Set(this.chosen.size ? this.chosen : l.filter(t => t === this.active)); now.delete(tab) || now.add(tab); this.choose([...now])
    },

    // --- workspaces: every tab of the user is in one, and only those of the open one are listed ---
    get spaces() { return PRIVATE ? [] : Cfg.v.spaces }, // [{id, name}], none or at least two. The first one has the id ""
    spaceOf(id) { return this.spaces.some(s => s.id === id) ? id : this.spaces[0]?.id ?? "" },
    here(t) { return !!t.job || t.pinned || t.space === this.space },
    listed() { return this.all.filter(t => !t.job && this.here(t) && !this.folded(t)) },
    recent(fits) { return this.all.filter(t => !t.job && fits(t)).sort((a, b) => b.used - a.used)[0] },
    goSpace(id) { if (id === this.space) return; this.space = id; this.order(); const t = this.recent(t => !t.pinned && t.space === id); t ? this.pick(t) : newTab(); Session.touch() },
    addSpace(name, tabs) { const id = Date.now().toString(36); Cfg.set("spaces", [...(this.spaces.length ? this.spaces : [{ id: "", name: "Main" }]), { id, name }]); tabs ? this.toSpace(tabs, id) : this.goSpace(id) },
    dropSpace(id) { const left = this.spaces.filter(s => s.id !== id), name = this.spaces.find(s => s.id === id)?.name; Cfg.set("spaces", left.length > 1 ? left : []); toast(`“${name}” is gone. Its tabs are ${left.length > 1 ? `in “${left[0].name}”` : "with the others"}.`) },
    toSpace(tabs, id) {
        const list = [].concat(tabs); if (list.some(t => this.split?.includes(t))) this.alone()
        this.leave(list.filter(t => !this.members(t.group).every(o => list.includes(o)))); for (const t of list) t.space = id // only a whole group stays one
        if (list.includes(this.active)) { const n = this.near(this.active); n ? this.pick(n) : newTab() }
        this.order(); Session.touch(); toast(`Moved to “${this.spaces.find(s => s.id === id)?.name}”`, "Go there", () => this.pick(list[0]))
    },
    spaceRow(list) { return !PRIVATE && { name: "Move to a workspace", icon: "folder", rows: [...this.spaces.filter(s => s.id !== list[0].space).map(s => ({ name: s.name, icon: "folder", run: () => this.toSpace(list.filter(t => t.index >= 0), s.id) })), null, { name: "New workspace…", icon: "plus", run: () => this.nameSpace(null, list) }] } },
    spaceMenu(under) {
        const now = this.spaces.find(s => s.id === this.space)
        Menu.at([...this.spaces.map(s => ({ name: s.name, icon: s.id === this.space ? "check" : "folder", run: () => this.goSpace(s.id) })), null, { name: "New workspace…", icon: "plus", run: () => this.nameSpace() }, ...(now ? [{ name: "Rename…", icon: "pencil", run: () => this.nameSpace(now) }, { name: "Remove, keep its tabs", icon: "trash", run: () => this.dropSpace(now.id) }] : [])], under)
    },
    async nameSpace(s, tabs) {
        const r = await Dialogs.card({ title: s ? "Rename the workspace" : "New workspace", fields: [{ name: "Name", value: s?.name }], buttons: [s ? "Rename" : "Make it", "Cancel"] }), name = r.values[0].trim().slice(0, 40); if (r.button || !name) return
        s ? Cfg.set("spaces", this.spaces.map(o => o.id === s.id ? { ...o, name } : o)) : this.addSpace(name, tabs?.filter(t => t.index >= 0))
    },

    // --- memory and power: what isn't looked at rests after a while and then isn't loaded at all ---
    awakeSites() { return Cfg.v.awake.split(/[\s,]+/).map(s => (/:\/\//.test(s) ? hostOf(s) : s.replace(/[/:].*$/, "")).toLowerCase().replace(/^www\./, "")).filter(Boolean) },
    keepAwake(tab, on = !tab.awake) {
        const h = hostOf(tab.url), rest = () => this.awakeSites().filter(s => h !== s && !h.endsWith("." + s)); if (!h || on === tab.awake) return
        Cfg.set("awake", (on ? [...this.awakeSites(), h] : rest()).join(" ")); if (on) toast(h + " never sleeps now", "Undo", () => Cfg.set("awake", rest().join(" ")))
    },
    rank() { const kept = this.all.filter(t => !t.home && !t.job).sort((a, b) => b.used - a.used).slice(0, Cfg.v.keepTabs); for (const t of this.all) t.kept = kept.includes(t) || !!t.job },
    works(t) { return this.shown?.includes(t) || t.sound || t.capture || t.awake || t.busy || t.job || t.fault || t.linkedBrowser.browsingContext?.currentWindowGlobal?.isInitialDocument },
    page(t, name, data) { try { return t.linkedBrowser.browsingContext.currentWindowGlobal.getActor("TraevlPage").sendQuery(name, data).catch(() => null) } catch { return Promise.resolve(null) } },
    freeze(t, on) { if (t.asleep || t.rests === on) return; t.rests = on; for (const bc of t.linkedBrowser.browsingContext.getAllBrowsingContextsInSubtree()) try { bc.currentWindowGlobal.getActor("TraevlPage").sendAsyncMessage("rest", on) } catch {} this.name(t) },
    async look() { // once a minute, only while there is more than one tab
        const now = Date.now()
        for (const t of [...this.all]) {
            if (t.asleep || t.own || this.works(t)) continue; const idle = (now - t.used) / 60000
            if (Cfg.v.sleep && idle >= Cfg.v.sleep && !t.kept) await this.unload(t); else if (Cfg.v.freeze && idle >= Cfg.v.freezeAfter) this.freeze(t, true)
        }
    },
    /** Out of the memory. What was written on the page would be lost, so then it stays. */
    async unload(t) {
        if (t.asleep || t === this.active || this.shown?.includes(t)) return false
        const s = await this.page(t, "state"); if (s?.typed || t.linkedBrowser.hasBeforeUnload || t === this.active || t.index < 0) return false
        const state = { ...this.one(t), scroll: s && [s.x, s.y] }; this.drop(t); this.rest(t, state); this.name(t); this.tell("TabChange", { tab: t, what: "asleep" }); return true
    },
    freeAll() { return Promise.all(this.all.map(t => this.unload(t))) },
    /** A tab that is only a line in the list until somebody opens it. */
    rest(tab, state) {
        const b = tab.linkedBrowser = document.createXULElement("browser"), uri = Services.io.newURI(state.url), fixed = { currentURI: uri, contentTitle: state.title, innerWindowID: null, webProgress: null, contentPrincipal: Services.scriptSecurityManager.createNullPrincipal({}), fullZoom: 1, hasBeforeUnload: false, canGoBack: false, canGoForward: false, documentURI: uri }
        for (const [k, value] of Object.entries(fixed)) Object.defineProperty(b, k, { value, writable: true })
        Object.assign(tab, { asleep: state, icon: state.icon || (!PRIVATE && /^https?:/.test(state.url) ? "page-icon:" + state.url : ""), rests: false, sound: false, muted: !!state.muted, controller: null, fault: null, pinned: !!state.pinned, userContextId: state.userContextId ?? 0, used: state.used ?? 0, capture: "" })
    },
    wake(tab, empty) {
        const s = tab.asleep; if (!s) return; tab.asleep = null; tab.loads = 0; if (empty) return this.put(tab)
        const entry = s.entries?.[s.index - 1], b = this.put(tab, { remoteType: ChromeUtils.predictRemoteTypeForURI(s.url, { useRemoteTabs: true, useRemoteSubframes: true, preferredRemoteType: E10SUtils.DEFAULT_REMOTE_TYPE }) }); tab.wants = s.url
        if (entry) { SessionHistory.restoreFromParent(b.browsingContext.sessionHistory, { entries: s.entries, index: s.index }); b.browsingContext.sessionHistory.reloadCurrentEntry() } else this.go(s.url, tab)
        if (s.scroll?.[1] || s.scroll?.[0]) { const f = e => { if (e.detail.tab !== tab) return; removeEventListener("PageDone", f); if (tab.url === s.url) this.page(tab, "scroll", s.scroll) }; addEventListener("PageDone", f) }
        this.name(tab); this.tell("TabChange", { tab, what: "asleep" })
    },
    /** After a start those used last load behind the open one, one at a time so that it stays quick. */
    warm() { const t = this.all.filter(t => t.asleep && (t.kept || t.awake)).sort((a, b) => b.used - a.used)[0]; if (!t) return; if (this.all.some(t => t.busy) && ++this.waited < 20) return setTimeout(() => this.warm(), 500); this.waited = 0; this.wake(t); setTimeout(() => this.warm(), 500) }, waited: 0,

    // --- what is kept of them ---
    one(t) {
        const { row, ...group } = this.groupOf(t) ?? {}
        if (t.asleep) return { ...t.asleep, group: group.id && group, at: t.index, pinned: t.pinned, space: t.space, used: t.used, job: t.lent ? "" : t.job }
        const b = t.linkedBrowser, h = b.browsingContext?.sessionHistory, got = h?.count ? SessionHistory.collectFromParent(t.url, true, h) : null
        return { url: t.url, title: t.title, icon: t.icon.length < 20000 ? t.icon : "", entries: got?.entries ?? [], index: got?.index ?? 1, at: t.index, pinned: t.pinned, space: t.space, used: t.used, muted: t.muted && !t.job, scroll: t.scroll, ...(t.userContextId && { userContextId: t.userContextId }), ...(t.home && { home: true }), ...(group.id && { group }), ...(t.job && !t.lent && { job: t.job }) }
    },
    state() { const own = this.all; return { tabs: own.map(t => this.one(t)), active: Math.max(0, own.indexOf(this.active)), space: this.space, box: windowState === STATE_NORMAL ? [screenX, screenY, outerWidth, outerHeight] : null } },
    restore({ tabs, active, space }) { this.space = this.spaceOf(space ?? ""); const all = tabs.map((s, i) => this.add(null, { active: false, state: s, index: i, pinned: s.pinned, space: this.spaceOf(s.space ?? ""), job: Hub.find(s.job)?.key ?? "" })); if (!this.all.some(t => !t.job)) all.push(this.add(null, { active: false })); this.pick(all[active] ?? all[0]); this.rank(); setTimeout(() => this.warm(), 1500) },

    // --- the list ---
    row(tab) {
        const quiet = f => e => { e.stopPropagation(); f() }, row = make("div", { className: "tab", role: "tab", tabIndex: -1 }, make("img", { className: "face", alt: "", hidden: true }), icon("world", "face"), make("span"), btn("volume", "Mute this tab", quiet(() => this.mute(tab)), { cls: "q s" }), btn("x", "Close tab", quiet(() => this.askClose(tab)), { cls: "q x" }))
        row.onmousedown = e => { if (e.button === 0 && !e.target.closest("button")) { if ((e.ctrlKey || e.shiftKey) && !tab.pinned && !tab.job) this.alsoChoose(tab, e.shiftKey); else { this.choose(); this.pick(tab) } } if (e.button === 1) e.preventDefault() }; row.onauxclick = e => { if (e.button === 1) this.askClose(tab) }
        row.oncontextmenu = e => { e.preventDefault(); if (!this.chosen.has(tab)) this.choose(); this.menu(tab, e) }
        this.drags(row, e => !e.target.closest("button") && !tab.job && !e.ctrlKey && !e.shiftKey, r => this.dragOver(tab, r)); return row
    },
    /** A line that can be dragged. `over` hears which other line it is on, and which way it goes. */
    drags(row, may, over) {
        row.onpointerdown = e => {
            if (e.button || !may(e)) return; const x = e.clientX, y = e.clientY; let on = false, last = atTop() ? x : y
            const move = e => {
                if (!on && Math.hypot(e.clientX - x, e.clientY - y) < 12) return; if (!on) { on = row.moved = true; row.classList.add("drag") }
                const now = atTop() ? e.clientX : e.clientY, way = now - last, r = document.elementsFromPoint(e.clientX, e.clientY).map(n => n.closest?.(".tab, .group.own")).find(n => n && n !== row); last = now; if (r) over(r, way); row.setPointerCapture(e.pointerId) // again each time, a line that moves in the list loses it
            }
            const end = () => { row.classList.remove("drag"); removeEventListener("pointermove", move); removeEventListener("pointerup", end); removeEventListener("pointercancel", end); setTimeout(() => { row.moved = false }) }; addEventListener("pointermove", move); addEventListener("pointerup", end); addEventListener("pointercancel", end)
        }
    },
    order() {
        const pins = document.querySelector(".pins"), list = document.querySelector(".tabs"); if (!list) return
        const fill = (box, rows) => { rows.forEach((r, i) => { if (box.children[i] !== r) box.insertBefore(r, box.children[i] ?? null) }); while (box.children.length > rows.length) box.lastChild.remove() }
        this.groups = this.groups.filter(g => this.members(g.id).length); const mine = []; let last = ""
        for (const t of this.all) {
            const g = this.groupOf(t); t.row.classList.toggle("in", !!g); if (g) t.row.style.setProperty("--tint", TINTS[g.colour]); if (t.job || t.pinned || !this.here(t)) continue
            if (g && t.group !== last) mine.push(this.groupRow(g)); last = t.group; if (!this.folded(t)) mine.push(t.row)
        }
        const jobs = [...new Set(this.all.map(t => t.job).filter(Boolean))]; for (const k of this.heads.keys()) if (!jobs.includes(k)) this.heads.delete(k)
        fill(pins, this.all.filter(t => t.pinned).map(t => t.row)); fill(list, [...mine, ...jobs.flatMap(j => [this.head(j), ...this.all.filter(t => t.job === j).map(t => t.row)])]); Side.space()
    },
    heads: new Map(), head(job) { let h = this.heads.get(job); if (!h) this.heads.set(job, h = make("div")); return Agents.head(job, h) }, // above the tabs of an agent's job
    name(tab) {
        const r = tab.row, [img, glyph, text, sound, x] = r.children, { muted } = tab, t = tab.title
        if (text.textContent !== t) text.textContent = t; const pic = tab.icon || ""; if (pic && img.getAttribute("src") !== pic) img.src = pic; img.hidden = !pic; glyph.hidden = !!pic
        const i = ICONS[tab.capture === "camera" ? "camera" : tab.capture === "microphone" ? "microphone" : tab.capture ? "device-desktop" : tab.url.startsWith(OWN) && !tab.home ? "settings" : "world"]; if (glyph.textContent !== i) glyph.textContent = i; if (tab.capture) { img.hidden = true; glyph.hidden = false }
        sound.hidden = !(tab.sound || muted && !tab.job); sound.firstChild.textContent = ICONS[muted ? "volume-off" : "volume"]; x.hidden = Cfg.v.closeButtons === "none" || Cfg.v.closeButtons === "active" && tab !== this.active; r.classList.toggle("lazy", Cfg.v.closeButtons === "hover")
        r.classList.toggle("asleep", !!tab.asleep); r.classList.toggle("rests", tab.rests); r.ariaLabel = t; r.setAttribute("tooltiptext", t + (tab.asleep ? "\nNot loaded, to save memory" : tab.rests ? "\nPaused, to save power. Right click to keep this site awake." : ""))
        if (tab === this.active) document.title = t + (PRIVATE ? " – private" : "") + " – Trævl"
    },
    menu(i, where) {
        if (this.chosen.has(i) && this.chosen.size > 1) return this.menuOfMany(where); const t = i, act = f => () => { if (t.index >= 0) f(t) }, { muted } = t, pair = this.split?.includes(t), page = !t.home && !t.job; window.TabContextMenu.contextTab = t
        Menu.at([...Agents.menu(t), { name: "Reload", icon: "refresh", run: act(() => reload(t)) }, { name: "Duplicate", icon: "copy", run: act(() => this.copy(t)) }, { name: t.pinned ? "Unpin" : "Pin", icon: "pin", off: !!t.job, run: act(() => this.pin(t)) }, { name: muted ? "Turn sound on" : "Mute", icon: "volume-off", off: !!t.asleep, run: act(() => this.mute(t)) },
            page && { name: t.awake ? "Let this site sleep again" : "Never let this site sleep", icon: "bolt", run: act(() => this.keepAwake(t)) }, !t.job && (pair ? { name: "Show one page again", icon: "layout-columns", run: () => this.alone() } : { name: "Show next to the open page", icon: "layout-columns", off: t === this.active, run: act(() => this.beside(t)) }), null,
            ...(t.job || t.pinned ? [] : this.groupRows([t])), page && { name: "Move to a new window", icon: "external-link", off: this.all.length < 2, run: act(() => this.moveOut(t)) }, page && !t.pinned && this.spaceRow([t]), null,
            { name: "Close", icon: "x", keys: Keys.of("closeTab"), run: act(() => this.askClose(t)) }, { name: "Close more", rows: [{ name: "Other tabs", off: !this.others(t).length, run: act(() => this.closeAll(this.others(t), t)) }, { name: atTop() ? "Tabs to the right" : "Tabs below", off: !this.others(t, true).length, run: act(() => this.closeAll(this.others(t, true), t)) }] }, { name: "Open the closed tab again", icon: "arrow-back-up", keys: Keys.of("reopen"), off: !Session.closed.length, run: () => this.reopen() }].filter(x => x !== false), where, $("tabContextMenu"))
    },
    groupRows(list) {
        const fine = f => () => { const l = list.filter(t => t.index >= 0); if (l.length) f(l) }, there = this.groups.filter(g => this.members(g.id)[0]?.space === list[0].space && !list.every(t => t.group === g.id)), many = list.length > 1 ? ` ${list.length} tabs` : ""
        return [there.length ? { name: `Add${many} to a group`, tint: TINTS.accent, rows: [...there.map(g => ({ name: g.name || "Group", tint: TINTS[g.colour], run: fine(l => this.gather(l, g)) })), null, { name: "New group", icon: "plus", run: fine(l => this.gather(l)) }] } : { name: `Add${many} to a new group`, tint: TINTS.accent, run: fine(l => this.gather(l)) },
            list.some(t => t.group) && { name: "Take out of the group", icon: "minus", run: fine(l => this.leave(l)) }]
    },
    menuOfMany(where) { const l = this.all.filter(t => this.chosen.has(t)), n = l.length; window.TabContextMenu.contextTab = l[0]; Menu.at([...this.groupRows(l), this.spaceRow(l), null, { name: `Close ${n} tabs`, icon: "x", run: () => this.closeAll(l.filter(t => t.index >= 0)) }].filter(x => x !== false), where, $("tabContextMenu")) },
    copy(t) { const s = this.one(t); this.pick(this.add(null, { active: false, state: { ...s, pinned: false }, index: t.index + 1, space: t.space })) },
    show() { Bar.show() }, load() { Bar.load() },
}

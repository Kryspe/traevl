"use strict"
// What can be done with the open page: its right-click menu, search, size, errors, printing, saving, downloads, full screen.
const { ReaderMode } = ChromeUtils.importESModule("moz-src:///toolkit/components/reader/ReaderMode.sys.mjs"), { Downloads } = ChromeUtils.importESModule("resource://gre/modules/Downloads.sys.mjs"), { InlineSpellChecker } = ChromeUtils.importESModule("resource://gre/modules/InlineSpellChecker.sys.mjs")
const ClipboardHelper = Cc["@mozilla.org/widget/clipboardhelper;1"].getService(Ci.nsIClipboardHelper)
const size = n => n < 1e6 ? Math.ceil(n / 1e3) + " kB" : n < 1e9 ? (n / 1e6).toFixed(1) + " MB" : (n / 1e9).toFixed(2) + " GB"
const span = s => s < 60 ? Math.ceil(s) + " s" : s < 3600 ? Math.round(s / 60) + " min" : Math.floor(s / 3600) + " h " + Math.round(s % 3600 / 60) + " min"
const copy = text => { ClipboardHelper.copyString(text); toast("Copied") }
/** Copy, paste and the like, in whatever has the keyboard. */
const does = name => { const c = document.commandDispatcher.getControllerForCommand(name); if (c?.isCommandEnabled(name)) c.doCommand(name) }
const reload = (tab = Tabs.active, hard) => { tab.fault = null; if (tab.asleep) return Tabs.wake(tab); const b = tab.linkedBrowser; Tabs.show(); if (!b.browsingContext.currentWindowGlobal) return Tabs.go(tab.url, tab); b.reloadWithFlags(hard ? Ci.nsIWebNavigation.LOAD_FLAGS_BYPASS_PROXY | Ci.nsIWebNavigation.LOAD_FLAGS_BYPASS_CACHE : 0) }

window.openLinkIn = (url, where, p = {}) => {
    if (where === "current") return Tabs.go(url, Tabs.active, p.triggeringPrincipal)
    if (where === "window") return openWindow({ urls: [url], private: PRIVATE || p.private })
    if (where === "save") return saveLink(url)
    const back = p.inBackground ?? !!(p.triggeringPrincipal && !p.triggeringPrincipal.isSystemPrincipal) // links on pages open behind the open one, with Shift in front
    return Tabs.add(url, { active: where === "tabshifted" ? back : !back, opener: Tabs.active, principal: p.triggeringPrincipal, userContextId: p.userContextId || undefined })
}
window.openTrustedLinkIn = (url, where, p = {}) => openLinkIn(url, where, { ...p, triggeringPrincipal: p.triggeringPrincipal ?? SYSTEM }); window.openWebLinkIn = (url, where, p = {}) => openLinkIn(url, where, { ...p, triggeringPrincipal: p.triggeringPrincipal ?? Services.scriptSecurityManager.createNullPrincipal({}) })

Object.assign(window, { size, span, copy }) // for our own pages

// --- the right-click menu ---
window.PageMenu = {
    open({ context: c, selectionInfo: s, spellInfo, docLocation, frameID }, b, actor) {
        const tab = Tabs.of(b), text = (s?.fullText ?? s?.text ?? "").trim(), from = actor.manager.documentPrincipal, beside = o => ({ opener: tab, principal: from, ...o }), rows = [], at = { screenX: c.screenXDevPx / devicePixelRatio, screenY: c.screenYDevPx / devicePixelRatio }
        const spell = InlineSpellChecker.prototype; let speller = null
        if (spellInfo) { speller = new InlineSpellChecker(); speller.initFromRemote(spellInfo, actor.manager) }
        if (speller?.overMisspelling) { const w = spellInfo.spellSuggestions ?? []; rows.push(...(w.length ? w.slice(0, 5).map(x => ({ name: x, run: () => speller.replaceMisspelling(x) })) : [{ name: "No better word found", off: true }]), { name: "Add to the dictionary", icon: "book", run: () => speller.addToDictionary() }, null) }
        const link = c.onLink && !c.onMailtoLink && !c.onTelLink ? c.linkURL : "", media = c.mediaURL
        if (c.onMailtoLink || c.onTelLink) rows.push({ name: "Copy " + (c.onTelLink ? "number" : "address"), icon: "copy", run: () => copy(decodeURIComponent(c.linkURL.replace(/^\w+:|\?.*/g, ""))) }, null)
        if (link) rows.push({ name: "Open link in new tab", icon: "plus", run: () => Tabs.add(link, beside({ active: false })) }, !tab?.job && { name: "Open link next to this page", icon: "layout-columns", run: () => Tabs.beside(Tabs.add(link, beside({ active: false }))) }, { name: "Open link in new window", icon: "external-link", run: () => openWindow({ urls: [link] }) }, !PRIVATE && { name: "Open link in private window", icon: "eye-off", run: () => openWindow({ urls: [link], private: true }) },
            { name: "Copy link", icon: "copy", run: () => copy(link) }, { name: "Save link as…", icon: "download", run: () => saveLink(link, b, actor) }, null)
        if (c.onImage && media) rows.push({ name: "Open image in new tab", icon: "external-link", run: () => Tabs.add(media, beside()) }, { name: "Copy image", icon: "copy", run: () => { b.focus(); does("cmd_copyImage") } }, { name: "Save image", icon: "download", run: () => saveLink(media, b, actor, "", true) }, null)
        if ((c.onVideo || c.onAudio) && media) { const say = (cmd, data) => actor.sendAsyncMessage("ContextMenu:MediaCommand", { command: cmd, data, targetIdentifier: c.targetIdentifier }); rows.push(c.onVideo && { name: "Picture in picture", icon: "external-link", run: () => say("pictureinpicture") }, { name: "Copy address of the " + (c.onVideo ? "video" : "sound"), icon: "copy", run: () => copy(media) }, /^https?:/.test(media) && { name: "Save as…", icon: "download", run: () => saveLink(media, b, actor) }, null) }
        const word = PREF => cut(text.replace(/\s+/g, " "), 19)
        if (text) rows.push({ name: "Copy", icon: "copy", keys: "Ctrl+C", run: () => { b.focus(); does("cmd_copy") } }, { name: `Search for “${word()}”`, icon: "search", run: () => Tabs.add(toUrl("? " + text.slice(0, 2000)), { opener: tab }) }, window.Ask && { name: "Ask AI about this", icon: "sparkles", run: () => Ask.about(text) }, null)
        if (c.onEditable || c.onTextInput) rows.push({ name: "Undo", icon: "arrow-back-up", keys: "Ctrl+Z", run: () => { b.focus(); does("cmd_undo") } }, { name: "Cut", keys: "Ctrl+X", off: !text, run: () => { b.focus(); does("cmd_cut") } }, { name: "Paste", icon: "clipboard", keys: "Ctrl+V", run: () => { b.focus(); does("cmd_paste") } }, { name: "Select all", keys: "Ctrl+A", run: () => { b.focus(); does("cmd_selectAll") } },
            spellInfo?.canSpellCheck && { name: spellInfo.enableRealTimeSpell ? "Don't check the spelling here" : "Check the spelling here", icon: "book", run: () => speller.toggleEnabled() }, spellInfo?.enableRealTimeSpell && spellInfo.dictionaryList?.length > 1 && { name: "Language", icon: "book", rows: spellInfo.dictionaryList.map(d => ({ name: d.displayName ?? d.localeCode ?? d, icon: spellInfo.currentDictionaries?.includes(d.localeCode ?? d) ? "check" : "", run: () => speller.selectDictionaries([d.localeCode ?? d]) })) }, null, window.Logins && { name: "Fill in a login", icon: "key", run: () => Logins.open() }, null)
        if (!link && !text && !media && !c.onEditable && !c.onTextInput && tab) rows.push(Keys.entry("back", "arrow-left", !b.canGoBack), Keys.entry("forward", "arrow-right", !b.canGoForward), Keys.entry("reload", "refresh"), Keys.entry("bookmark", "star"), Keys.entry("save", "download"), Keys.entry("print", "printer"), null, Keys.entry("source", "code"))
        if (c.inFrame && c.frameBrowsingContextID !== b.browsingContext.id && /^https?:/.test(docLocation)) rows.push({ name: "Open this frame in new tab", icon: "external-link", run: () => Tabs.add(docLocation, beside()) })
        rows.push({ name: "Inspect", icon: "code", run: () => Dev.inspect(tab, c.targetIdentifier, actor) })
        const menu = $("contentAreaContextMenu"); menu.hidePopup(); Menu.fill(menu, rows.filter(r => r !== false && r !== undefined))
        // what extensions add to it
        const all = { menu, tab, pageUrl: b.currentURI.spec, timeStamp: c.timeStamp, isContentSelected: !!text, isTextSelected: !!text, selectionText: text.slice(0, 16384), onLink: !!c.onLink, linkText: c.linkTextStr, linkUrl: c.linkURL, onImage: c.onImage, onCanvas: c.onCanvas, onVideo: c.onVideo, onAudio: c.onAudio, srcUrl: c.originalMediaURL ?? media, onEditable: c.onEditable || c.onTextInput, onPassword: c.onPassword, onSpellcheck: c.onSpellcheck, inFrame: c.inFrame, frameUrl: c.inFrame ? docLocation : undefined, frameId: frameID, targetIdentifier: c.targetIdentifier, webExtBrowserType: b.getAttribute("webextension-view-type"), webExtContextData: c.webExtContextData, bookmarkId: undefined, onBookmark: false }
        all.wrappedJSObject = all; if (tab) Services.obs.notifyObservers(all, "on-build-contextmenu")
        menu.addEventListener("popuphidden", e => { if (e.target === menu) { actor.hiding(); speller?.uninit() } }, { once: true }); menu.openPopupAtScreen(at.screenX, at.screenY, true)
    },
}
/** Saves what an address holds. The engine asks where to, unless `quiet`. */
function saveLink(url, b = Tabs.active.linkedBrowser, actor = b.browsingContext.currentWindowGlobal, name = "", quiet = false) {
    const g = actor?.manager ?? actor, from = g?.documentPrincipal ?? b.contentPrincipal
    try { urlSecurityCheck(url, from) } catch { return toast("This page may not save that") }
    const R = Components.Constructor("@mozilla.org/referrer-info;1", "nsIReferrerInfo", "init")
    saveURL(url, null, name || null, null, true, quiet && !Cfg.v.askWhere, g?.documentURI && /^https?/.test(g.documentURI.spec) ? new R(Ci.nsIReferrerInfo.STRICT_ORIGIN_WHEN_CROSS_ORIGIN ?? 0, true, g.documentURI) : null, g?.cookieJarSettings ?? null, null, PRIVATE, from)
}

// --- search on the page ---
const Find = window.Find = {
    get open() { return !$("find").hidden }, count: "",
    start() {
        if (Tabs.active.home) return; const f = $("find"), b = Tabs.active.linkedBrowser
        if (!f.children.length) f.append(make("input", { id: "findText", placeholder: "Find on this page", ariaLabel: "Find on this page" }), make("span", { id: "findCount", role: "status" }), btn("arrow-up", "The one before", () => this.next(true)), btn("chevron-down", "The next one", () => this.next()), lineCase(), make("span", { style: "flex:1" }), btn("x", "Close", () => this.close(true)))
        const box = $("findText"); f.hidden = false; box.oninput = () => this.look(); box.onkeydown = e => { if (e.key === "Enter") this.next(e.shiftKey); else if (e.key === "Escape") this.close(true); else return; e.preventDefault(); e.stopPropagation() }
        if (this.at !== b) { this.at?.finder?.removeResultListener?.(this); this.at = b; b.finder.addResultListener(this) }
        b.finder.getInitialSelection(); box.focus(); box.select(); if (box.value) this.look()
    },
    look() { const t = $("findText").value, f = this.at.finder; if (this.pdf("find")) { if (!t) $("findCount").textContent = ""; return } f.caseSensitive = this.exact; if (!t) { f.removeSelection(); f.highlight(false, "", false); $("findCount").textContent = ""; return } f.fastFind(t, false, true); f.highlight(true, t, false) },
    next(back) { if (!this.open) return this.start(); const t = $("findText").value; if (t && !this.pdf("findagain", back)) this.at.finder.findAgain(t, !!back, false, true) },
    onFindResult(r) { if (!this.open) return; if (r.result === Ci.nsITypeAheadFind.FIND_NOTFOUND) $("findCount").textContent = "Not found"; else this.at.finder.requestMatchesCount($("findText").value, { linksOnly: false }) },
    onMatchesCountResult(r) { if (this.open) $("findCount").textContent = r.total ? r.total < 0 ? "many" : `${r.current || 1} of ${r.total}` : $("findCount").textContent },
    onCurrentSelection(text, initial) { if (initial && text && this.open && !text.includes("\n")) { $("findText").value = text.slice(0, 200); $("findText").select(); this.look() } }, onHighlightFinished() {}, onIntegrityResult() {},
    close(back) { if (!this.open) return; $("find").hidden = true; try { this.pdf("findbarclose"); this.at.finder.highlight(false, "", false); this.at.finder.enableSelection(); this.at.finder.removeSelection(); this.at.finder.removeResultListener(this) } catch {} this.at = null; if (back) Tabs.active.linkedBrowser.focus() },
    exact: false,
    /** PDFs are searched by their viewer. It listens to a find bar like Firefox's, so it gets something that talks like one. */
    bar: new class extends EventTarget { _findField = { select() {}, focus() {} }; get browser() { return Tabs.active.linkedBrowser } get hidden() { return !Find.open } open() { Find.start() } onMatchesCountResult(r) { Find.onMatchesCountResult(r) } updateControlState(s) { if (s === Ci.nsITypeAheadFind.FIND_NOTFOUND) $("findCount").textContent = "Not found" } },
    pdf(type, back) { if (!Tabs.active.linkedBrowser.contentPrincipal.spec?.startsWith("resource://pdf.js")) return false; this.bar.dispatchEvent(new CustomEvent(type, { cancelable: true, detail: { query: $("findText")?.value ?? "", caseSensitive: this.exact, entireWord: false, highlightAll: true, findPrevious: !!back, matchDiacritics: false } })); return true },
}
const lineCase = () => { const b = btn("", "Tell capitals from small letters", () => { Find.exact = !Find.exact; b.classList.toggle("on", Find.exact); Find.look() }, { text: "Aa", cls: "q" }); return b }

// --- how large the pages of a site are ---
const Zoom = window.Zoom = {
    steps: [30, 50, 67, 80, 90, 100, 110, 125, 150, 175, 200, 250, 300, 400], here: {},
    of(tab) { const h = hostOf(tab.url), v = this.here[h] ?? Cfg.v.zooms[h]; return h && Number.isFinite(v) ? v : tab.own ? 100 : Cfg.v.zoom },
    apply(tab) { if (tab.asleep) return; const z = this.of(tab) / 100, b = tab.linkedBrowser; if (Math.abs(b.fullZoom - z) > 0.001) b.fullZoom = z },
    by(d, tab = Tabs.active) {
        const h = hostOf(tab.url), now = this.of(tab); if (!h) return; const n = d === 0 ? Cfg.v.zoom : d > 0 ? this.steps.find(s => s > now) ?? 400 : this.steps.filter(s => s < now).pop() ?? 30
        if (PRIVATE || !Cfg.v.remember) this.here[h] = n; else { const { [h]: _, ...rest } = Cfg.v.zooms; Cfg.set("zooms", n === Cfg.v.zoom ? rest : { ...rest, [h]: n }) } // which sites were visited isn't written down in a private window
        for (const t of Tabs.all) if (!t.asleep && hostOf(t.url) === h) this.apply(t); Bar.show()
    },
}

// --- when a page doesn't come: plain words over the engine's own error page ---
const Fault = window.Fault = {
    read(b) { const u = b.documentURI?.spec ?? "", q = new URLSearchParams(u.split("?")[1] ?? ""); return /^about:(neterror|certerror|httpsonlyerror|blocked)/.test(u) ? { kind: u.match(/^about:(\w+)/)[1], code: q.get("e") ?? "", url: q.get("u") ?? b.currentURI.spec, why: q.get("d") ?? "" } : null },
    says({ kind, code, crash }, host) {
        if (crash) return ["This page crashed", "Loading it again usually helps. The other tabs are fine."]
        if (kind === "httpsonlyerror") return [`${host} has no safe version`, "Everyone on the way could read and change what you see and send there."]
        if (kind === "blocked") return [`${host} is dangerous`, "It is on a list of sites that steal passwords or spread harmful programs."]
        if (kind === "certerror" || code === "nssBadCert") return [`${host} can't prove who it is`, "Somebody may be pretending to be this site, or its owner forgot to renew the certificate. Don't enter anything there."]
        return { netOffline: ["You are offline", "This computer isn't connected to any network."], dnsNotFound: [`${host} can't be found`, "No site has that name, or your network can't look it up right now."], connectionFailure: [`${host} refused the connection`, "The computer is there, but nothing answers at this address. The site may be down."], netTimeout: [`${host} didn't answer in time`, "The site may be down or overloaded, or something on the way holds it back."], netReset: [`${host} hung up`, "The connection ended before the page came."], netInterrupt: [`${host} hung up`, "The connection ended before the page came."],
            proxyConnectFailure: ["The proxy doesn't answer", "Your system sends everything through a proxy, and that one can't be reached."], proxyResolveFailure: ["The proxy doesn't answer", "Your system sends everything through a proxy, and that one can't be found."], redirectLoop: ["This page goes round in circles", "It keeps sending the browser on. Deleting the cookies of this site often helps."], fileNotFound: ["There is no such file", "It was moved, renamed or deleted."], fileAccessDenied: ["This can't be opened", "You aren't allowed to read this file."], deniedPortAccess: ["This can't be opened", "This address uses a port that isn't for websites."],
            notCached: ["This form would be sent again", "The page was the answer to something you sent. Loading it again sends that once more, so careful with orders and payments."], nssFailure2: [`No safe connection to ${host}`, "The site and the browser couldn't agree on how to encrypt it. Its owner has to repair that."], unknownProtocolFound: ["No program for this link", "Nothing on this computer opens such addresses."], malformedURI: ["This isn't an address", "Look for a typing mistake."], corruptedContentErrorv2: [`${host} broke off in the middle`, "Its answer made no sense to the browser."], serverError: [`${host} has a problem`, "It answered with an error and nothing else. That can only be repaired there."], contentEncodingError: [`${host} broke off in the middle`, "Its answer made no sense to the browser."], unsafeContentType: ["This can't be opened", "The kind of file isn't safe to show."] }[code] ?? ["This page couldn't be loaded", ""]
    },
    draw() {
        const tab = Tabs.active, f = tab.fault, old = $("fault"); if (old?.fault === f && f) { old.querySelector(".main").disabled = tab.busy; return } old?.remove(); if (!f) return
        const url = f.url || tab.url, host = hostOf(url) || "This page", [title, text] = this.says(f, host), found = make("p", { className: "found", role: "status" }), cert = f.kind === "certerror" || f.code === "nssBadCert", b = tab.linkedBrowser
        const again = btn("refresh", "", () => { tab.fault = null; $("fault")?.remove(); f.crash ? Tabs.wake(Object.assign(tab, {}), true) || revive(tab) : reload(tab) }, { text: f.code === "notCached" ? "Send it again" : "Try again", cls: "main" })
        const card = make("div", { id: "fault" }, make("div", {}, icon(cert || f.kind === "blocked" ? "alert-triangle" : "world"), make("h1", {}, title), text && make("p", {}, text), found, make("div", { className: "do" }, again,
            !cert && !f.crash && /^https?:/.test(url) && f.code !== "notCached" && btn("", "", async (e, k) => { k.disabled = true; found.textContent = "Checking…"; found.textContent = await this.check(url); k.disabled = false }, { text: "Check the connection" }), b.canGoBack && btn("", "", () => { tab.fault = null; b.goBack() }, { text: "Go back" }),
            cert && btn("", "", () => this.accept(tab, url), { text: "Open it anyway", cls: "bad" }), f.kind === "httpsonlyerror" && btn("", "", () => { const p = Services.scriptSecurityManager.createContentPrincipal(Services.io.newURI(url.replace(/^https:/, "http:")), b.contentPrincipal.originAttributes); Services.perms.addFromPrincipal(p, "https-only-load-insecure", Ci.nsIHttpsOnlyModePermission.LOAD_INSECURE_ALLOW_SESSION, Ci.nsIPermissionManager.EXPIRE_SESSION); Tabs.go(url.replace(/^https:/, "http:"), tab) }, { text: "Open it anyway", cls: "bad" })), make("small", {}, [f.code, f.why && cut(f.why, 200)].filter(Boolean).join(" · "))))
        card.fault = f; $("pages").append(card)
    },
    /** Is it the network, the name or the site? Asks only the system's name server and the site itself. */
    async check(url) {
        const u = new URL(url), host = u.hostname, ask = name => new Promise(ok => { try { Services.dns.asyncResolve(name, Ci.nsIDNSService.RESOLVE_TYPE_DEFAULT, Ci.nsIDNSService.RESOLVE_BYPASS_CACHE, null, { onLookupComplete: (r, rec, status) => ok(Components.isSuccessCode(status)) }, Services.tm.mainThread, {}) } catch { ok(false) } })
        const N = Cc["@mozilla.org/network/network-link-service;1"].getService(Ci.nsINetworkLinkService); if (N.linkStatusKnown && !N.isLinkUp) return "Your computer has no way to the internet. Look at the Wi-Fi, the cable or the VPN."
        if (!await ask(host)) return await ask("mozilla.org") || await ask("wikipedia.org") ? `Your connection is fine. There is no site called ${host}.` : "You are connected, but the network can't look up any names. Restart the router, or the VPN if you use one."
        try { await fetch(url, { method: "HEAD", mode: "no-cors", credentials: "omit", cache: "no-store", signal: AbortSignal.timeout(8000) }); return `${host} answers now. Try again.` } catch (e) { return `Your connection is fine. ${host} ${e.name === "TimeoutError" ? "doesn't answer" : "is there and refuses"}.` }
    },
    async accept(tab, url) {
        const b = tab.linkedBrowser, u = Services.io.newURI(url), info = b.securityUI?.secInfo ?? b.browsingContext.currentWindowGlobal?.securityInfo, cert = info?.serverCert; if (!cert) return toast("The site sent no certificate")
        const r = await Dialogs.card({ browser: b, title: "Open it without proof?", text: `Only if you know why ${honestHost(u)} can't prove who it is, for example because it is your own server. It counts until you close the browser.`, buttons: ["Open it", "Cancel"], focus: 1 }); if (r.button) return
        Cc["@mozilla.org/security/certoverride;1"].getService(Ci.nsICertOverrideService).rememberValidityOverride(u.asciiHost, u.port, b.contentPrincipal.originAttributes, cert, true); tab.fault = null; reload(tab)
    },
}
/** After a crash the tab gets a new process and the same page. */
const revive = tab => { const s = Tabs.one(tab), on = tab === Tabs.active; Tabs.drop(tab); Tabs.rest(tab, s); Tabs.wake(tab); if (on) { Tabs.shown = null; Tabs.lay(); Tabs.show() } }

// --- printing, saving, reading ---
const fileOf = t => (t.title || "page").replace(/[/\\:*?"<>|\x00-\x1f]+/g, " ").trim().slice(0, 80) || "page"
async function printPdf(tab = Tabs.active) {
    if (tab.home || tab.asleep) return; const S = Cc["@mozilla.org/gfx/printsettings-service;1"].getService(Ci.nsIPrintSettingsService).createNewPrintSettings(), d = new Date(), two = n => String(n).padStart(2, "0")
    const path = PathUtils.join(await Downloads.getPreferredDownloadsDirectory(), `${fileOf(tab)} ${d.getFullYear()}-${two(d.getMonth() + 1)}-${two(d.getDate())} ${two(d.getHours())}-${two(d.getMinutes())}-${two(d.getSeconds())}.pdf`)
    Object.assign(S, { isInitializedFromPrinter: true, isInitializedFromPrefs: true, printerName: "", outputDestination: Ci.nsIPrintSettings.kOutputDestinationFile, outputFormat: Ci.nsIPrintSettings.kOutputFormatPDF, toFileName: path, printSilent: true, printBGColors: true, printBGImages: true, headerStrLeft: "", headerStrCenter: "", headerStrRight: "", footerStrLeft: "", footerStrCenter: "", footerStrRight: "", paperWidth: 8.27, paperHeight: 11.69, paperSizeUnit: Ci.nsIPrintSettings.kPaperSizeInches })
    try { await tab.linkedBrowser.browsingContext.print(S); toast("Saved as PDF", "Open", () => showFile(path)) } catch (e) { Cu.reportError(e); toast("The page couldn't be saved as PDF") }
    return path
}
const printPaper = (tab = Tabs.active) => { if (!tab.home) PrintUtils.startPrintWindow(tab.linkedBrowser.browsingContext, {}) }
const read = window.read = (tab = Tabs.active) => { if (tab.home || tab.asleep) return; const a = tab.linkedBrowser.browsingContext.currentWindowGlobal?.getActor("AboutReader"), url = tab.url; url.startsWith("about:reader") ? a.sendAsyncMessage("Reader:LeaveReaderMode", {}) : /^(https?|file):/.test(url) ? a.sendAsyncMessage("Reader:EnterReaderMode", {}) : null }
const source = (tab = Tabs.active) => { if (/^(https?|file):/.test(tab.url)) Tabs.add("view-source:" + tab.url, { opener: tab }) }
const fileAt = path => { const f = Cc["@mozilla.org/file/local;1"].createInstance(Ci.nsIFile); f.initWithPath(path); return f }
const showFile = window.showFile = async (path, folder) => { const f = fileAt(path); if (!f.exists()) return toast("The file isn't there any more"); try { folder ? f.reveal() : f.launch() } catch { toast("No program opens it") } }
function blockedPopups(tab) {
    const p = tab.linkedBrowser.popupAndRedirectBlocker, n = p.getBlockedPopupCount(); if (!n || tab.told === tab.loads) return; tab.told = tab.loads
    Asks.show({ browser: tab.linkedBrowser, key: "popups", icon: "external-link", text: n === 1 ? "A pop-up window was blocked" : n + " pop-up windows were blocked", buttons: [{ name: "Open", main: true, run: () => p.unblockAllPopups() }, { name: "Always allow here", run: () => { Services.perms.addFromPrincipal(tab.linkedBrowser.contentPrincipal, "popup", Ci.nsIPermissionManager.ALLOW_ACTION); p.unblockAllPopups() } }, { name: "Close" }] })
}

// --- full screen of a video, asked for by the page. The engine's helper calls these. ---
window.FullScreen = {
    next(actor, cached) { // the frame that has to go full screen next, from the inside out, as in Firefox
        if (cached) for (let n = actor.nextMsgRecipient; n; n = n[0].nextMsgRecipient) if (!n[0].hasBeenDestroyed() && n[0].windowContext && !n[0].windowContext.isInBFCache) return n
        if (actor.hasBeenDestroyed()) return [null, null]; let child = actor.browsingContext, up = child.parent
        while (up && child.currentWindowGlobal && up.currentWindowGlobal && child.currentWindowGlobal.osPid === up.currentWindowGlobal.osPid) { child = up; up = child.parent }
        if (up?.currentWindowGlobal) return actor.nextMsgRecipient = [up.currentWindowGlobal.getActor("DOMFullscreen"), child]
        const t = actor.requestOrigin; return !t || t.hasBeenDestroyed() || t.windowContext?.isInBFCache ? [null, null] : [t, null]
    },
    enterDomFullscreen(b, actor) {
        if (!document.fullscreenElement) { actor.requestOrigin = null; return } const [to, inner] = this.next(actor), stop = () => setTimeout(() => document.exitFullscreen().catch(() => {}), 0)
        if (!to) return stop(); to.waitingForChildEnterFullscreen = true; to.sendAsyncMessage("DOMFullscreen:Entered", { remoteFrameBC: inner }); if (inner) return
        if (!b || Tabs.active.linkedBrowser !== b) return stop(); Find.close(); document.documentElement.classList.add("bare"); document.documentElement.setAttribute("inDOMFullscreen", "true"); toast("Esc leaves full screen")
    },
    cleanupDomFullscreen(actor) { const [to, inner] = this.next(actor, true); if (to) { to.waitingForChildExitFullscreen = true; to.sendAsyncMessage("DOMFullscreen:CleanUp", { remoteFrameBC: inner }); if (inner) return true } document.documentElement.classList.remove("bare"); document.documentElement.removeAttribute("inDOMFullscreen"); return !!to },
    exitDomFullScreen() { if (document.fullscreenElement) document.exitFullscreen() }, showNavToolbox() {}, hideNavToolbox() {}, toggle() {},
}
window.PointerlockFsWarning = { showFullScreen() {}, showPointerLock() {}, close() {} }

// --- pages that open a new tab or window ---
const W = Ci.nsIBrowserDOMWindow, openFor = (uri, info, where, principal, from) =>
    {
    if (where === W.OPEN_PRINT_BROWSER) return PrintUtils.handleStaticCloneCreatedForPrint(info); const by = Tabs.of(from), more = { opener: by ?? Tabs.active, openWindowInfo: info, principal, userContextId: info?.originAttributes?.userContextId || undefined, remoteType: info?.isRemote ? E10SUtils.DEFAULT_REMOTE_TYPE : undefined }
    return (by?.job ? Hub.opened(by, uri?.spec, more) : Tabs.add(uri?.spec, { active: where !== W.OPEN_NEWTAB_BACKGROUND, ...more }))?.linkedBrowser // a page of an agent opens its tabs behind the user too
}
const doors = {
    QueryInterface: ChromeUtils.generateQI(["nsIBrowserDOMWindow"]),
    createContentWindow: (uri, info, where, flags, principal) => openFor(null, info, where, principal, info?.parent?.top.embedderElement)?.browsingContext, createContentWindowInFrame: (uri, p, where) => openFor(null, p.openWindowInfo, where, p.triggeringPrincipal, p.openerBrowser),
    openURI: (uri, info, where, flags, principal) => where === W.OPEN_CURRENTWINDOW ? (Tabs.go(uri.spec, Tabs.active, principal), Tabs.active.linkedBrowser.browsingContext) : openFor(uri, info, where, principal)?.browsingContext, openURIInFrame: (uri, p, where) => openFor(uri, p.openWindowInfo, where, p.triggeringPrincipal, p.openerBrowser),
    canClose: () => true, get tabCount() { return Tabs.all.length },
}

// --- developer tools: Firefox's own, in their window ---
window.gFissionBrowser = Services.appinfo.fissionAutostart // asked for by their window
const Dev = window.Dev = {
    get all() { return ChromeUtils.importESModule("resource://devtools/shared/loader/Loader.sys.mjs").require("devtools/client/framework/devtools").gDevTools },
    async open(run) { try { await run(this.all) } catch (e) { Cu.reportError(e); toast("The developer tools didn't open") } },
    toggle(tab = Tabs.active) { return this.open(d => d.getToolboxForTab(tab) ? d.closeToolboxForTab(tab) : d.showToolboxForTab(tab, { hostType: "window" })) },
    inspect(tab, node) { return this.open(d => d.inspectNode(tab, node)) },
}

// --- downloads: one list for all windows, a line in the toolbar while something comes ---
const Loads = window.Loads = {
    all: [], rate: new Map(),
    async start() { this.list = await Downloads.getList(PRIVATE ? Downloads.PRIVATE : Downloads.PUBLIC); await this.list.addView(this); addEventListener("unload", () => { this.list.removeView(this); clearInterval(this.time) }); this.ready = true },
    onDownloadAdded(d) { this.all.unshift(d); if (this.ready && !d.stopped) { d.fresh = true; toast("Downloading " + this.name(d), "Show", () => openPage("downloads")) } this.change() },
    onDownloadChanged(d) { if (d.stopped && d.fresh) { d.fresh = false; if (d.succeeded) toast(this.name(d) + " downloaded", "Open", () => showFile(d.target.path)); else if (d.error) toast(this.name(d) + " couldn't be downloaded", "Show", () => openPage("downloads")) } else if (!d.stopped) d.fresh = true; this.change() },
    onDownloadRemoved(d) { this.all = this.all.filter(x => x !== d); this.change() },
    name: d => PathUtils.filename(d.target.path), running() { return this.all.filter(d => !d.stopped) },
    change() { if (this.running().length) this.time ??= setInterval(() => this.measure(), 1000); else { clearInterval(this.time); this.time = null; this.rate.clear() } this.measure() },
    /** Steady enough to read: seven tenths of what it was, three of what it is. */
    measure() {
        const on = this.running(), at = Date.now(); let got = 0, total = 0, speed = 0
        for (const d of on) { const was = this.rate.get(d); let r = was; if (!was || at - was.at >= 900) { const now = was ? (d.currentBytes - was.got) / ((at - was.at) / 1000) : 0; r = { got: d.currentBytes, at, speed: was?.speed ? was.speed * 0.7 + now * 0.3 : now }; this.rate.set(d, r) } got += d.currentBytes; total += d.totalBytes; speed += r.speed }
        const known = on.length > 0 && on.every(d => d.hasProgress && d.totalBytes > 0); this.now = on.length ? { share: known ? got / total : 0, amount: known ? Math.floor(got / total * 100) + " %" : size(got), speed: speed ? size(speed) + "/s" : "", left: known && speed ? span((total - got) / speed) : "", what: `${on.length === 1 ? this.name(on[0]) : on.length + " downloads"}: ${size(got)}${known ? " of " + size(total) : ""}` } : null
        Bar.loads(); this.watch?.()
    },
}

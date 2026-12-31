// What exists once for all windows: the engine's helpers inside pages, and the places where the engine asks the user something.
// The parts inside pages are Firefox's own files. The other end, here, is ours, because it draws in our window (ui.js).
import "resource://gre/modules/ActorManagerParent.sys.mjs"
import { Cfg } from "chrome://traevl/content/cfg.sys.mjs"
import { start as startScripts } from "chrome://traevl/content/scripts.sys.mjs"
import { start as startBlocker } from "chrome://traevl/content/blocker.sys.mjs"
import { AsyncShutdown } from "resource://gre/modules/AsyncShutdown.sys.mjs"
import { LinkHandlerParent as IconsParent } from "resource://traevl-fox/actors/LinkHandlerParent.sys.mjs"
const lazy = {}
ChromeUtils.defineESModuleGetters(lazy, { SessionWrite: "chrome://traevl/content/session.sys.mjs", ExtensionData: "resource://gre/modules/Extension.sys.mjs", WebAuthnPromptHelper: "moz-src:///toolkit/modules/WebAuthnPromptHelper.sys.mjs", PlacesUtils: "resource://gre/modules/PlacesUtils.sys.mjs", PrivateBrowsingUtils: "resource://gre/modules/PrivateBrowsingUtils.sys.mjs" })
// The engine looks for texts only in its own files. Ours hold the browser's name, and without it every text that uses it is missing.
L10nRegistry.getInstance().registerSources([new L10nFileSource("traevl", "app", ["en-US"], "resource:///localization/{locale}/"), new L10nFileSource("firefox", "app", ["en-US"], "resource://traevl-fox/localization/{locale}/")])
const OURS = "chrome://traevl/content/parts.sys.mjs", FOX = "resource://traevl-fox/actors/"
const browserOf = actor => actor.browsingContext?.top?.embedderElement, windowOf = actor => browserOf(actor)?.documentGlobal
export const siteOf = principal => { try { return principal.isAddonOrExpandedAddonPrincipal ? principal.addonPolicy.name : principal.hostPort || principal.spec } catch { return "This page" } }

export class ContextMenuParent extends JSWindowActorParent {
    receiveMessage({ data }) { const b = browserOf(this); if (b && !b.hasAttribute("disablecontextmenu")) windowOf(this).PageMenu?.open(data, b, this) }
    hiding() { try { this.sendAsyncMessage("ContextMenu:Hiding", {}) } catch {} } // the page may be gone by then
}
/** The icons of sites. Firefox's own code puts them together from what the page's process has decoded, keeps them for the history, and calls gBrowser.setIcon. */
export class LinkHandlerParent extends IconsParent {
    receiveMessage(m) {
        const b = browserOf(this); if (m.name !== "Link:SetIcon" || !b || !windowOf(this).Tabs?.of(b)) return
        super.receiveMessage(lazy.PrivateBrowsingUtils.isBrowserPrivate(b) ? { name: m.name, data: { ...m.data, canStoreIcon: false } } : m)
    }
    clearPendingIcon() {} // we show no sign for an icon that is on its way
}
export class PromptParent extends JSWindowActorParent {
    async receiveMessage({ name, data }) {
        if (name !== "Prompt:Open" || !this.windowContext.isActiveInTab) return undefined
        const b = browserOf(this), w = b?.documentGlobal; if (!w?.Dialogs) throw new Error("no window for this question"); const auto = w.Hub.dialog(w.Tabs.of(b), data); if (auto) return auto
        b.enterModalState(); this.closing = Promise.withResolvers()
        try { return await Promise.race([w.Dialogs.open(b, data, this.closing.promise), this.closing.promise.then(() => ({ ...data, ok: false, promptAborted: true }))]) } finally { this.closing = null; b.maybeLeaveModalState?.() }
    }
    didDestroy() { this.closing?.resolve() }
}
/** Sign-in forms, see fields.sys.mjs. */
export class TraevlLoginsParent extends JSWindowActorParent {
    receiveMessage({ name, data }) { const b = browserOf(this); if (b && this.windowContext.isActiveInTab) windowOf(this)?.Logins?.hear(b, this, name, data) }
}
export class FormValidationParent extends JSWindowActorParent {
    receiveMessage({ name, data }) { const w = windowOf(this); name === "FormValidation:ShowPopup" && browserOf(this) === w.Tabs.active.linkedBrowser ? w.tellAt(data.message, data.screenRect, data.position) : w?.tellAt("") }
}
export class PointerLockParent extends JSWindowActorParent {
    receiveMessage({ name }) { if (name === "PointerLock:Entered") windowOf(this)?.toast(siteOf(this.manager.documentPrincipal) + " has the mouse. Esc gives it back.") }
}
export class EncryptedMediaParent extends JSWindowActorParent {
    receiveMessage({ data }) {
        const b = browserOf(this), w = windowOf(this); let status; try { ({ status } = JSON.parse(data)) } catch { return }
        if (status === "api-disabled" || status === "cdm-disabled") w.Asks.show({ browser: b, key: "eme", icon: "lock", text: "This site wants to play protected video. For that the browser downloads Widevine from Google.", buttons: [{ name: "Turn it on", main: true, run: () => { w.Cfg.set("protectedVideo", true); Services.prefs.setBoolPref("media.gmp-widevinecdm.enabled", true); b.reload() } }, { name: "Not now" }] })
        else if (status === "cdm-not-installed") w.toast("Getting Widevine for protected video. Load the page again in a moment.")
        else if (status === "cdm-not-supported") w.toast("This protected video can't be played here.")
    }
}
export class AboutReaderParent extends JSWindowActorParent {
    static articles = new Map()
    async receiveMessage({ name, data }) {
        const b = browserOf(this), tab = windowOf(this)?.Tabs?.of(b)
        if (name === "Reader:EnterReaderMode") { AboutReaderParent.articles.set(data.url, data); if (AboutReaderParent.articles.size > 5) AboutReaderParent.articles.delete(AboutReaderParent.articles.keys().next().value) }
        else if (name === "Reader:GetCachedArticle") { const a = AboutReaderParent.articles.get(data.url); AboutReaderParent.articles.delete(data.url); return a ?? null }
        else if (name === "Reader:FaviconRequest") return null
        else if (name === "Reader:UpdateReaderButton" && tab && data && "isArticle" in data) { tab.article = data.isArticle; windowOf(this).Tabs.show() }
        else if (name === "Reader:LeaveReaderMode") windowOf(this)?.read(tab)
        return undefined
    }
}

/** Camera, microphone and screen. Allowed once for the page, or kept for the site. The screen is never kept. */
export class WebRTCParent extends JSWindowActorParent {
    answer(r, devices) { try { this.sendAsyncMessage(devices ? "webrtc:Allow" : "webrtc:Deny", { callID: r.callID, windowID: r.windowID, devices }) } catch {} this.asks?.delete(r.callID) }
    receiveMessage({ name, data }) {
        const b = browserOf(this), w = windowOf(this); this.asks ??= new Map()
        if (name === "rtcpeer:Request") this.sendAsyncMessage("rtcpeer:Allow", { callID: data.callID, windowID: data.windowID })
        else if (name === "webrtc:CancelRequest") { this.asks.get(data)?.close(); this.asks.delete(data) }
        else if (name === "webrtc:UpdateIndicators") { const tab = w?.Tabs?.of(b); if (tab) { tab.capture = data.remove ? "" : data.screen || data.window || data.browser ? "screen" : data.camera ? "camera" : data.microphone ? "microphone" : ""; w.Tabs.name(tab); w.Tabs.show() } }
        else if (name === "webrtc:Request") this.ask(data, b, w)
    }
    ask(r, b, w) {
        const top = this.manager.topWindowContext.documentPrincipal, { v } = w.Cfg, cam = r.videoInputDevices, mic = r.audioInputDevices, out = r.audioOutputDevices, kinds = [cam.length && !r.sharingScreen && "camera", mic.length && !r.sharingAudio && "microphone"].filter(Boolean)
        const state = kinds.map(k => Services.perms.testExactPermissionFromPrincipal(top, k)), A = Services.perms
        const t = w.Tabs?.of(b), secure = r.secure && t && (!t.job || w.Hub.shown(t))
        if (!secure || !(r.sharingScreen ? v.askScreen : v.askCamera) || state.includes(A.DENY_ACTION)) return this.answer(r)
        const pick = (list, i = 0) => list.length ? [list[i].deviceIndex] : [], keep = to => { for (const k of kinds) A.addFromPrincipal(top, k, to, lazy.PrivateBrowsingUtils.isBrowserPrivate(b) ? A.EXPIRE_SESSION : A.EXPIRE_NEVER) }
        const go = (c, m, o) => { if (cam.length && !r.sharingScreen) A.addFromPrincipal(top, "MediaManagerVideo", A.ALLOW_ACTION, A.EXPIRE_SESSION); this.answer(r, [...pick(cam, c), ...pick(mic, m), ...pick(out, o)]) }
        if (kinds.length && !r.sharingScreen && !r.secondOrigin && state.every(s => s === A.ALLOW_ACTION)) return go(0, 0, 0)
        const what = r.sharingScreen ? mic.length ? "see your screen and hear its sound" : "see your screen" : out.length ? "choose where its sound comes out" : "use your " + kinds.join(" and ")
        const choices = [[r.sharingScreen ? "Screen" : "Camera", cam], ["Microphone", mic], ["Sound", out]].map(([n, l]) => ({ name: n, of: l.map(d => d.name) }))
        this.asks.set(r.callID, w.Asks.show({ browser: b, icon: r.sharingScreen ? "device-desktop" : cam.length ? "camera" : "microphone", text: `${siteOf(top)}${r.secondOrigin ? ` (for ${r.secondOrigin.replace(/^\w+:\/\//, "")})` : ""} wants to ${what}`, choices, gone: () => this.answer(r),
            buttons: [{ name: "Allow once", main: true, run: p => go(...p) }, ...(kinds.length && !r.sharingScreen ? [{ name: "Always here", run: p => { keep(A.ALLOW_ACTION); go(...p) } }] : []), { name: "Block", run: () => { if (kinds.length && !r.sharingScreen) keep(A.DENY_ACTION); this.answer(r) } }] }))
    }
}

/** Everything else a site may ask for: notifications, the place, storage of an embedded site and so on. */
const WANTS = { "desktop-notification": ["bell", "send you notifications", "askNotifications"], geolocation: ["map-pin", "know your location", "askLocation"], "persistent-storage": ["folder", "keep its files on this computer for as long as it likes"], midi: ["puzzle", "use your MIDI instruments"], "storage-access": ["world", "use its cookies inside this page"], xr: ["device-desktop", "use your headset"], "local-network": ["world", "reach other devices in your network"], "localhost": ["world", "reach programs on this computer"], "loopback-network": ["world", "reach programs on this computer"], "screen-wake-lock": null }
const permission = {
    QueryInterface: ChromeUtils.generateQI(["nsIContentPermissionPrompt"]),
    prompt(request) {
        const { type } = request.types.queryElementAt(0, Ci.nsIContentPermissionType), want = WANTS[type], b = request.element ?? request.window?.browsingContext.top.embedderElement, w = b?.documentGlobal, P = Services.perms
        const say = yes => { try { yes ? request.allow() : request.cancel() } catch (e) { Cu.reportError(e) } }
        if (want === null) return say(true)
        const t = w?.Tabs?.of(b); if (!w?.Asks || !t || t.job && !w.Hub.shown(t) || want?.[2] && !w.Cfg.v[want[2]]) return say(false) // an agent's page behind the user's back gets nothing
        const principal = type === "storage-access" ? request.principal : request.topLevelPrincipal ?? request.principal, name = siteOf(request.principal)
        const key = type === "storage-access" ? null : type, now = key ? P.testExactPermissionFromPrincipal(principal, key) : 0; if (now === P.ALLOW_ACTION) return say(true); if (now === P.DENY_ACTION) return say(false)
        const keep = to => key && P.addFromPrincipal(principal, key, to, lazy.PrivateBrowsingUtils.isBrowserPrivate(b) ? P.EXPIRE_SESSION : P.EXPIRE_NEVER), always = type === "desktop-notification"
        w.Asks.show({ browser: b, icon: want?.[0] ?? "info-circle", key: "want " + type, text: `${name} wants to ${want?.[1] ?? `use “${type}”`}`, gone: () => say(false),
            buttons: [{ name: always ? "Allow" : "Allow once", main: true, run: () => { if (always) { keep(P.ALLOW_ACTION); w.Tabs.keepAwake(w.Tabs.of(b), true) } say(true) } }, ...(always || !key ? [] : [{ name: "Always here", run: () => { keep(P.ALLOW_ACTION); say(true) } }]), { name: "Block", run: () => { keep(P.DENY_ACTION); say(false) } }] })
    },
}

/** Questions before an extension gets in, or gets more than it had. */
const addons = {
    async observe(subject, topic) {
        const info = subject.wrappedJSObject, w = Services.wm.getMostRecentWindow("navigator:browser")
        if (topic === "webextension-permission-prompt" || topic === "webextension-update-permission-prompt" || topic === "webextension-optional-permission-prompt") {
            const { target } = info, i = topic.includes("optional") ? { ...info, addon: { name: info.name, id: info.id }, type: "optional" } : info.info ?? info, answer = yes => topic.includes("optional") ? info.resolve(yes) : yes ? i.resolve() : i.reject()
            const says = lazy.ExtensionData.formatPermissionStrings({ ...i, permissions: i.permissions ?? { origins: [], permissions: [] } }), W = target?.documentGlobal?.Dialogs ? target.documentGlobal : w, name = i.addon?.name ?? i.name
            if (!says.msgs.length && topic !== "webextension-permission-prompt") return answer(true)
            const r = await W.Dialogs.card({ title: i.type === "sideload" ? `Turn ${name} on?` : topic.includes("optional") ? `${name} asks for more` : topic.includes("update") ? `${name} wants more after its update` : `Add ${name}?`, text: says.msgs.length ? "It may:" : "It asks for nothing special.", list: says.msgs, icon: i.icon, buttons: [topic.includes("optional") ? "Allow" : topic.includes("update") ? "Update" : "Add", "Cancel"] })
            answer(r.button === 0)
        } else if (topic === "webextension-defaultsearch-prompt") info.respond(false) // the search service is chosen in the settings
        else if (topic === "addon-install-confirmation") for (const x of info.installs) x.install()
        else if (topic === "addon-install-blocked") { const r = await w.Dialogs.card({ title: "Let this site add an extension?", text: info.originatingURI?.displayHost || "This site", buttons: ["Go on", "Cancel"] }); r.button === 0 ? info.install() : info.cancel?.() }
        else if (topic === "addon-install-complete") w.toast(`${info.installs?.[0]?.addon?.name ?? "The extension"} is here`)
        else if (topic === "addon-install-failed") { const e = info.installs?.[0]; w.toast(`${e?.name ?? "The extension"} couldn't be added${{ "-1": ": no connection", "-2": ": the file is damaged", "-3": ": the file is damaged", "-5": ": Mozilla hasn't signed it", "-10": ": Mozilla blocks it as harmful", "-11": ": it doesn't fit this version" }[e?.error] ?? ""}`) }
        else if (topic.includes("blocked") || topic === "addon-install-disabled") w.toast("This site may not add extensions")
    },
}

let started = false
export function start() {
    if (started) return; started = true
    ChromeUtils.importESModule("moz-src:///toolkit/actors/AutoCompleteParent.sys.mjs") // pages ask it for the chosen row, also before it was ever open
    const child = (name, more = {}) => ({ esModuleURI: FOX + name + "Child.sys.mjs", ...more }), parent = { esModuleURI: OURS }, tabs = { messageManagerGroups: ["browsers"] }, sys = { mozSystemGroup: true }, none = { createActor: false }
    const actors = {
        ClickHandler: { parent: { esModuleURI: FOX + "ClickHandlerParent.sys.mjs" }, child: child("ClickHandler", { events: { chromelinkclick: { capture: true, ...sys } } }), allFrames: true },
        ContextMenu: { parent, child: child("ContextMenu", { events: { contextmenu: sys } }), allFrames: true },
        LinkHandler: { parent, child: { esModuleURI: "chrome://traevl/content/inside.sys.mjs", events: { DOMHeadElementParsed: {}, DOMLinkAdded: {}, DOMLinkChanged: {}, pageshow: {}, pagehide: none } }, ...tabs },
        DOMFullscreen: { parent: { esModuleURI: FOX + "DOMFullscreenParent.sys.mjs" }, child: child("DOMFullscreen", { events: Object.fromEntries(["Request", "Entered", "NewOrigin", "Exit", "Exited", "WarnAboutKeyboardLock", "UpdateKeyboardLock"].map(e => ["MozDOMFullscreen:" + e, {}])) }), allFrames: true, ...tabs },
        FormValidation: { parent, child: child("FormValidation", { events: { MozInvalidForm: {}, pageshow: none } }), allFrames: true },
        PointerLock: { parent, child: child("PointerLock", { events: { "MozDOMPointerLock:Entered": {}, "MozDOMPointerLock:Exited": {} } }), allFrames: true, ...tabs },
        EncryptedMedia: { parent, child: child("EncryptedMedia", { observers: ["mediakeys-request"] }), allFrames: true, ...tabs },
        AboutReader: { parent, child: child("AboutReader", { events: { DOMContentLoaded: {}, pageshow: sys, pagehide: { ...sys, ...none } } }), ...tabs },
        Prompt: { parent, includeChrome: true, allFrames: true },
        WebRTC: { parent, child: child("WebRTC"), allFrames: true },
    }
    for (const [name, a] of Object.entries(actors)) try { ChromeUtils.registerWindowActor(name, { safeForUntrustedWebProcess: true, ...a }) } catch (e) { Cu.reportError(name + ": " + e) }
    ChromeUtils.registerWindowActor("TraevlPage", { child: { esModuleURI: "chrome://traevl/content/inside.sys.mjs" }, allFrames: true, safeForUntrustedWebProcess: true, messageManagerGroups: ["browsers"] })
    ChromeUtils.registerWindowActor("TraevlLogins", { parent, child: { esModuleURI: "chrome://traevl/content/fields.sys.mjs", events: { DOMFormHasPassword: {}, DOMInputPasswordAdded: {}, DOMPossibleUsernameInputAdded: {}, click: { capture: true, mozSystemGroup: true }, keydown: { capture: true, createActor: false }, focusin: { capture: true, mozSystemGroup: true } } }, matches: ["https://*/*", "http://*/*"], safeForUntrustedWebProcess: true, messageManagerGroups: ["browsers"] })
    ChromeUtils.registerProcessActor("TraevlProcess", { child: { esModuleURI: "chrome://traevl/content/inside.sys.mjs", observers: ["getUserMedia:request", "recording-device-stopped", "PeerConnection:request", "recording-device-events", "recording-window-ended"] }, safeForUntrustedWebProcess: true })
    Components.manager.QueryInterface(Ci.nsIComponentRegistrar).registerFactory(Components.ID("{6c1f6bb0-5d0c-4a3e-9d54-6b1e4f1c7a01}"), "", "@mozilla.org/content-permission/prompt;1", { createInstance: iid => permission.QueryInterface(iid) })
    for (const t of ["webextension-permission-prompt", "webextension-update-permission-prompt", "webextension-optional-permission-prompt", "webextension-defaultsearch-prompt", ...["blocked", "confirmation", "failed", "complete", "disabled", "origin-blocked", "policy-blocked", "webapi-blocked", "fullscreen-blocked"].map(x => "addon-install-" + x)]) Services.obs.addObserver(addons, t)
    Services.obs.addObserver((...x) => lazy.WebAuthnPromptHelper.observe(...x), "webauthn-prompt")
    ChromeUtils.importESModule("resource://pdf.js/PdfJs.sys.mjs").PdfJs.init(false)
    try { ChromeUtils.registerWindowActor("PdfJs", { parent: { esModuleURI: "resource://pdf.js/PdfJsParent.sys.mjs" }, child: { esModuleURI: "resource://pdf.js/PdfJsChild.sys.mjs" }, allFrames: true, safeForUntrustedWebProcess: true }) } catch (e) { Cu.reportError(e) }
}

// --- "Stay signed in after closing" turned off: everything goes at the end, or at the next start when the end was a crash ---
const MARK = "traevl.forget", PANIC = "traevl.panic", C = Ci.nsIClearDataService, panicked = () => Services.prefs.prefHasUserValue(PANIC)
export const wipe = (flags = panicked() ? C.CLEAR_ALL : C.CLEAR_COOKIES_AND_SITE_DATA | C.CLEAR_ALL_CACHES | C.CLEAR_HISTORY | C.CLEAR_AUTH_CACHE | C.CLEAR_AUTH_TOKENS | C.CLEAR_DOWNLOADS) => new Promise(r => Services.clearData.deleteData(flags, { onDataDeleted: r }))
/** After the kill switch also what the engine only crosses out: deleted files of the cache and its list of sites; and our own lists. */
const scrub = async () => {
    await IOUtils.remove(PathUtils.join(PathUtils.localProfileDir, "cache2"), { recursive: true, ignoreAbsent: true })
    for (const f of ["session.json", "session.json.damaged", "jobs.json"]) await IOUtils.remove(PathUtils.join(PathUtils.profileDir, f), { ignoreAbsent: true }) // after a crash they are still as they were
    // the engine writes its list of sites once more at the very end, so this comes after it; without the list it looks at the folders again
    Services.obs.addObserver(() => { const f = Services.dirsvc.get("ProfD", Ci.nsIFile); f.append("storage.sqlite"); const db = Services.storage.openDatabase(f); try { db.executeSimpleSQL("DELETE FROM origin WHERE origin LIKE 'http%'"); db.executeSimpleSQL("UPDATE cache SET valid = 0"); db.executeSimpleSQL("VACUUM") } finally { db.close() } }, "xpcom-will-shutdown")
}
const forget = async () => { await wipe(); if (panicked()) await scrub().catch(e => Cu.reportError(e)) }
const mark = () => Cfg.v.remember ? Services.prefs.clearUserPref(MARK) : Services.prefs.setBoolPref(MARK, true)
/** The kill switch: this one time the browser forgets everything and closes without asking. The marks are on the disk first, so when the computer dies halfway, the next start finishes it. */
export function panic() {
    if (!panicked()) Services.prefs.setBoolPref(PANIC, Cfg.v.remember) // what the setting was, for the next start
    Cfg.set("remember", false); Cfg.set("zooms", {}); Services.prefs.savePrefFile(null); Services.startup.quit(Ci.nsIAppStartup.eForceQuit)
}
/** What has to be done before the first page opens. */
const blocker = startBlocker() // it reads its lists while the window is made
export const ready = (async () => { if (Services.prefs.getBoolPref(MARK, false)) await forget(); if (panicked()) { Cfg.set("remember", Services.prefs.getBoolPref(PANIC)); Services.prefs.clearUserPref(PANIC) } mark(); Cfg.on(c => { if (c.includes("remember")) mark() }); await startScripts(); await blocker })().catch(e => Cu.reportError(e))
AsyncShutdown.appShutdownConfirmed.addBlocker("Trævl: forgetting", async () => { if (Cfg.v.remember) return; await forget(); Services.prefs.clearUserPref(MARK) })

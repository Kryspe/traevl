// The tools of an agent. They answer the same requests as browser-mcp's own extension and in the same way: what happens inside a page is done by its content.js, see hands.sys.mjs.
// Each agent sees and touches only the tabs of its own job.
import { Cfg, honest } from "chrome://traevl/content/cfg.sys.mjs"
import { Link } from "chrome://traevl/content/link.sys.mjs"
import { Session, windows } from "chrome://traevl/content/session.sys.mjs"
import { setTimeout } from "resource://gre/modules/Timer.sys.mjs"
const lazy = {}
ChromeUtils.defineESModuleGetters(lazy, { PlacesUtils: "resource://gre/modules/PlacesUtils.sys.mjs" })
const IN_TAB = new Set(["snapshot", "click", "type", "press", "scroll", "hover", "drag", "wait", "screenshot", "eval", "go", "console", "network", "page_text", "select_option", "set_checked", "fill_form", "upload", "trusted"])
const READING = new Set(["snapshot", "eval", "screenshot", "wait", "console", "network", "page_text"]), TOUCHING = new Set(["click", "type", "press", "select_option", "set_checked", "drag", "upload", "hover", "trusted"])
const BUSY = "the page is too busy, so nothing was done: try again in a moment", MOVED = "the page changed at that moment: take a new snapshot and try again"
const sleep = ms => new Promise(r => setTimeout(r, ms)), until = async (test, ms) => { for (const end = Date.now() + ms; !test() && Date.now() < end;) await sleep(40) }, no = text => { throw new Error(text) }
const siteOf = url => honest(url ?? "").replace(/^\w+:\/\/(www\.)?|[/?#].*$/g, ""), short = (s, n) => s.length > n ? s.slice(0, n - 1) + "…" : s
export const isWeb = url => { try { const u = new URL(url); return /^https?:$/.test(u.protocol) && !!u.hostname } catch { return false } }
/** One form for a name: lower case, punycode, no port, no *. in front and no dot at the end. */
export function host(text) {
    text = String(text ?? "").trim().replace(/^view-source:/i, "").replace(/^blob:/i, ""); const read = /^about:reader\?.*?url=([^&]*)/i.exec(text); if (read) try { text = decodeURIComponent(read[1]) } catch {}
    text = text.replace(/^(\*\.|\.)+/, ""); try { return new URL(text.includes("://") ? text : "https://" + text).hostname.replace(/\.+$/, "").toLowerCase() } catch { return "" }
}
export const covering = (list, url) => { const h = host(url); return h && list.map(host).find(b => b && (h === b || h.endsWith("." + b))) || "" }
const hands = bc => bc.currentWindowGlobal.getActor("TraevlAgent"), within = (p, ms, other) => Promise.race([p, sleep(ms).then(() => other)])

export class Agent {
    static all = new Set
    calls = new Map; status = "waiting" // requests under way: whether each was called off, and how to end its waiting
    /** `job` is set when this connection belongs to one job that was given here. */
    constructor(hub, job, port) {
        Object.assign(this, { hub, job }); Agent.all.add(this)
        this.link = new Link({ port, name: "Trævl", heard: m => this.hear(m), changed: s => { const was = this.status; this.status = s; if (was === "connected" && s !== was) { for (const c of [...this.calls.values()]) this.callOff(c.id); if (!job) hub.sessions([]) } if (!job) { hub.status = s; if (was !== s) hub.changed(null) } } }) // nobody waits for the answers any more
    }
    stop() { this.link.stop(); for (const c of [...this.calls.values()]) this.callOff(c.id); Agent.all.delete(this) }
    hear(m) { if (m.t === "req") this.run(m); else if (m.t === "cancel") this.callOff(m.id); else if (m.t === "sessions" && !this.job) this.hub.sessions(Array.isArray(m.ids) ? m.ids.map(String) : []) }
    async run(m) {
        const { hub } = this, p = m.params ?? {}, began = Date.now(), { method } = m, j = this.job ?? hub.jobOf(m.from), call = { id: m.id, job: j, p, method, off: false, end: null, frames: [] }; this.calls.set(m.id, call); p.call = m.id; let target = {}; j.busy++
        const answer = r => { this.calls.delete(m.id); if (!call.off) this.link.answer({ t: "res", id: m.id, ms: Date.now() - began, ...r }) }
        try {
            await hub.arm(); await this.ready(call); const tool = Object.hasOwn(this.tools, method) ? this.tools[method] : no(method + " is not supported in this browser"); if (p.job && !j.here) { j.name = short(String(p.job), 80); hub.keep(); hub.changed(j) }
            this.guard(method, p, j); if (TOUCHING.has(method) || method === "fill_form") target = await this.inspect(method, p); p.doc = target.doc // what follows is meant for this document, not for the next one
            j.say(this.words(method, p, target)[0]); await this.allowed(call, target); await this.ready(call); if (p.tabId) this.mine(p.tabId, j) // paused or taken back while the user was asked?
            const result = await tool.call(this, p, j, call); if (READING.has(method) && this.at(p.tabId)) { this.mine(p.tabId, j); this.refuse(this.tab(p.tabId).url) } // it may have moved meanwhile, or belong to somebody else
            answer({ ok: true, result }); const step = p.changes ? "" : (method === "open" || method === "navigate") && result?.title ? `Opened “${result.title.slice(0, 60)}”` : this.words(method, p, target)[1]; if (step) j.note(step, this.at(p.tabId)?.url ?? p.url ?? result?.url ?? "")
        } catch (e) {
            const why = String(e?.message ?? e); if (/^(Type|Reference|Range)Error/.test(String(e))) Cu.reportError(e); answer({ ok: false, error: { message: why } }); const [now, then] = this.words(method, p, target) // a mistake of ours
            if (now && then && !READING.has(method)) j.note(`${now}: ${why.split("\n")[0].slice(0, 140)}`, p.url ?? "", true)
        } finally { j.busy--; hub.changed(j, "busy") }
    }
    /** What a step would touch, and on which document. */
    inspect(method, p) { return this.ask("look", { ...p, act: method, files: undefined, ...(method === "trusted" && { act: "click", text: p.locText }) }) }
    goesOn(call) {
        if (call.off) no("called off"); if (call.job.phase === "stopped") no("the user stopped this job in the browser. Do nothing more in it and tell them what is done and what isn't. They can allow it again with the button next to its tabs"); if (!call.job.open) no("this job has ended")
    }
    /** While the user has paused the job its request waits, and so does the agent. */
    async ready(call) { this.goesOn(call); if (this.hub.free(call.job)) return; this.link.answer({ t: "hold", id: call.id }); await this.hub.hold(call.job, call); this.goesOn(call) }
    async wait(call, question) { this.goesOn(call); this.link.answer({ t: "hold", id: call.id }); const text = await this.hub.ask(call.job, question, call); this.goesOn(call); return text ?? no("called off") }
    callOff(id) { const c = this.calls.get(id); if (!c) return; c.off = true; this.halt(c); c.end?.() }
    /** Also what is under way inside a page, such as the pointer that is still moving to a button. */
    halt(c) { const t = ["open", "navigate", "go"].includes(c.method) && this.at(c.p.tabId); if (t?.busy && t.going === c.id) t.linkedBrowser.stop(); for (const bc of c.frames) try { hands(bc).sendAsyncMessage("halt", c.id) } catch {} } // not what a later request loads there
    haltAll(j, tab) { for (const c of this.calls.values()) if ((!j || c.job === j) && (!tab || tab.id === c.p.tabId)) this.halt(c) }
    /** Right before something happens in a page. Between the last check and this one the user can have changed their mind. */
    still(p, op) {
        const c = this.calls.get(p.call) ?? no("called off"); this.goesOn(c); this.mine(p.tabId, c.job)
        if (!this.hub.free(c.job) && !READING.has(op) && op !== "look" && op !== "spot") no("the user has just paused this job, so this wasn't done. Do it again: it waits until they go on"); return c
    }
    /** What a step is called, while it happens and afterwards. Texts that were typed stay out: this is kept. */
    words(method, p, target) {
        const what = target?.label ? `“${short(target.label, 50)}”` : "a part of the page", site = siteOf(p.url)
        return ({ open: ["Opening " + site, "Opened " + site], navigate: ["Going to " + site, "Went to " + site], go: ["Going " + p.action, p.action === "reload" ? "Loaded the page again" : "Went " + p.action],
            snapshot: ["Reading the page", "Read the page"], page_text: ["Reading the page", "Read the page"], screenshot: ["Looking at the page", "Looked at the page"], wait: ["Waiting for the page", ""],
            click: ["Pressing " + what, "Pressed " + what], trusted: ["Pressing " + what, "Pressed " + what], type: ["Writing into " + what, "Wrote into " + what], press: [`Pressing ${p.key}`, `Pressed ${p.key}`], select_option: ["Choosing in " + what, "Chose in " + what],
            set_checked: ["Setting " + what, "Set " + what], fill_form: ["Filling in a form", "Filled in a form"], drag: ["Moving " + what, "Moved " + what], upload: ["Giving the page a file", "Gave the page " + (p.files ?? []).map(f => f.name).join(", ")],
            eval: ["Running code on the page", "Ran code on the page"], close: ["", "Closed a tab"], activate: ["", "Showed you a tab"], ask_user: ["", "Asked: " + p.question], history: p.action === "delete" ? ["Deleting from your history", "Deleted from your history"] : ["Looking into your history", "Looked into your history"],
            bookmarks: [p.action === "remove" ? "Removing a bookmark" : "Looking into your bookmarks", p.action === "add" ? "Added a bookmark" : p.action === "remove" ? "Removed a bookmark" : "Looked into your bookmarks"] })[method] ?? ["", ""]
    }

    // --- may it? ---
    /** Asks the user first where their settings say so. The page can't see the question and can't answer it. */
    async allowed(call, target) {
        const { p, method, job: j } = call; if (Cfg.v.agentAsk === "never") return; const outer = IN_TAB.has(method) ? this.tab(p.tabId).url : ""
        const url = p.url ?? (/^https?:/.test(target.from ?? "") ? target.from : outer), site = siteOf(url), inside = outer && !p.url && siteOf(outer) !== site ? ` (a part of ${siteOf(outer)})` : "", fills = method === "type" || method === "fill_form", what = this.words(method, p, target)[0] // a part of the page can belong to somebody else, and then it is they who get it
        const kind = ["remove", "delete"].includes(p.action) ? "remove" : method === "eval" ? "code" : method === "upload" ? "file" : target.risk || (target.card && fills ? "card" : target.secret && (fills || target.submits) ? "secret" : target.post && target.submits ? "form" : ""), steps = []
        if (Cfg.v.agentAsk === "sites" && site) steps.push([site, `Work on ${site}?`])
        if (kind) steps.push([kind + " " + site, `${{ pay: "Pay or order", send: "Send or publish", remove: "Delete", access: "Give access", code: "Run its own code", file: `Hand over ${(p.files ?? []).map(f => f.name).join(", ")}`, card: "Fill in a payment card", secret: "Sign in", form: "Send this form" }[kind]}${site ? " on " + site + inside : ""}? ${kind === "code" || kind === "file" ? "" : what + "."}`.trim()])
        for (const [right, text] of steps) {
            if (j.sites.includes(right)) continue; const answer = await this.wait(call, { kind: "allow", text, page: this.at(p.tabId) }); j.note(`${text} You said ${answer === "no" ? "no" : "yes"}`, url)
            if (answer === "no") no("the user said no to this step. Don't try to reach it another way: go on without it, or end and say what is missing"); if (answer === "always") j.sites.push(right)
            if (TOUCHING.has(method)) { const now = await this.inspect(method, p); if (now.label !== target.label || now.risk !== target.risk) no("the page changed while the user was asked: look again") } // it had time to change what the yes was for
        }
    }
    covered(url) { return covering([...this.hub.blocked, ...Cfg.v.agentBlocked.split(/[\s,]+/).filter(Boolean)], url) }
    refuse(url) { const b = this.covered(url); if (b) no(`blocked: ${b} is on the user's blocked-sites list. Do not work around this; tell the user`) }
    guard(method, p, j) {
        if (method === "eval" && !Cfg.v.agentEval) no("eval is turned off in the browser's settings")
        if (method === "trusted" && p.kind !== "click") no("only the mouse is real for agents in this browser, not the keys, because those are the user's: use type and press")
        if (IN_TAB.has(method) || p.tabId || (method === "navigate" || method === "open" && p.newTab === false) && j.tabs.length) {
            const t = this.mine(p.tabId, j); p.tabId = t.id; j.page = t // exactly the tab that was checked, even if another one becomes the last used
            if (!["close", "navigate", "open"].includes(method)) this.refuse(t.url); if (IN_TAB.has(method)) this.hub.peek(t)
        }
        if (p.url) { if (method !== "history" && !isWeb(p.url)) no("only full http(s) URLs are allowed here, for example https://example.com (no file:, javascript:, data:, about: or scheme-less text)"); this.refuse(p.url) }
    }

    // --- tabs ---
    at(id) { return id ? this.hub.allTabs().find(t => t.id === id) ?? null : null }
    tab(id) { return this.at(id) ?? no(`no tab with id ${id}: call tabs to list the current ids`) }
    lastOf(j) { const l = j.tabs; return l.includes(j.page) ? j.page : l.at(-1) }
    /** The tab with this id, or the one it used last. Only tabs of its own job. */
    mine(id, j) { return (id ? j.tabs.find(t => t.id === id) : this.lastOf(j)) ?? no(id ? `tab ${id} isn't one of yours: call tabs to list them. The user can give you one of theirs with a right click on it` : "you have no tab yet: use open. The user can also give you one of theirs with a right click on it") }
    brief(t) {
        const j = this.hub.find(t.job), active = !!j && t === this.lastOf(j), watched = t === t.window.Tabs.active || undefined, url = t.fault?.url || t.url
        return this.covered(url) ? { id: t.id, title: "[blocked site]", url: "[blocked]", active } : { id: t.id, title: t.title, url: t.home ? "about:blank" : url, active, watched, problem: t.fault ? t.fault.crash ? "this page has crashed" : "this page couldn't be loaded" : t.busy ? "still loading: use wait before you go on" : undefined }
    }
    /** What an action led to: a page that starts loading within 200 ms is waited for. */
    async after(id, result, patience = 10000) {
        const t = this.at(id), key = t?.job, j = this.hub.find(key); await sleep(200); await until(() => !this.at(id) || !t.busy, patience)
        if (t?.stayed) { t.stayed = false; no("the page didn't let go: the user has been on this tab and something written there isn't saved. Leave it as it is, go on in another tab and tell them") }
        const fresh = (j?.fresh ?? []).filter(o => o.from === t && o.tab.job === key && o.tab.index >= 0).map(o => o.tab); if (j) j.fresh = j.fresh.filter(o => o.from !== t) // only what this very page opened: another action of the job may be waiting for its own
        for (const f of fresh) await until(() => !f.busy || f.index < 0, 3000); return { ...result, tab: !this.at(id) ? { closed: true } : t.job !== key ? { taken: "the user has this tab now" } : this.brief(t), ...(fresh.length && { opened: fresh.filter(f => f.index >= 0).map(f => this.brief(f)) }) }
    }

    // --- inside a page ---
    /** The address of the document, once it is awake and allowed. The tab's own may already be the next one. */
    async where(id) {
        const t = this.tab(id); if (t.home) no("this tab is empty: use navigate"); if (t.fault?.crash) no("this page has crashed: use go with reload"); const slept = !!t.asleep; this.hub.peek(t); if (slept) { await sleep(300); await until(() => !t.busy || t.index < 0, 20000) }
        const url = t.linkedBrowser.browsingContext?.currentWindowGlobal?.documentURI?.spec ?? ""; if (!isWeb(url)) no(t.fault ? "this page couldn't be loaded" : "cannot run on this page: only http and https pages are open to agents"); this.refuse(url); return url
    }
    /** The pages inside a page: card fields, sign-ins, editors. Small ones only count and measure. */
    async partsOf(id) {
        const all = this.tab(id).linkedBrowser.browsingContext.getAllBrowsingContextsInSubtree().slice(1).filter(b => { const u = b.currentWindowGlobal?.documentURI?.spec; return u && /^(https?|about):/.test(u) && !this.covered(u) })
        const seen = await Promise.all(all.map(b => within(hands(b).sendQuery("here").catch(() => null), 1500))); return all.filter((b, i) => seen[i]?.w >= 40 && seen[i].h >= 14)
    }
    /** Sends something into a page and waits for its answer. */
    async send(id, name, m, part, op = m.op) {
        const top = this.tab(id).linkedBrowser.browsingContext, bc = part ?? top; if (!bc.currentWindowGlobal) no(part ? "stale ref: that part of the page is gone, take a new snapshot" : MOVED); if (part) this.refuse(part.currentWindowGlobal.documentURI.spec)
        for (let n = 0; ; n++) {
            const c = this.still(m.p, op); if (!c.frames.includes(bc)) c.frames.push(bc); this.tab(id).stayed = false; const url = bc.currentWindowGlobal?.documentURI.spec; if (!part) this.refuse(url)
            const r = await within(hands(bc).sendQuery(name, { ...m, at: url, by: Date.now() + 1000 }).catch(() => null), 43000, "silent") // a busy page runs this late, perhaps after the user has stopped the job. Then it does nothing, and it is asked again.
            if (r === "silent") no(READING.has(op) || op === "look" || op === "spot" ? "the page did not answer (busy or still loading): try again" : "the page has stopped answering. This step may have been done all the same: look at the page before you do it again")
            if (r?.moved) no(MOVED); if (!r?.late) return r; if (n >= 5) no(BUSY)
        }
    }
    async ask(op, p, inside) {
        await this.where(p.tabId); const part = inside ?? this.partWith(p), r = await this.send(p.tabId, "do", { op, p: { ...p, who: this.hub.find(this.tab(p.tabId).job)?.who, unseen: !this.hub.shown(this.tab(p.tabId)) } }, part); if (r) return r.ok ? r.result : no(r.error)
        if (READING.has(op) || op === "look" || op === "spot") no("the page went elsewhere before it answered: try again"); return { done: op, note: "the page went elsewhere at once" } // for those nothing was done yet
    }
    /** The part of the page that a ref belongs to, or nothing when it is on the page itself. */
    partWith(p) {
        const known = this.tab(p.tabId).parts ?? {}, from = o => known[String(o?.ref ?? "").slice(0, 4)], part = from(p.ref ? p : p.fields?.[0]); if (p.toRef && from({ ref: p.toRef }) !== part) no("nothing can be dragged from one part of the page into another")
        if (p.fields?.some(f => from(f) !== part)) no("these fields are in different parts of the page: fill in those of each part with a call of their own"); if (part?.isDiscarded) no("stale ref: that part of the page is gone, take a new snapshot"); return part
    }
    docOf(bc) { return within(hands(bc).sendQuery("here").then(r => r?.doc, () => ""), 3000, "") }
    /** The page as text, and after it the parts that are pages of their own. */
    async read(p) {
        const most = p.maxChars ?? 20000, text = await this.ask("snapshot", p), t = this.tab(p.tabId), all = await this.partsOf(p.tabId), parts = all.slice(0, 12), known = Object.fromEntries(Object.entries(t.parts ?? {}).filter(([, b]) => !b.isDiscarded)), own = await this.docOf(t.linkedBrowser.browsingContext)
        const got = await Promise.all(parts.map(async part => { try {
            const inside = await this.ask("snapshot", { ...p, doc: undefined, maxChars: Math.max(1000, Math.min(most - text.length, 6000)) }, part), doc = await this.docOf(part); if (!doc || doc === own || known[doc] && known[doc] !== part) return null; known[doc] = part // the same letters by chance: leave it out rather than mix them up
            return { inside: inside.replace(/^url: [^]*?\n\n/, "").replace(/^now at .*\n/, "").trim(), host: siteOf(part.currentWindowGlobal.documentURI.spec) } } catch { return null } }))
        t.parts = known; const news = got.filter(a => a?.inside && !/^nothing (new on the page|matches)/.test(a.inside)); if (!news.length) return text
        return text.replace(/^nothing new on the page/m, "nothing new on the page itself") + news.map(a => `\n--- a part of this page${a.host && !a.host.startsWith("about:") ? ", from " + a.host : ""} ---\n${a.inside}`).join("") + (all.length > parts.length ? `\n--- ${all.length - parts.length} more parts of this page are not shown ---` : "")
    }
    /** A real mouse, for menus and buttons that take no other. */
    async mouse(p, press) {
        const s = await this.ask("spot", p); if (press && s.covered) no("a real click can't hit it: " + s.covered); const r = await this.send(p.tabId, "mouse", { op: "click", p, x: s.x, y: s.y, press }, this.partWith(p)); return { [press ? "clicked" : "hovered"]: s.what, ...(!r && { note: "the page went elsewhere at once" }) }
    }
    /** Until it shows up on the page or in one of its parts, also when the page changes meanwhile. */
    async appears(p) {
        const began = Date.now(), end = began + Math.min(p.timeoutMs || 10000, 40000), once = { ...p, timeoutMs: 1 }
        for (;;) {
            this.still(p, "wait"); const all = await Promise.all([null, ...await this.partsOf(p.tabId).catch(() => [])].map(part => this.ask("wait", once, part ?? undefined).catch(e => ({ found: false, why: part ? "" : e.message })))), found = all.some(a => a.found), why = all[0].why ?? "", late = Date.now() > end
            if (!found && (!this.at(p.tabId) || /^(invalid selector|give text|blocked|called off|the user)/.test(why) || why && late)) no(why || "the tab was closed"); if (found || late) return { found, waitedMs: Date.now() - began }; await sleep(why ? 200 : 100)
        }
    }
    act(op) { return async p => this.after(p.tabId, await this.ask(op, p)) }
    see(op) { return p => this.ask(op, p) }

    tools = {
        tabs: (p, j) => j.tabs.map(t => this.brief(t)),
        open: async (p, j) => { if (p.tabId) return this.tools.navigate(p, j); if (j.tabs.length >= 20) no("20 tabs of this job are open: close those you don't need any more"); const t = this.hub.openFor(j, p.url); p.tabId = t.id; j.page = t; t.going = p.call; this.hub.peek(t); return (await this.after(t.id, {}, 25000)).tab }, // from now on it can be called off
        navigate: async (p, j) => { if (!p.tabId) return this.tools.open(p, j); const t = this.tab(p.tabId); this.hub.peek(t); t.stayed = false; t.going = p.call; t.window.Tabs.go(p.url, t); return (await this.after(t.id, {}, 25000)).tab },
        go: async p => {
            const t = this.tab(p.tabId), b = t.linkedBrowser; t.stayed = false; t.going = p.call; this.still(p, "go"); if (p.action === "reload") { t.fault = null; b.reload() } else if (p.action === "back") b.canGoBack ? b.goBack(false) : no("there is no page before this one"); else b.canGoForward ? b.goForward(false) : no("there is no page after this one")
            return (await this.after(t.id, {})).tab
        },
        // whoever is in the window goes there on their own: what they are typing must not end up on that page
        activate: p => { const t = this.tab(p.tabId), w = t.window; if (!this.hub.active()) { w.Tabs.pick(t); return this.brief(t) } w.toast(`An agent wants to show you “${short(t.title, 60)}”`, "Show", () => { if (t.index >= 0) { w.Tabs.pick(t); w.focus() } }); return { ...this.brief(t), note: "the user is busy in the browser and was asked to look" } },
        close: async p => {
            const t = this.tab(p.tabId), b = t.linkedBrowser; if ((t.lent || t.seen) && !t.asleep && !t.fault && b.hasBeforeUnload && !(await b.asyncPermitUnload("dontUnload").catch(() => ({}))).permitUnload) no("not closed: the user was on this tab too, and something written there isn't saved. Leave it open and tell them")
            this.still(p, "close"); t.window.Tabs.close(t); return { closed: p.tabId }
        },
        ask_user: async (p, j, call) => { const page = this.at(p.tabId); return { answer: await this.wait(call, { kind: "ask", text: String(p.question), options: p.options?.length ? p.options.map(String) : page ? ["Done", "I can't"] : [], page }) } },

        snapshot: p => this.read(p), page_text: this.see("page_text"), console: this.see("console"), wait: p => this.appears(p), scroll: this.see("scroll"), hover: async p => { const r = await this.ask("hover", p); await this.mouse(p, false).then(() => sleep(250), () => {}); return r },
        click: this.act("click"), type: this.act("type"), press: this.act("press"), drag: this.act("drag"), select_option: this.act("select_option"), set_checked: this.act("set_checked"), fill_form: this.act("fill_form"), upload: this.act("upload"),
        eval: async p => { await this.where(p.tabId); const r = await this.send(p.tabId, "code", { op: "code", p, code: String(p.code) }); if (!r) no("no result (the page went elsewhere)"); return r.error !== undefined ? no("eval failed: " + r.error) : r.v },
        network: async p => { const url = await this.where(p.tabId), l = await this.send(p.tabId, "network", { op: "network", p }) ?? []; return l.filter(e => !this.covered(e.url) && (!p.filter || e.url.includes(p.filter)) && (!p.failedOnly || e.status >= 400)).slice(-(p.limit ?? 100)) },
        screenshot: async p => {
            await this.where(p.tabId); await sleep(350); this.still(p, "screenshot"); const t = this.tab(p.tabId), { width, height } = t.linkedBrowser.getBoundingClientRect(), image = await within(t.linkedBrowser.browsingContext.currentWindowGlobal.drawSnapshot(null, p.scale ?? 0.7, "white").catch(() => null), 8000); if (!image) no("the page could not be drawn: try again")
            const c = t.window.document.createElementNS("http://www.w3.org/1999/xhtml", "canvas"); c.width = image.width; c.height = image.height; c.getContext("2d").drawImage(image, 0, 0); image.close(); await this.where(p.tabId); return { dataUrl: c.toDataURL(p.format === "png" ? "image/png" : "image/jpeg", 0.85), width, height } // still an allowed page?
        },
        history: async p => {
            const { history } = lazy.PlacesUtils; if (p.action === "delete") { if (!p.url) no("delete needs the url of one page"); await history.remove(p.url); Session.closed = Session.closed.filter(c => c.url !== p.url); Session.touch(); return { deleted: p.url } }
            const q = history.getNewQuery(), o = history.getNewQueryOptions(); q.searchTerms = p.query ?? ""; if (p.startTime) q.beginTime = new Date(p.startTime).getTime() * 1000; o.sortingMode = o.SORT_BY_DATE_DESCENDING; o.maxResults = 500; const { root } = history.executeQuery(q, o), all = []; root.containerOpen = true
            try { for (let i = 0; i < root.childCount && all.length < (p.maxResults ?? 50); i++) { const n = root.getChild(i); if (!this.covered(n.uri)) all.push({ title: n.title, url: n.uri, lastVisit: new Date(n.time / 1000).toISOString() }) } } finally { root.containerOpen = false } return all
        },
        bookmarks: async p => {
            const { bookmarks: B } = lazy.PlacesUtils, brief = b => ({ id: b.guid, title: b.title, url: b.url.href, folder: b.folder })
            if (p.action === "add") return brief(await B.insert({ url: p.url ?? no("add needs url"), title: p.title || p.url, parentGuid: p.parentId || B.unfiledGuid }).catch(e => no(e.message)))
            if (p.action === "remove") { const b = await B.fetch(String(p.id)).catch(() => null); if (!b?.url || this.covered(b.url.href)) no("no bookmark with id " + p.id); await B.remove(b.guid); return { removed: p.id } }
            const all = p.query ? await B.search({ query: p.query }) : await B.getRecent(p.action === "tree" ? 400 : 100), names = new Map; for (const b of all) { if (!names.has(b.parentGuid)) names.set(b.parentGuid, (await B.fetch(b.parentGuid))?.title); b.folder = names.get(b.parentGuid) || undefined }
            return all.filter(b => b.url && !this.covered(b.url.href)).slice(0, p.action === "tree" ? 400 : 100).map(brief)
        },
        downloads: async (p, j) => { // only what this job has downloaded: the others are the user's
            const own = [...this.hub.fetched].filter(([, f]) => f.job === j.key && !this.covered(f.d.source.url)); if (p.action === "start") no("starting a download is not supported in this browser: open the page and click its link")
            if (p.action === "cancel") { const f = own.find(([id]) => id === p.id) ?? no("no download with id " + p.id); if (!f[1].d.stopped) await f[1].d.cancel(); return { cancelled: p.id } }
            return own.reverse().slice(0, p.limit ?? 20).map(([id, { d }]) => ({ id, filename: d.target.path, url: d.source.url, state: d.succeeded ? "complete" : d.stopped ? "interrupted" : "in_progress", bytes: d.currentBytes, total: d.totalBytes }))
        },
        windows: p => {
            const all = this.hub.wins(), id = w => w.docShell.outerWindowID; if (p.action === "focus") { const w = all.find(w => id(w) === p.windowId) ?? this.hub.win; if (!this.hub.active()) w.focus(); return { focused: this.hub.active() ? id(w) : 0 } } // not away from the window the user works in
            if (p.action && p.action !== "list") no(p.action + " is not supported: use open and close for tabs"); return all.map(w => ({ id: id(w), focused: Services.focus.activeWindow === w, state: w.fullScreen ? "fullscreen" : "normal", tabs: w.Tabs.all.length, incognito: false }))
        },
        trusted: async p => this.after(p.tabId, await this.mouse({ ...p, text: p.locText, op: "click" }, true)),
        cookies: () => no("cookies are not open to agents in this browser"),
        reload_extension: () => no("there is no extension to reload: this is built into the browser"),
    }
}

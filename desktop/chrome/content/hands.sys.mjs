// What an agent does inside a page. It exists only while agents can use the browser. The work itself is done by browser-mcp's own content.js,
// in a world of its own that pages can't see or change.
const READS = ["snapshot", "wait", "console", "page_text", "look", "spot"], data = name => Services.cpmm.sharedData.get("traevl:" + name)
let hook = null // browser-mcp's page-hook.js: records what a page logs and answers its dialogs while an agent works
const script = (code, more) => ChromeUtils.compileScript("data:text/javascript;charset=utf-8," + encodeURIComponent(code), more)
export class TraevlAgentChild extends JSWindowActorChild {
    calls = new Set
    get mine() { return !!data("agents")?.has(this.browsingContext?.browserId) }
    handleEvent(e) {
        if (e.type === "pagehide") { for (const go of this.calls) go(null); return } // kept for the way back perhaps, but nobody waits for it
        if (e.type === "DOMDocElementInserted") { if (this.mine && data("hook")) this.document.blockParsing(this.hooked()); return }
        // a dialog for choosing files would land in front of the user, who is somewhere else
        const t = e.composedTarget; if (t?.localName === "input" && t.type === "file" && data("behind")?.has(this.browsingContext.browserId)) e.preventDefault()
    }
    async hooked() { const w = this.contentWindow; try { (await (hook ??= script(data("hook")))).executeInGlobal(w) } catch (e) { Cu.reportError(e) } } // does nothing where it already is
    /** The world of content.js, one for each document. */
    async own() {
        const d = this.document, w = this.contentWindow; if (this.did === d) return this.box; await this.hooked(); if (this.document !== d || this.did === d) return this.box
        const box = Cu.Sandbox([d.nodePrincipal], { sandboxPrototype: w, sameZoneAs: w, wantXrays: true, sandboxName: "agent" })
        Cu.exportFunction(e => !!e.hasBeenTypePassword, box, { defineAs: "wasSecret" })
        // what a field holds can become its name, also a password that the page shows. Only this world sees the empty one.
        Cu.evalInSandbox(`{ const input = HTMLInputElement.prototype, value = Object.getOwnPropertyDescriptor(input, "value"); globalThis.hide = true
            Object.defineProperty(input, "value", { ...value, get() { return hide && (this.type === "password" || wasSecret(this)) ? "" : value.get.call(this) } })
            globalThis.browser = { runtime: { onMessage: { addListener: f => { globalThis.handle = f } } } }
            globalThis.begin = (text, back) => { const m = JSON.parse(text); hide = m.op !== "type" && m.op !== "fill_form"; if (!handle(m, null, r => back(JSON.stringify(r)))) back(JSON.stringify({ ok: false, error: m.op + " is not supported here" })) } }`, box)
        Cu.evalInSandbox(data("hands"), box, "latest", "content.js", 1); this.did = d; return this.box = box
    }
    /** An answer that a page prepares in its own time. Nothing when the page goes first. */
    later(f) { return new Promise(done => { const go = r => { this.calls.delete(go); done(r) }; this.calls.add(go); f(go) }) }
    async receiveMessage({ name, data: m }) {
        const w = this.contentWindow, d = this.document; if (!w || !d) return null
        if (name === "here") return { url: d.documentURI, w: w.innerWidth, h: w.innerHeight, doc: this.did === d ? this.box.__bmcp?.wrappedJSObject?.doc ?? Cu.evalInSandbox("__bmcp.doc", this.box) : "" }
        if (name === "halt") { if (this.did === d) Cu.evalInSandbox(`__bmcp.off.add(${JSON.stringify(m)})`, this.box); return true }
        if (name === "network") return this.network(w)
        const acts = !READS.includes(m.op), late = () => acts && Date.now() > m.by // a busy page runs this late, perhaps after the user has stopped the job
        if (d.documentURI !== m.at) return { moved: true }
        if (name === "code") {
            let s, v; try { s = await script(m.code, { hasReturnValue: true, filename: "agent" }) } catch (e) { return { error: String(e.message ?? e) } }
            if (this.document !== d) return { moved: true }; if (late()) return { late: true }; try { v = s.executeInGlobal(w, { reportExceptions: false }) } catch (e) { return { error: String(e?.message ?? e) } }
            const box = Cu.Sandbox(w, { sandboxPrototype: w, sameZoneAs: w, wantXrays: false }), say = Cu.evalInSandbox(`(v, back) => { Promise.resolve(v).then(v => JSON.stringify({ v: v === undefined ? "undefined" : v })).then(back, e => back(JSON.stringify({ error: String(e?.message ?? e) }))) }`, box)
            return this.later(go => say(Cu.waiveXrays(v), Cu.exportFunction(t => go(JSON.parse(t)), box)))
        }
        if (name === "mouse") {
            if (late()) return { late: true }; const at = (type, button, clicks) => w.synthesizeMouseEvent(type, m.x, m.y, { identifier: 0, button, buttons: type === "mousedown" ? 1 : 0, clickCount: clicks, modifiers: 0, inputSource: 1 }, { isDOMEventSynthesized: false, isWidgetEventSynthesized: false, isAsyncEnabled: false })
            at("mousemove", 0, 0); if (m.press) { at("mousedown", 0, 1); at("mouseup", 0, 1) } return { ok: true, result: true }
        }
        const box = await this.own(); if (this.document !== d) return { moved: true }; if (late()) return { late: true }
        if (m.p.doc && m.p.doc !== Cu.evalInSandbox("__bmcp.doc", box)) return { moved: true }
        if (acts && m.op !== "scroll" && m.op !== "hover") d.notifyUserGestureActivation() // the agent presses for a person, so a link may open its tab
        return this.later(go => box.begin(JSON.stringify({ ...m.p, op: m.op }), Cu.exportFunction(t => go(JSON.parse(t)), box)))
    }
    /** shortcut: from the page's own timing list, so failed requests and methods are not in it */
    network(w) {
        const p = w.performance; return [...p.getEntriesByType("navigation"), ...p.getEntriesByType("resource")].filter(e => /^https?:/.test(e.name)).map(e => { const u = new URL(e.name); return { time: new Date(p.timeOrigin + e.startTime).toISOString().slice(11, 23), url: u.origin + u.pathname.replace(/;[^/]*/g, "").replace(/[A-Za-z0-9_-]{24,}/g, ":token"), type: e.initiatorType, status: e.responseStatus || undefined, ms: Math.round(e.duration) } })
    }
}

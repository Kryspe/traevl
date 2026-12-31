"use strict"
// The panel at the side: questions about the page. agents.js adds its own part to it.
const AI = ChromeUtils.importESModule("chrome://traevl/content/ai.sys.mjs")
const Ask = window.Ask = {
    part: "", turns: [], url: "", to: "", stop: null, draft: "", parts: {},
    get now() { return AI.current() },
    toggle(part) { this.part === part ? this.hide() : this.show(part) },
    show(part) {
        this.part = part; $("ask").hidden = false; $("ask").style.width = Cfg.v.aiWidth + "px"; this.draw(); $("question")?.focus()
        for (const [id, p] of [["askAi", "ask"], ["agents", "agents"]]) $(id)?.classList.toggle("on", p === part)
        Agents.bar() // a question is in the panel or above the page, not in both
    },
    hide() { if (!this.part) return; const had = $("ask").contains(document.activeElement); this.part = ""; $("ask").hidden = true; $("ask").replaceChildren(); for (const id of ["askAi", "agents"]) $(id)?.classList.remove("on"); if (had) Tabs.active.linkedBrowser.focus(); Agents.bar() },
    about(text) { this.draft = `Explain this: “${text.slice(0, 2000)}”`; this.show("ask") },
    head(...more) {
        const tab = (id, name) => this.parts[id] && btn("", "", () => this.show(id), { text: name + (id === "agents" && this.parts.agents.badge?.() || ""), cls: "q", on: this.part === id }); return make("header", {}, tab("ask", "Ask AI"), tab("agents", "Agents"), make("i"), more, btn("x", "Close", () => this.hide()))
    },
    draw() {
        if (!this.part) return; const edge = make("div", { id: "askEdge" }), had = document.activeElement?.id === "question"
        edge.onpointerdown = d => { edge.setPointerCapture(d.pointerId); const r = $("ask").getBoundingClientRect(); let w = Cfg.v.aiWidth; edge.onpointermove = m => { w = Math.round(Math.max(280, Math.min(700, r.right - m.clientX))); $("ask").style.width = w + "px" }; edge.onpointerup = () => { edge.onpointermove = edge.onpointerup = null; Cfg.set("aiWidth", w) } }
        $("ask").style.setProperty("--talk", Cfg.v.aiFont / 100); $("ask").replaceChildren(edge, ...[this.parts[this.part].draw()].flat().filter(Boolean)); this.parts[this.part].after?.(); if (had) $("question")?.focus()
    },
    changed() { if (this.part) this.draw() },
    /** Another tab or another page: the panel says what it can read now. */
    turned() { const now = `${this.page} ${Tabs.active.url}`; if (now !== this.was) { this.was = now; if (this.part === "ask") this.draw() } },
    // --- asking ---
    get page() { const t = Tabs.active; return !t.home && !t.own && !t.fault },
    forget() { this.stop?.abort(); this.stop = null; this.turns = []; this.changed() },
    async send(text) {
        const q = text.trim(), s = this.now; if (!q || !s || this.stop) return; const t = Tabs.active, read = Cfg.v.aiPage && this.page, url = read ? t.url : "", to = AI.keyOf(s)
        if (url !== this.url || to !== this.to) this.turns = []; this.url = url; this.to = to // another page or another company: what was said so far isn't for them
        const turn = { q, a: "" }, stop = this.stop = new AbortController; this.turns = [...this.turns.filter(x => x.a), turn]; this.draft = ""; this.draw(); let page = "", time = 0
        const show = () => { time = 0; if (turn.at?.isConnected) { turn.at.replaceChildren(pretty(turn.a)); this.follow() } }
        try {
            if (read) { const p = await Tabs.page(t, "text"); page = p?.text ?? ""; if (stop.signal.aborted) return; if (!page.trim()) throw new Error("This page has no text to read.") }
            await AI.ask(s, { url, title: t.title, page, turns: this.turns }, x => { turn.a += x; time ||= setTimeout(show, 80) }, stop.signal) // each time the whole answer is laid out
        } catch (e) { if (!stop.signal.aborted) turn.wrong = e.message }
        finally { clearTimeout(time); turn.done = true; if (this.stop === stop) this.stop = null; if (this.part === "ask" && this.turns.includes(turn)) this.draw() }
    },
    follow() { const l = $("askLog"); if (l && this.near !== false) l.scrollTop = l.scrollHeight },
}
Ask.parts.ask = {
    draw() {
        const s = Ask.now, local = s && AI.isLocal(s), can = Ask.page, settings = () => openPage("settings", "ai")
        if (!s) return [Ask.head(), make("h2", {}, "Connect the AI you like"), make("p", {}, "Ask about the page you are reading. Nothing is sent anywhere until you do."), btn("", "", settings, { text: "Choose an AI", cls: "main" })]
        const pick = make("select", { ariaLabel: "Which AI answers", disabled: !!Ask.stop }, AI.connected().map(x => make("option", { value: x.id, selected: x.id === s.id }, `${AI.shortModel(x.model)} · ${x.name}`))); pick.onchange = () => Cfg.set("aiService", pick.value)
        const log = make("div", { id: "askLog", role: "log" }); log.onscroll = () => { Ask.near = log.scrollHeight - log.scrollTop - log.clientHeight < 40 }
        for (const t of Ask.turns) {
            t.at = make("div", { className: "says" }, t.a ? pretty(t.a) : !t.done ? make("p", { className: "dim" }, local ? "Reading on this computer. The first words can take a minute…" : "Reading…") : ""); log.append(make("div", { className: "mine" }, t.q), t.at)
            if (t.wrong) log.append(make("p", { className: "bad", role: "alert" }, t.wrong), btn("settings", "", settings, { text: "Open AI settings" })); else if (t.done) log.append(t.a ? btn("copy", "", () => { copy(t.at.innerText) }, { text: "Copy", cls: "q" }) : make("p", { className: "dim" }, "Stopped before an answer came."))
        }
        if (!Ask.turns.length) log.append(...(can && Cfg.v.aiPage ? Cfg.v.aiPrompts.split("\n").filter(p => p.trim()).map(p => btn("", "", () => Ask.send(p), { text: p })) : [make("p", { className: "dim" }, can ? "Ask anything. The AI doesn't see the page you are on." : "Ask anything. Open a page first to ask about it.")]))
        const q = make("textarea", { id: "question", value: Ask.draft, placeholder: can && Cfg.v.aiPage ? "Ask about this page" : "Ask anything", rows: 1 }), fit = () => { q.style.height = "auto"; q.style.height = Math.min(140, q.scrollHeight + 2) + "px" }; q.ariaLabel = q.placeholder
        q.oninput = () => { Ask.draft = q.value; fit() }; q.onkeydown = e => { if (e.key === "Escape") return Ask.hide(); if (e.key === "Enter" && !e.isComposing && (Cfg.v.aiEnter ? !e.shiftKey && !e.ctrlKey : e.ctrlKey)) { e.preventDefault(); Ask.send(q.value) } }; this.after = () => { fit(); q.selectionStart = q.value.length; Ask.near = true; Ask.follow() }
        return [Ask.head(btn("plus", "New conversation, forgets this one", () => Ask.forget()), btn("settings", "AI settings", settings)), pick, log, can && lineSwitch("Let it read this page", Cfg.v.aiPage, on => Cfg.set("aiPage", on)),
            make("p", { className: "dim small" }, local ? "Everything stays on this computer." : `Your question${Cfg.v.aiPage && can ? " and the text of this page go" : " goes"} to ${s.to ?? s.url}${/^http:/.test(s.url ?? "") ? ", unencrypted" : ""}.`),
            make("div", { className: "write" }, q, Ask.stop ? btn("player-stop", "Stop", () => { Ask.stop?.abort(); $("question").focus() }, { cls: "main" }) : btn("send", "Send", () => Ask.send(q.value), { cls: "main" }))]
    },
}

"use strict"
// What the user sees of agents: the panel with their jobs, the bar above a page of theirs, the rows above their tabs. The jobs themselves are in jobs.sys.mjs.
const { Hub } = ChromeUtils.importESModule("chrome://traevl/content/jobs.sys.mjs"); window.Hub = Hub
const Agents = window.Agents = {
    boxes: new Map, open: new Set, wish: null, giving: false, // fields that keep what is written in them while everything around them is drawn again; jobs whose steps are shown
    name: key => Hub.find(key)?.name,
    /** For the menu of a tab: take it from the agent, or give it to one. */
    menu(t) {
        if (PRIVATE || !Cfg.v.agent) return []; const job = Hub.find(t.job), jobs = Hub.jobs.filter(j => j.open && j !== job).slice(0, 4)
        return [...(t.job ? [{ name: "Take this tab from the agent", icon: "arrow-back-up", run: () => Hub.take(t) }] : []), ...(t.home || t.own ? [] : jobs.map(j => ({ name: "Give to " + cut(j.name, 34), icon: "robot", run: () => Hub.give(t, j) }))), ...(job || jobs.length ? [null] : [])]
    },
    /** Pause, stop and tidy up. */
    buttons(j) {
        const tabs = j.tabs.length; return make("span", { className: "jobButtons" }, j.open && btn(j.paused ? "player-play" : "player-pause", j.paused ? "Let it go on" : "Pause it", () => j.pause()), j.open && btn("player-stop", "Stop it", () => j.stop()),
            j.phase === "stopped" && !j.here && Hub.present.includes(j.key) && btn("player-play", "Let it use the browser again", () => j.resume()), !j.open && btn("x", tabs ? "Close its tabs" : "Remove from the list", () => tabs ? Hub.closeTabs(j) : Hub.remove(j)))
    },
    /** Stands above the tabs of a job in the sidebar. */
    head(key, row) {
        const j = Hub.find(key); row.className = "group job" + (j?.question ? " needs" : "") + (j?.busy ? " acts" : ""); const name = btn("robot", "", () => Ask.show("agents"), { text: cut(j?.name ?? "Agent", 60), cls: "q" })
        if (j) name.setAttribute("tooltiptext", j.label + (j.doing && j.open ? ": " + j.doing : "")); row.replaceChildren(name, j ? this.buttons(j) : ""); return row
    },
    field(key, hint, send, lines) {
        let f = this.boxes.get(key); if (!f) { this.boxes.set(key, f = make(lines ? "textarea" : "input", { placeholder: hint, ariaLabel: hint, ...(lines && { rows: 2 }) })); f.oninput = () => { f.parentNode?.querySelector(".go")?.toggleAttribute("disabled", !f.value.trim()); if (lines) { f.style.height = "auto"; f.style.height = Math.min(160, f.scrollHeight + 2) + "px" } } }
        f.placeholder = f.ariaLabel = hint; f.onkeydown = e => { if (e.key === "Escape" && lines) return Ask.hide(); if (e.key === "Enter" && !e.isComposing && (!lines || (Cfg.v.aiEnter ? !e.shiftKey && !e.ctrlKey : e.ctrlKey))) { e.preventDefault(); go() } }; const go = () => { const t = f.value.trim(); if (!t) return; f.value = ""; f.style.height = ""; send(t) }
        const b = btn("send", "Send", go, { cls: "go" + (lines ? " main" : "") }); b.disabled = !f.value.trim(); return make("div", { className: "write" }, f, b)
    },
    /** What a job wants to know, and the ways to answer. A click right after it appeared was meant for something else. */
    question(j, bar) {
        const q = j.question, allow = q.kind === "allow", say = text => () => { if (Date.now() - since > 500) q.answer(text) }; q.since ??= Date.now(); const since = q.since, page = q.page?.index >= 0 && q.page !== Tabs.active && q.page
        return make("div", { className: "question", role: "alertdialog", ariaLabel: q.text }, make("p", {}, make("b", {}, q.text)), bar && make("p", { className: "dim small" }, j.name),
            make("div", { className: "ways" }, page && btn("external-link", "", () => { page.window.focus(); page.window.Tabs.pick(page) }, { text: "Show me" }), ...(allow ? [btn("", "", say("no"), { text: "No" }), btn("", "It won't ask for this kind of step on this site again until the job ends", say("always"), { text: "Yes, for this job" }), btn("", "", say("yes"), { text: "Yes", cls: "main" })] : q.options.map(o => btn("", "", say(o), { text: o })))),
            !allow && this.field((bar ? "bar " : "ask ") + j.key, q.options.length ? "Or write your own answer" : "Your answer", t => q.answer(t)))
    },
    /** Above the page: a question of an agent, or a word that the tab in front of the user is an agent's. It belongs to the browser, so no page can draw it, cover it or press its buttons. */
    bar() {
        const box = $("agentBar"); if (!box) return; const asks = Ask.part === "agents" ? null : Hub.asking[0], own = Hub.find(Tabs.active?.job), j = asks ?? (own?.open ? own : null); if (PRIVATE || !j) { box.hidden = true; box.replaceChildren(); return }; const had = document.activeElement
        box.hidden = false; box.classList.toggle("needs", !!asks); box.replaceChildren(...[icon("robot"), asks ? this.question(j, true) : make("p", {}, j.paused ? "It's yours. The agent waits." : `${j.who} works in this tab${j.doing ? " · " + j.doing : ""}`), !asks && btn("", j.paused ? "Let the agent go on from here" : "The agent waits while you do something here", () => j.pause(), { text: j.paused ? "Give it back" : "Take over", cls: j.paused ? "main" : "" }), !asks && btn("player-stop", "", () => j.stop(), { text: "Stop" })].filter(Boolean))
        if (had?.isConnected && box.contains(had)) had.focus()
    },
    card(j, first) {
        const wide = this.open.has(j.key) || first || j.open, c = make("div", { className: "job" + (j.question ? " needs" : "") + (wide ? " wide" : "") }), n = j.steps.length, shown = this.open.has(j.key)
        j.line = make("p", { className: "small " + (j.phase === "failed" ? "bad" : j.question || j.phase === "working" ? "now" : "dim") }); this.line(j)
        c.append(make("header", {}, make("b", {}, j.name), this.buttons(j)), j.line, j.question ? this.question(j) : "", j.answer ? make("div", { className: "says" }, pretty(j.answer, url => /^https?:/.test(url) && Tabs.add(url))) : "")
        if (n) { const b = btn(shown ? "chevron-down" : "chevron-right", "What it did", () => { shown ? this.open.delete(j.key) : this.open.add(j.key); this.draw() }, { text: n === 1 ? "1 step" : n + " steps", cls: "q" }); b.ariaExpanded = shown; c.append(b) }
        if (shown) c.append(make("ol", { className: "steps" }, j.steps.map(s => make("li", { className: s.bad ? "bad" : "" }, make("time", {}, new Date(s.at).toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" })), s.text + (s.site ? " · " + s.site : "")))))
        if (wide && j.here && !j.question && Hub.server) c.append(this.field("more " + j.key, j.phase === "working" ? "Tell it something" : "What next?", t => j.tell(t))); return c
    },
    line(j) { if (j.line) j.line.textContent = j.label + (j.doing && j.open && !j.question ? " · " + j.doing : "") },
    /** Something about a job changed. What happens often only changes its line. */
    changed(j, what) {
        for (const [key, row] of Tabs.heads) if (!j || j.key === key) this.head(key, row); if (what === "busy") return; this.bar(); if (what === "doing") return j.line?.isConnected && this.line(j)
        for (const key of this.boxes.keys()) { const id = key.split(" ").slice(1).join(" "); if (id && !Hub.find(id)) this.boxes.delete(key) } if (Ask.part === "agents") this.time ??= setTimeout(() => { this.time = null; this.draw() }, 60); $("agents")?.classList.toggle("needs", Hub.asking.length > 0)
    },
    draw() { if (Ask.part === "agents") { const l = $("jobs"), at = l?.scrollTop, had = document.activeElement; Ask.draw(); if ($("jobs")) $("jobs").scrollTop = at ?? 0; if (had?.isConnected && had !== document.activeElement && $("ask").contains(had)) had.focus() } },
}
if (!PRIVATE) {
    Ask.parts.agents = {
        badge: () => { const n = Hub.jobs.filter(j => j.phase === "working").length; return n ? ` ${n}` : "" },
        draw() {
            const can = Hub.server && Agents.claude, t = Tabs.active, give = can && !t.home && !t.own && !t.job && /^https?:/.test(t.url), v = Cfg.v, ideas = ["Find three laptops under 20 000 Kč with 32 GB of memory and compare them", "What changed in the last release of Firefox?", "Find a train from Prague to Brno tomorrow morning"]
            const begin = text => { Hub.begin(text, give && Agents.giving ? t : null); Agents.giving = false; Agents.draw(); if ($("jobs")) $("jobs").scrollTop = 0 }
            const list = make("div", { id: "jobs" }, Hub.jobs.map((j, i) => Agents.card(j, !i))); if (!Hub.jobs.length) list.append(make("h2", {}, "Let an agent do it"), make("p", {}, "It works in its own tabs behind yours, signed in where you are. You go on browsing."), ...(can ? ideas.map(i => btn("", "", () => begin(i), { text: i })) : []), make("p", { className: "dim small" }, Hub.status === "connected" ? "The agent in your terminal is connected. Its jobs appear here too." : "Claude Code in a terminal can use this browser as well. Its jobs appear here too."))
            const write = Agents.field("wish", "What should it do?", begin, true); if (can) write.firstChild.id = "question"
            return [Ask.head((Hub.jobs.some(j => j.open) || v.agentPaused) && btn(v.agentPaused ? "player-play" : "player-pause", v.agentPaused ? "Let all agents go on" : "Pause all agents", () => Cfg.set("agentPaused", !v.agentPaused), { on: v.agentPaused }), btn("settings", "Agent settings", () => openPage("settings", "extend"))), list,
                ...(can ? [give && lineSwitch("Give it this tab", Agents.giving, on => { Agents.giving = on }), write, make("p", { className: "dim small" }, { never: "It never asks, also not before it orders, sends or deletes.", risky: "It asks before it pays, sends, deletes or signs in.", sites: "It asks on every new site and before risky steps." }[v.agentAsk] ?? "")] : [make("p", {}, Agents.claude === false ? "To give jobs from here, install Claude Code and sign in to it in a terminal." : Hub.server ? "" : "To give jobs from here, install browser-mcp and start Claude Code with it once.")])]
        },
    }
    Hub.on((j, what) => Agents.changed(j, what), window); addEventListener("activate", () => { Hub.again(); if (Agents.claude === false) look() }); addEventListener("TabSelect", () => { Agents.bar(); Agents.draw() }); addEventListener("TabClose", e => { if (e.detail.tab.job) setTimeout(() => Agents.changed(null)) })
    const look = async () => { Agents.claude = !!await AI.findProgram("claude"); Agents.draw() }; addEventListener("load", () => { look(); Hub.start() }, { once: true })
}

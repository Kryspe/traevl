import QtQuick
import QtWebEngine
import browser

// Lets AI agents use the browser through browser-mcp. It answers the same requests as its extension and in the same
// way: what happens inside a page is done by the extension's own content.js. Made only while the setting is on.
// Each agent sees and touches only the tabs of its own job, see Job.qml.
Item {
    id: agent
    required property var agents
    property var job: null             // set when this connection belongs to one job that was given here
    readonly property var win: agents.win
    property string status: "waiting"
    readonly property bool connected: status === "connected"
    readonly property bool paused: Cfg.v.agentPaused
    readonly property string explained: ({
        missing: "browser-mcp isn't on this computer yet.",
        waiting: "Ready. No agent is running now.",
        connected: paused ? "An agent is connected, but you paused it. The button is in the Agents panel." : "An agent is connected.",
        refused: "An older browser-mcp is running and doesn't know this browser. Close the agent and start it again.",
        stranger: "Something else than your browser-mcp answers at its address, so nothing was sent to it."
    })[status]

    AgentLink {
        id: link
        onChanged: status => agent.status = status
        onAsked: request => agent.run(JSON.parse(request))
        onTold: news => { const m = JSON.parse(news); if (m.t !== "sessions") agent.callOff(m.id); else if (!agent.job) agent.agents.sessions(m.ids ?? []) }
    }
    onConnectedChanged: if (!connected) { Object.keys(calls).forEach(callOff); if (!job) agents.sessions([]) }   // nobody waits for the answers any more
    Component.onCompleted: if (!job) link.start(0)
    function begin(port) { link.start(port) }
    function source(name) { return link.source(name) }
    function server() { return link.server() }
    // it gives up where there is no browser-mcp, and looks again when the user comes back to the window
    Connections { target: agent.win; function onActiveChanged() { if (!agent.job && agent.win.anyActive() && agent.status === "missing") { agent.status = "waiting"; link.start(0) } } }

    // --- requests ---
    readonly property var inTab: ["snapshot", "click", "type", "press", "scroll", "hover", "drag", "wait", "screenshot", "eval", "go", "console", "network", "page_text", "select_option", "set_checked", "fill_form", "upload", "trusted"]
    readonly property var reading: ["snapshot", "eval", "screenshot", "wait", "console", "network", "page_text"]
    readonly property var touching: ["click", "type", "press", "select_option", "set_checked", "drag", "upload", "hover", "trusted"]
    property var calls: ({})           // requests under way: the number, whether it was called off, and how to end its waiting

    function run(m) {
        const p = m.params ?? {}, began = Date.now(), j = job ?? agents.jobOf(m.from), call = calls[m.id] = { id: m.id, job: j, p, method: m.method, off: false, end: null, frames: [] }
        p.call = m.id   // so that what runs in the page can be called off there too
        let target = {}
        let over = false
        const answer = reply => { if (over) return; over = true; j.busy--; if (calls[m.id] === call) delete calls[m.id]; if (!call.off) link.answer(JSON.stringify(Object.assign({ t: "res", id: m.id, ms: Date.now() - began }, reply))) }
        j.busy++
        Promise.resolve().then(() => ready(call, j)).then(() => {
            if (!Object.prototype.hasOwnProperty.call(tools, m.method)) throw new Error(m.method + " is not supported in this browser")
            if (p.job && !j.here) { j.name = p.job; agents.keep() }
            guard(m.method, p, j)
            return touching.includes(m.method) || m.method === "fill_form" ? inspect(m.method, p) : {}
        }).then(seen => {
            target = seen
            p.doc = seen.doc   // what follows is meant for this document, not for the next one
            j.doing = words(m.method, p, target)[0] || j.doing
            return allowed(call, m, p, j, target)
        }).then(() => ready(call, j)).then(() => {   // paused or taken back while the user was asked?
            if (p.tabId) mine(p.tabId, j)
            return tools[m.method](p, j, call)
        }).then(result => {
            if (reading.includes(m.method) && at(p.tabId) >= 0) mine(p.tabId, j), refuse(tab(p.tabId).address)   // it may have moved meanwhile, or belong to somebody else
            answer({ ok: true, result })
            const step = p.changes ? "" : (m.method === "open" || m.method === "navigate") && result?.title ? `Opened “${result.title.slice(0, 60)}”` : words(m.method, p, target)[1]
            if (step) j.note(step, p.tabId && at(p.tabId) >= 0 ? tab(p.tabId).address : p.url ?? result?.url ?? "")
        }).catch(e => {
            const why = String(e?.message ?? e)
            if (/^(Type|Reference|Range)Error/.test(String(e))) console.warn("agent:", m.method, e, e.stack)   // a mistake of ours
            answer({ ok: false, error: { message: why } })
            if (words(m.method, p, target)[0] && words(m.method, p, target)[1] && !reading.includes(m.method)) j.note(`${words(m.method, p, target)[0]}: ${why.split("\n")[0].slice(0, 140)}`, p.url ?? "", true)
        })
    }
    /// What a step would touch, and on which document.
    function inspect(method, p) { return ask("look", Object.assign({}, p, { act: method, files: undefined }, method === "trusted" ? { act: "click", text: p.locText } : {})) }
    function goesOn(call, j) {
        if (call.off) throw new Error("called off")
        if (j.phase === "stopped") throw new Error("the user stopped this job in the browser. Do nothing more in it and tell them what is done and what isn't. They can allow it again with the button next to its tabs")
        if (!j.open) throw new Error("this job has ended")
    }
    /// While the user has paused the job its request waits, and so does the agent.
    function ready(call, j) {
        goesOn(call, j)
        if (agents.free(j)) return
        link.answer(JSON.stringify({ t: "hold", id: call.id }))
        return agents.hold(j, call).then(() => goesOn(call, j))
    }
    function wait(call, j, question) {
        goesOn(call, j)
        link.answer(JSON.stringify({ t: "hold", id: call.id }))
        return agents.ask(j, question, call).then(text => { goesOn(call, j); if (text === null) throw new Error("called off"); return text })
    }
    function callOff(id) { const call = calls[id]; if (call) { call.off = true; halt(call); call.end?.() } }
    /// Also what is under way inside a page, such as the pointer that is still moving to a button.
    function halt(call) {
        const i = ["open", "navigate", "go"].includes(call.method) && call.p.tabId ? at(call.p.tabId) : -1
        if (i >= 0 && win.pageAt(i).loading && win.pageAt(i).going === call.id) win.pageAt(i).stop()   // not what a later request loads there
        for (const f of call.frames) if (f.isValid) f.runJavaScript(`globalThis.__bmcp?.off?.add(${JSON.stringify(call.id)})`, apart, () => {})
    }
    Connections {
        target: agent.agents
        function onHalted(j, page) { for (const id in agent.calls) { const c = agent.calls[id]; if ((!j || c.job === j) && (!page || agent.idOf(page) === c.p.tabId)) agent.halt(c) } }
    }
    /// Right before something happens in a page. Between the last check and this one the user can have changed their mind.
    function still(p, op) {
        const call = calls[p.call]
        if (!call) throw new Error("called off")
        goesOn(call, call.job)
        mine(p.tabId, call.job)
        if (!agents.free(call.job) && !reading.includes(op) && op !== "look" && op !== "spot") throw new Error("the user has just paused this job, so this wasn't done. Do it again: it waits until they go on")
        return call
    }

    // What a step is called, while it happens and afterwards. Texts that were typed stay out: this is kept.
    function words(method, p, target) {
        const what = target?.label ? `“${target.label.length > 50 ? target.label.slice(0, 49) + "…" : target.label}”` : "a part of the page"
        const site = Store.honest(p.url ?? "").replace(/^\w+:\/\/(www\.)?|[/?#].*$/g, "")
        return ({ open: ["Opening " + site, "Opened " + site], navigate: ["Going to " + site, "Went to " + site], go: ["Going " + p.action, p.action === "reload" ? "Loaded the page again" : "Went " + p.action],
            snapshot: ["Reading the page", "Read the page"], page_text: ["Reading the page", "Read the page"], screenshot: ["Looking at the page", "Looked at the page"], wait: ["Waiting for the page", ""],
            click: ["Pressing " + what, "Pressed " + what], trusted: ["Pressing " + what, "Pressed " + what], type: ["Writing into " + what, "Wrote into " + what], press: [`Pressing ${p.key}`, `Pressed ${p.key}`], select_option: ["Choosing in " + what, "Chose in " + what],
            set_checked: ["Setting " + what, "Set " + what], fill_form: ["Filling in a form", "Filled in a form"], drag: ["Moving " + what, "Moved " + what], upload: ["Giving the page a file", "Gave the page " + (p.files ?? []).map(f => f.name).join(", ")],
            eval: ["Running code on the page", "Ran code on the page"], close: ["", "Closed a tab"], activate: ["", "Showed you a tab"], ask_user: ["", "Asked: " + p.question], history: p.action === "delete" ? ["Deleting from your history", "Deleted from your history"] : ["Looking into your history", "Looked into your history"],
            bookmarks: [p.action === "remove" ? "Removing a bookmark" : "Looking into your bookmarks", p.action === "add" ? "Added a bookmark" : p.action === "remove" ? "Removed a bookmark" : "Looked into your bookmarks"] })[method] ?? ["", ""]
    }

    // --- may it? ---
    /// Asks the user first where their settings say so. The page can't see the question and can't answer it.
    function allowed(call, m, p, j, target) {
        if (Cfg.v.agentAsk === "never") return
        const outer = inTab.includes(m.method) ? tab(p.tabId).address : ""
        // a part of the page can belong to somebody else, and then it is they who get it
        const address = p.url ?? (/^https?:/.test(target?.from ?? "") ? target.from : outer), site = win.hostOf(address), inside = outer && !p.url && win.hostOf(outer) !== site ? ` (a part of ${win.hostOf(outer)})` : ""
        const fills = m.method === "type" || m.method === "fill_form", what = words(m.method, p, target)[0]
        const kind = ["remove", "delete"].includes(p.action) ? "remove" : m.method === "eval" ? "code" : m.method === "upload" ? "file" : target?.risk || (target?.card && fills ? "card" : target?.secret && (fills || target.submits) ? "secret" : target?.post && target.submits ? "form" : "")
        const steps = []
        if (Cfg.v.agentAsk === "sites" && site && !j.sites.includes(site)) steps.push([site, `Work on ${site}?`])
        if (kind) steps.push([kind + " " + site, `${({ pay: "Pay or order", send: "Send or publish", remove: "Delete", access: "Give access", code: "Run its own code", file: `Hand over ${(p.files ?? []).map(f => f.name).join(", ")}`, card: "Fill in a payment card", secret: "Sign in", form: "Send this form" })[kind]}${site ? " on " + site + inside : ""}? ${kind === "code" || kind === "file" ? "" : what + "."}`.trim()])
        return steps.filter(s => !j.sites.includes(s[0])).reduce((before, [right, text]) => before.then(() => wait(call, j, { kind: "allow", text, page: p.tabId && at(p.tabId) >= 0 ? tab(p.tabId) : null })).then(answer => {
            j.note(`${text} You said ${answer === "no" ? "no" : "yes"}`, address)
            if (answer === "no") throw new Error("the user said no to this step. Don't try to reach it another way: go on without it, or end and say what is missing")
            if (answer === "always") j.sites = [...j.sites, right]
            // the page had time to change what the yes was for
            if (touching.includes(m.method)) return inspect(m.method, p).then(now => { if (now.label !== target.label || now.risk !== target.risk) throw new Error("the page changed while the user was asked: look again") })
        }), Promise.resolve())
    }
    function covered(address) { return link.blocked(Cfg.v.agentBlocked, address) }
    function refuse(address) {
        const b = covered(address)
        if (b) throw new Error(`blocked: ${b} is on the user's blocked-sites list. Do not work around this; tell the user`)
    }
    function guard(method, p, j) {
        if (method === "eval" && !Cfg.v.agentEval) throw new Error("eval is turned off in the browser's settings")
        if (inTab.includes(method) || p.tabId || (method === "navigate" || method === "open" && p.newTab === false) && own(j).length) {
            const page = mine(p.tabId, j)
            p.tabId = idOf(page)   // exactly the tab that was checked, even if another one becomes the last used
            j.page = page
            if (method !== "close" && method !== "navigate" && method !== "open") refuse(page.address)
            if (inTab.includes(method)) page.peek()
        }
        if (p.url) {
            if (method !== "history" && !link.web(p.url)) throw new Error("only full http(s) URLs are allowed here, for example https://example.com (no file:, javascript:, data:, about: or scheme-less text)")
            refuse(p.url)
        }
    }

    // --- tabs ---
    function idOf(page) { if (!page.agentId) page.agentId = ++win.agentIds; return page.agentId }
    function at(id) { for (let i = 0; i < win.tabs.count; i++) if (idOf(win.pageAt(i)) === id) return i; return -1 }
    function tab(id) {
        const i = at(id)
        if (i < 0) throw new Error(`no tab with id ${id}: call tabs to list the current ids`)
        return win.pageAt(i)
    }
    function own(j) { const list = []; for (let i = 0; i < win.tabs.count; i++) if (win.pageAt(i).job === j.key) list.push(win.pageAt(i)); return list }
    function lastOf(j) { const list = own(j); return list.includes(j.page) ? j.page : list[list.length - 1] }
    /// The tab with this id, or the one it used last. Only tabs of its own job.
    function mine(id, j) {
        const page = id ? own(j).find(o => idOf(o) === id) : lastOf(j)
        if (page) return page
        throw new Error(id ? `tab ${id} isn't one of yours: call tabs to list them. The user can give you one of theirs with a right click on it` : "you have no tab yet: use open. The user can also give you one of theirs with a right click on it")
    }
    function brief(page) {
        const j = agents.find(page.job), id = idOf(page), active = !!j && page === lastOf(j), watched = page === win.view || undefined
        return covered(page.address) ? { id, title: "[blocked site]", url: "[blocked]", active } : { id, title: page.title || (page.home ? "New tab" : win.tabs.get(page.index).title), url: page.address || "about:blank", active, watched,
            problem: page.crashed ? "this page has crashed" : page.badCert ? "not opened: this site can't be trusted" : page.broken ? "this page couldn't be loaded" : page.loading ? "still loading: use wait before you go on" : undefined }
    }

    // --- waiting ---
    property var waits: []
    Timer { interval: 40; repeat: true; running: agent.waits.length > 0; onTriggered: agent.look() }
    function look() {
        const now = Date.now(), over = waits.filter(w => now > w.end || w.test())
        if (over.length) { waits = waits.filter(w => !over.includes(w)); over.forEach(w => w.go()) }
    }
    function until(test, ms) { return new Promise(go => { waits = [...waits, { test, end: Date.now() + ms, go }] }) }
    function sleep(ms) { return until(() => false, ms) }
    function loaded(id, ms) { return until(() => at(id) < 0 || !tab(id).loading, ms) }
    /// What an action led to: a page that starts loading within 200 ms is waited for.
    function after(id, result, patience) {
        const page = at(id) < 0 ? null : tab(id), key = page?.job, j = page && agents.find(key)
        return sleep(200).then(() => loaded(id, patience ?? 10000)).then(() => {
            // only what this very page opened: another action of the job may be waiting for its own
            if (page?.stayed) { page.stayed = false; throw new Error("the page didn't let go: the user has been on this tab and something written there isn't saved. Leave it as it is, go on in another tab and tell them") }
            const fresh = (j?.fresh ?? []).filter(o => o.from === page && own(j).includes(o.tab)).map(o => o.tab)
            if (j) j.fresh = j.fresh.filter(o => o.from !== page)
            const gone = at(id) < 0 ? { closed: true } : tab(id).job !== key ? { taken: "the user has this tab now" } : null
            return Object.assign({}, result, { tab: gone ?? brief(tab(id)) }, fresh.length ? { opened: fresh.map(brief) } : {})
        })
    }

    // --- inside a page ---
    readonly property int apart: WebEngineScript.ApplicationWorld   // pages can't see or change what runs there
    /// The pages inside a page: card fields, sign-ins, editors. Small ones only count and measure.
    function partsOf(id) {
        const all = []
        const walk = frame => { for (const f of frame.children) { if (f.size.width >= 40 && f.size.height >= 14 && /^(https?|about):/.test(f.url.toString()) && !covered(f.url.toString())) all.push(f); walk(f) } }
        walk(tab(id).mainFrame)
        return all
    }
    /// `does`: it may have happened although no answer came.
    function inPage(id, code, world, part, does) {
        let answer, came = false
        // through the frame: the same call on the view crashes when the tab closes before the answer
        const frame = part ?? tab(id).mainFrame
        frame.runJavaScript(code, world ?? apart, r => { answer = r; came = true; look() })
        return until(() => came || at(id) < 0 || !frame.isValid, 10000).then(() => {
            if (!came) throw new Error(does ? "the page has stopped answering. This step may have been done all the same: look at the page before you do it again" : "the page did not answer (closed, busy or still loading): try again")
            return answer
        })
    }
    /// The address that the document itself reports, once it is awake and allowed. The tab's own may already be the next one.
    function where(id) {
        const page = tab(id)
        if (page.home) throw new Error("this tab is empty: use navigate")
        if (page.crashed) throw new Error("this page has crashed: use go with reload")
        const gone = page.lifecycleState === WebEngineView.LifecycleState.Discarded || !page.url.toString()
        page.wake()
        page.peek()   // hidden tabs are paused and can't answer
        return (gone ? sleep(300).then(() => loaded(id, 20000)) : Promise.resolve()).then(() => inPage(id, "location.href")).then(address => {
            if (!link.web(String(address))) throw new Error("cannot run on this page: only http and https pages are open to agents")
            refuse(address)
            return address
        })
    }
    property int count: 0
    readonly property string box: `globalThis[Symbol.for("bmcp.out")]`
    /// Collects an answer that the page prepares in its own time. Nothing when the page is gone.
    function take(id, n, world, end, part) {
        return inPage(id, `(o => { const r = o?.[${n}]; if (r) delete o[${n}]; return o ? r ?? "" : null })(${box})`, world, part).then(r => {
            if (typeof r !== "string") return null
            if (r) return JSON.parse(r)
            if (Date.now() > end) throw new Error("the page did not finish in time")
            return sleep(40).then(() => take(id, n, world, end, part))
        })
    }
    function ask(op, p, inside) {
        const id = p.tabId, n = ++count, part = inside ?? partWith(p)
        return where(id).then(address => part ? inPage(id, "location.href", apart, part).then(own => { refuse(String(own)); return own }) : address).then(address => {
            const frame = part ?? tab(id).mainFrame
            const call = still(p, op), acts = !reading.includes(op) && op !== "look" && op !== "spot"
            tab(id).stayed = false
            call.frames.push(frame)
            frame.runJavaScript(link.source("page-hook.js"), WebEngineScript.MainWorld)   // does nothing where it already is
            // a busy page runs this late, perhaps after the user has stopped the job. Then it does nothing, and it is asked again
            const run = tries => { still(p, op); return inPage(id, `(() => {
                if (Date.now() > ${acts ? Date.now() + 1000 : "Infinity"}) return "late"
                if (location.href !== ${JSON.stringify(address)}) return false
                const out = ${box} ??= {}
                out.hide = ${!["type", "fill_form"].includes(op)}
                if (!globalThis.__bmcp) {
                    // content.js uses what a field holds as its name, also a password. Only our world sees the empty one
                    const input = HTMLInputElement.prototype, value = Object.getOwnPropertyDescriptor(input, "value")
                    Object.defineProperty(input, "value", { ...value, get() { return out.hide && (this.type === "password" || globalThis.logins?.isPassword(this)) ? "" : value.get.call(this) } })
                    globalThis.browser = { runtime: { onMessage: { addListener: f => { out.run = f } } } };
                    ${link.source("content.js")}
                }
                if (${JSON.stringify(p.doc ?? "")} && ${JSON.stringify(p.doc ?? "")} !== globalThis.__bmcp.doc) return false
                out.run(${JSON.stringify(Object.assign({}, p, { op, who: agents.find(tab(id).job)?.who, unseen: tab(id) !== win.view }))}, null, r => { out[${n}] = JSON.stringify(r) })
                return true
            })()`, apart, part, acts).then(ran => {
                if (ran !== "late") return ran
                if (tries >= 5) throw new Error("the page is too busy, so nothing was done: try again in a moment")
                return run(tries + 1)
            }) }
            return run(0)
        }).then(ran => {
            if (!ran) throw new Error("the page changed at that moment: take a new snapshot and try again")
            return take(id, n, apart, Date.now() + 43000, part)
        }).then(r => {
            if (r) { if (!r.ok) throw new Error(r.error); return r.result }
            if (reading.includes(op) || op === "look" || op === "spot") throw new Error("the page went elsewhere before it answered: try again")   // nothing was done yet
            return { done: op, note: "the page went elsewhere at once" }
        })
    }
    /// The part of the page that a ref belongs to, or nothing when it is on the page itself.
    function partWith(p) {
        const from = o => tab(p.tabId).parts[String(o?.ref ?? "").slice(0, 4)]
        const part = from(p.ref ? p : p.fields?.[0])
        if (p.toRef && from({ ref: p.toRef }) !== part) throw new Error("nothing can be dragged from one part of the page into another")
        if (p.fields?.some(f => from(f) !== part)) throw new Error("these fields are in different parts of the page: fill in those of each part with a call of their own")
        if (part && !part.isValid) throw new Error("stale ref: that part of the page is gone, take a new snapshot")
        return part
    }
    /// The page as text, and after it the parts that are pages of their own.
    function read(p) {
        const most = p.maxChars ?? 20000
        return ask("snapshot", p).then(text => {
            const page = tab(p.tabId), all = partsOf(p.tabId), parts = all.slice(0, 12), known = {}
            for (const letters of Object.keys(page.parts)) if (page.parts[letters].isValid) known[letters] = page.parts[letters]
            return inPage(p.tabId, "globalThis.__bmcp?.doc").then(own => Promise.all(parts.map(part => ask("snapshot", Object.assign({}, p, { maxChars: Math.max(1000, Math.min(most - text.length, 6000)) }), part)
                .then(inside => inPage(p.tabId, "globalThis.__bmcp.doc", apart, part).then(doc => {
                    if (doc === own || known[doc] && known[doc] !== part) return null   // the same letters by chance: leave it out rather than mix them up
                    known[doc] = part
                    return { inside: inside.replace(/^url: [^]*?\n\n/, "").replace(/^now at .*\n/, "").trim(), host: win.hostOf(part.url.toString()) } })).catch(() => null))))
            .then(got => {
                page.parts = known
                const news = got.filter(a => a?.inside && !/^nothing (new on the page|matches)/.test(a.inside))
                if (!news.length) return text
                return text.replace(/^nothing new on the page/m, "nothing new on the page itself") + news.map(a => `\n--- a part of this page${a.host ? ", from " + a.host : ""} ---\n${a.inside}`).join("") + (all.length > parts.length ? `\n--- ${all.length - parts.length} more parts of this page are not shown ---` : "")
            })
        })
    }
    /// A real mouse, for menus and buttons that take no other.
    function mouse(p, press) {
        if (partWith(p)) throw new Error("real clicks don't reach into this part of the page: use click")
        return ask("spot", p).then(s => {
            still(p, "click")
            if (press && s.covered) throw new Error("a real click can't hit it: " + s.covered)
            const page = tab(p.tabId), by = page.zoomFactor
            if (!win.blocker.realMouse(page, s.x * by, s.y * by, press)) throw new Error("the page takes no mouse now: use click")
            return { [press ? "clicked" : "hovered"]: s.what }
        })
    }
    /// Until it shows up on the page or in one of its parts, also when the page changes meanwhile.
    function await_(p) {
        const began = Date.now(), end = began + Math.min(p.timeoutMs || 10000, 40000), once = Object.assign({}, p, { timeoutMs: 1 })
        const round = () => Promise.all([null, ...partsOf((still(p, "wait"), p.tabId))].map(part => ask("wait", once, part).catch(e => ({ found: false, why: part ? "" : e.message })))).then(all => {
            const found = all.some(a => a.found), why = all[0].why ?? ""
            if (!found && (at(p.tabId) < 0 || /^(invalid selector|give text|blocked)/.test(why) || why && Date.now() > end)) throw new Error(why || "the tab was closed")
            return found || Date.now() > end ? { found, waitedMs: Date.now() - began } : sleep(why ? 200 : 0).then(round)
        })
        return round()
    }
    /// For the start of a script that acts: a busy page runs it late, perhaps after the user has stopped the job.
    function lateness() { return `Date.now() > ${Date.now() + 1000}` }
    readonly property string tooBusy: "the page is too busy, so nothing was done: try again in a moment"
    function act(op) { return p => ask(op, p).then(r => after(p.tabId, r)) }
    function see(op) { return p => ask(op, p) }

    // --- the tools ---
    readonly property var tools: ({
        tabs: (p, j) => own(j).map(brief),
        open: (p, j) => {
            if (p.tabId) return tools.navigate(p, j)
            if (own(j).length >= 20) throw new Error("20 tabs of this job are open: close those you don't need any more")
            const page = win.openFor(j.key, p.url), id = p.tabId = idOf(page)   // from now on it can be called off
            j.page = page
            page.going = p.call
            page.peek()
            return after(id, {}, 25000).then(r => r.tab)
        },
        navigate: (p, j) => {
            if (!p.tabId) return tools.open(p, j)
            const page = tab(p.tabId)
            if (page === win.view) win.place = ""
            page.peek()
            page.stayed = false
            page.going = p.call
            page.url = p.url
            return after(p.tabId, {}, 25000).then(r => r.tab)
        },
        go: p => {
            const page = tab(p.tabId), by = p.action === "back" ? -1 : 1
            page.stayed = false
            page.going = p.call
            let went = Promise.resolve()
            if (p.action === "reload") { page.crashed = false; page.reload() }
            else if (by < 0 ? page.canBack : page.canAhead) page.step(by < 0 ? -1 : 1)
            else went = where(p.tabId).then(() => { still(p, "go"); return inPage(p.tabId, `${lateness()} ? "late" : history.go(${by})`) }).then(r => { if (r === "late") throw new Error(tooBusy) })   // the engine's own button skips pages that no real click led to
            return went.then(() => after(p.tabId, {})).then(r => r.tab)
        },
        // whoever is in the window goes there on their own: what they are typing must not end up on that page
        activate: p => {
            const page = tab(p.tabId)
            if (!win.anyActive()) { win.select(at(p.tabId)); return brief(page) }
            win.pointTo(page)
            return Object.assign(brief(page), { note: "the user is busy in the browser and was asked to look" })
        },
        close: p => {
            const page = tab(p.tabId), done = why => {
                if (why) throw new Error("not closed: the user was on this tab too, and something written there isn't saved. Leave it open and tell them")
                still(p, "close")
                win.closeTab(at(p.tabId))
                return { closed: p.tabId }
            }
            return (page.lent || page.seen) && win.mayObject(page) ? new Promise(go => page.leave("agent", go)).then(done) : done("")
        },
        ask_user: (p, j, call) => {
            const page = p.tabId ? tab(p.tabId) : null
            return wait(call, j, { kind: "ask", text: p.question, options: p.options?.length ? p.options : page ? ["Done", "I can't"] : [], page }).then(answer => ({ answer }))
        },

        snapshot: read, page_text: see("page_text"), console: see("console"), wait: await_, scroll: see("scroll"), hover: p => ask("hover", p).then(r => partWith(p) ? r : mouse(p, false).then(() => sleep(250)).then(() => r, () => r)),
        click: act("click"), type: act("type"), press: act("press"), drag: act("drag"), select_option: act("select_option"), set_checked: act("set_checked"), fill_form: act("fill_form"), upload: act("upload"),

        eval: p => {
            const id = p.tabId, n = ++count, main = WebEngineScript.MainWorld
            return where(id).then(address => { still(p, "code"); return address }).then(address => inPage(id, `(() => {
                if (${lateness()}) return "late"
                if (location.href !== ${JSON.stringify(address)}) return "moved"
                const out = ${box} ??= {}, no = e => { out[${n}] = JSON.stringify({ error: String(e?.message ?? e) }) }
                let v
                try { (0, eval)("0") } catch { return "forbidden" }   // asked apart: the code itself must never run twice
                try { v = (0, eval)(${JSON.stringify(p.code)}) } catch (e) { no(e); return "" }
                Promise.resolve(v).then(v => { out[${n}] = JSON.stringify({ v: v === undefined ? "undefined" : v }) }).catch(no)
                return ""
            })()`, main, undefined, true)).then(r => {
                if (r === "late") throw new Error(tooBusy)
                if (r === "moved") throw new Error("the page changed at that moment: try again")
                // shortcut: a page with a strict policy forbids eval, so the code runs directly and promises are not awaited there
                if (r === "forbidden") {
                    still(p, "code")
                    return inPage(id, `if ((${box} ??= {}).late = ${lateness()}) throw 0;\n${p.code}`, main, undefined, true)
                        .then(v => v !== undefined && v !== null ? { v } : inPage(id, `${box}?.late === true`, main).then(late => { if (late) throw new Error(tooBusy); return { v: "undefined" } }))
                }
                return take(id, n, main, Date.now() + 43000)
            }).then(r => {
                if (!r) throw new Error("no result (the page went elsewhere)")
                if (r.error) throw new Error("eval failed: " + r.error)
                return r.v
            })
        },
        // shortcut: from the page's own timing list, so failed requests and methods are not in it
        network: p => where(p.tabId).then(() => inPage(p.tabId, `JSON.stringify([...performance.getEntriesByType("navigation"), ...performance.getEntriesByType("resource")].filter(e => /^https?:/.test(e.name)).map(e => {
            const u = new URL(e.name)
            return { time: new Date(performance.timeOrigin + e.startTime).toISOString().slice(11, 23), url: u.origin + u.pathname.replace(/;[^/]*/g, "").replace(/[A-Za-z0-9_-]{24,}/g, ":token"),
                type: e.initiatorType, status: e.responseStatus || undefined, ms: Math.round(e.duration) }
        }))`)).then(text => JSON.parse(text || "[]").filter(e => !covered(e.url) && (!p.filter || e.url.includes(p.filter)) && (!p.failedOnly || e.status >= 400)).slice(-(p.limit ?? 100))),

        screenshot: p => {
            const id = p.tabId, scale = p.scale ?? 0.7, file = link.pictureFile(p.format === "png")
            let picture = null
            return where(id).then(() => sleep(350)).then(() => {   // it is drawn behind the user's page, which stays where it is
                still(p, "screenshot")
                const page = tab(id)
                page.grabToImage(result => { picture = result.saveToFile(file) ? link.takePicture(file) : ""; look() }, Qt.size(Math.round(page.width * scale), Math.round(page.height * scale)))
                return until(() => picture !== null, 8000)
            }).then(() => {
                if (!picture) throw new Error("the page could not be drawn: is the browser window visible?")
                return where(id)   // still an allowed page?
            }).then(() => ({ dataUrl: picture }))
        },

        history: p => {
            if (p.action === "delete" && !p.url) throw new Error("delete needs the url of one page")
            if (p.action === "delete") { Lib.setHistory(Lib.history.filter(h => h.url !== p.url)); win.forgetPast(p.url); return { deleted: p.url } }
            const words = (p.query ?? "").toLowerCase().split(/\s+/).filter(w => w), from = p.startTime ? new Date(p.startTime).getTime() : 0
            return Lib.history.filter(h => h.at >= from && words.every(w => (h.title + " " + h.url).toLowerCase().includes(w)) && !covered(h.url))
                .slice(0, p.maxResults ?? 50).map(h => ({ title: h.title, url: h.url, lastVisit: new Date(h.at).toISOString() }))
        },
        bookmarks: p => {   // the address is the id, and a folder is a name
            if (p.action === "add") {
                if (!p.url) throw new Error("add needs url")
                Lib.addMarks([{ url: p.url, title: p.title || p.url, folder: p.parentId ?? "" }])
                return { id: p.url, title: p.title, url: p.url }
            }
            if (p.action === "remove") {
                const mark = Lib.bookmarks.find(b => b.url === p.id && !covered(b.url))
                if (!mark) throw new Error("no bookmark with id " + p.id)
                win.removeMark(mark)
                return { removed: p.id }
            }
            const words = (p.query ?? "").toLowerCase().split(/\s+/).filter(w => w)
            return Lib.bookmarks.filter(b => words.every(w => (b.title + " " + b.url).toLowerCase().includes(w)) && !covered(b.url))
                .slice(0, p.action === "tree" ? 400 : 100).map(b => ({ id: b.url, title: b.title, url: b.url, folder: b.folder || undefined }))
        },
        downloads: (p, j) => {   // only what this job has downloaded: the others are the user's
            if (p.action === "start") throw new Error("starting a download is not supported in this browser: open the page and click its link")
            if (p.action === "cancel") {
                const d = win.downloads.find(d => d.id === p.id && win.fetchedBy[d.id] === j.key && !covered(d.url.toString()))
                if (!d) throw new Error("no download with id " + p.id)
                d.cancel?.()   // one that has ended has nothing to cancel
                return { cancelled: p.id }
            }
            return win.downloads.filter(d => win.fetchedBy[d.id] === j.key && !covered(d.url.toString())).slice(0, p.limit ?? 20).map(d => ({ id: d.id, filename: d.downloadDirectory + "/" + d.downloadFileName, url: d.url.toString(),
                state: d.state === WebEngineDownloadRequest.DownloadCompleted ? "complete" : d.state === WebEngineDownloadRequest.DownloadInProgress ? "in_progress" : "interrupted", bytes: d.receivedBytes, total: d.totalBytes }))
        },
        windows: p => {
            if (p.action === "focus") { const free = !win.anyActive(); if (free) win.come(); return { focused: free || win.active ? 1 : 0 } }     // not away from the window the user works in
            if (p.action && p.action !== "list") throw new Error(p.action + " is not supported: this browser has one window. Use open and close for tabs")
            return [{ id: 1, focused: win.active, state: win.full || win.wide ? "fullscreen" : "normal", tabs: win.tabs.count, incognito: false }]
        },
        trusted: p => {
            if (p.kind !== "click") throw new Error("only the mouse is real for agents in this browser, not the keys, because those are the user's: use type and press")
            return mouse(Object.assign({}, p, { text: p.locText, op: "click" }), true).then(r => after(p.tabId, r))
        },
        cookies: () => { throw new Error("cookies are not open to agents in this browser") },
        reload_extension: () => { throw new Error("there is no extension to reload: this is built into the browser") }
    })
}

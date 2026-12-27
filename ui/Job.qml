import QtQuick
import browser

// One job of an agent: who does it, what it did and what it waits for. The tabs that belong to it carry its key.
Item {
    id: self      // not `job`: the parts have a property of that name
    required property var agents
    property string key
    property string name
    property string who: "Agent"
    property bool here: false          // given in this browser, so its process is ours
    property string phase: "working"   // working, idle, done, failed or stopped
    property bool paused: false
    property var questions: []         // {text, options, kind, page, answer}: it waits for the user
    readonly property var question: questions[0] ?? null
    property string doing              // the step it is at, in plain words
    property real began: Date.now()
    property real ended: 0
    property var talk: []              // [{mine, text}]: what the user wanted and what it answered
    property var page: null            // the tab it used last
    property var fresh: []             // {tab, from, theirs}: tabs that pages opened since its last step, `theirs` when the user did it
    property var sites: []             // hosts and kinds of steps the user allowed for this job
    property int busy: 0
    property bool acting: false
    readonly property alias steps: stepList
    readonly property bool open: phase === "working" || phase === "idle"
    readonly property string label: question ? "Needs you" : paused && open ? "Paused" : ({ working: "Working", idle: "Waiting for its agent", done: "Done", failed: "Didn't finish", stopped: "Stopped" })[phase]
    readonly property string answer: { const last = talk[talk.length - 1]; return last && !last.mine ? last.text : "" }
    ListModel { id: stepList }

    onBusyChanged: if (busy) { acting = true; calm.stop() } else calm.restart()
    Timer { id: calm; interval: 700; onTriggered: self.acting = false }   // so that short work can be seen too
    onPausedChanged: { if (paused) agents.halted(self, null); agents.release() }
    onPhaseChanged: agents.keep()
    onOpenChanged: { if (!open) { agents.halted(self, null); agents.win.takeLent(key); questions.forEach(q => q.answer(null)); paused = false; ended = Date.now(); doing = "" } agents.release() }
    // an agent in a terminal doesn't say when it is done, it only stops coming
    Timer { id: silence; interval: 90000; onTriggered: if (!self.here && self.phase === "working" && !self.busy) { self.phase = "idle"; self.doing = "" } }
    function came() { if (phase === "stopped") return; if (phase !== "working") phase = "working"; silence.restart() }

    function note(text, address, bad) {
        const site = Store.honest(address ?? "").replace(/^\w+:\/\/(www\.)?|[/?#].*$/g, ""), last = stepList.count ? stepList.get(stepList.count - 1) : null
        if (last && last.text === text && last.site === site && !bad) return   // reading the same page again
        stepList.append({ at: Date.now(), text, site, bad: !!bad })
        if (stepList.count > 300) stepList.remove(0)
        agents.keep()
    }

    // --- a job given here ---
    Loader {
        id: engine
        active: false
        sourceComponent: Item {
            property alias worker: worker
            property alias agent: agent
            Agent { id: agent; agents: self.agents; job: self }
            Worker {
                id: worker
                onHeard: event => self.hear(JSON.parse(event))
                onEnded: why => self.over(why)
            }
        }
    }
    property string trouble
    function tell(text) {
        const before = talk
        talk = [...talk, { mine: true, text }]
        if (engine.active && phase === "working") { if (engine.item.worker.say(text)) return }
        trouble = ""
        phase = "working"
        doing = "Starting"
        engine.active = false
        engine.active = true
        const port = engine.item.worker.freePort()
        engine.item.agent.begin(port)
        const past = before.map(t => `<${t.mine ? "user" : "you"}>\n${t.text}\n</${t.mine ? "user" : "you"}>`).join("\n")
        engine.item.worker.start(JSON.stringify({ server: agents.server(), port, model: Cfg.v.agentModel, effort: Cfg.v.agentEffort, files: agents.win.downloadFolder(), system: agents.rules(),
            prompt: past ? `What was said in this job so far. Its tabs are still open.\n${past}\n\nNow the user says:\n${text}` : text }))
    }
    function hear(event) {
        if (!open) return
        if (event.type === "assistant") {
            const said = (event.message?.content ?? []).filter(c => c.type === "text").map(c => c.text).join("\n").trim()
            if (said) doing = said.split("\n")[0].slice(0, 160)
            return
        }
        const text = String(event.result ?? "").trim()
        if (event.subtype === "error_max_turns") trouble = "It used up its 300 steps. Write “go on” to let it continue."
        else if (event.is_error || event.subtype !== "success") trouble = text || "Claude Code gave up."
        else { trouble = ""; talk = [...talk, { mine: false, text: text || "Done." }] }
        engine.item.worker.finish()
    }
    function over(why) {
        if (phase === "working") {
            const failed = trouble || (talk[talk.length - 1]?.mine ? why || "Claude Code ended before it had an answer." : "")
            if (failed) talk = [...talk, { mine: false, text: failed }]
            phase = failed ? "failed" : "done"
            agents.finished(self)
        }
        Qt.callLater(() => { if (!self.open) engine.active = false })
    }
    function stop() { agents.win.haltTabs(key); phase = "stopped"; if (engine.active) engine.item.worker.stop() }
    function resume() { if (!here) phase = "idle" }
}

// What is open and what was closed, kept in the profile so that a start looks like the end before it.
import { Cfg } from "chrome://traevl/content/cfg.sys.mjs"
const lazy = {}
ChromeUtils.defineESModuleGetters(lazy, { DeferredTask: "resource://gre/modules/DeferredTask.sys.mjs", PrivateBrowsingUtils: "resource://gre/modules/PrivateBrowsingUtils.sys.mjs" })
const FILE = PathUtils.join(PathUtils.profileDir, "session.json")
export const windows = () => [...Services.wm.getEnumerator("navigator:browser")].filter(w => w.Tabs?.all.length && !w.closed)
const kept = () => windows().filter(w => !lazy.PrivateBrowsingUtils.isWindowPrivate(w))
let task, ready, over = false
export const Session = {
    closed: [], last: null, next: 1,
    id() { return this.next++ }, // of a tab, for as long as the browser runs
    /** What was open the last time: [{tabs, active, space, box}]. */
    read() {
        return ready ??= IOUtils.readJSON(FILE).catch(async e => { if (e.name !== "NotFoundError") { Cu.reportError(e); await IOUtils.copy(FILE, FILE + ".damaged").catch(() => {}) } return {} }).then(s => {
            this.closed = Array.isArray(s.closed) ? s.closed.filter(c => c?.url) : []
            Services.obs.addObserver(() => { this.save(); over = true }, "quit-application-granted")
            IOUtils.profileBeforeChange.addBlocker("Trævl: what was open", () => writing)
            return Array.isArray(s.windows) ? s.windows.filter(w => Array.isArray(w?.tabs) && w.tabs.length) : []
        })
    },
    collect() { return kept().map(w => w.Tabs.state()) },
    /** Something changed: written a few seconds later, once. */
    touch() { if (!ready || over) return; task ??= new lazy.DeferredTask(() => this.save(), 4000); task.arm() },
    save() {
        if (!ready || over) return
        const now = this.collect(), open = now.length ? now : this.last ?? []; if (now.length) this.last = null
        const all = { windows: Cfg.v.remember ? open : [], closed: Cfg.v.remember ? this.closed.slice(-200) : [] }
        writing = writing.then(() => IOUtils.writeJSON(FILE, all, { tmpPath: FILE + ".new" })).catch(e => Cu.reportError(e))
    },
    /** A window goes. The last one is what the next start shows, the tabs of any other can be opened again. */
    leave(window) {
        if (over || lazy.PrivateBrowsingUtils.isWindowPrivate(window)) return
        const rest = kept().filter(w => w !== window), state = window.Tabs.state()
        if (rest.length) this.closed.push(...state.tabs.filter(t => !t.home && !t.job)); else this.last = [state]
    },
    closing(state) { this.closed.push(state); if (this.closed.length > 1000) this.closed.shift(); this.touch() },
}
let writing = Promise.resolve()

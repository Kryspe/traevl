// How many pictures a second are drawn: as many as the screen shows while the user does something, 60 while they only watch.
import { Cfg } from "chrome://traevl/content/cfg.sys.mjs"
const D = Services.prefs.getDefaultBranch(""), REST = 1500, { setTimeout } = ChromeUtils.importESModule("resource://gre/modules/Timer.sys.mjs")
let now = 0, last = 0, waiting = false, battery = null, hz = 60
const cap = s => s === "120" ? 120 : s === "60" ? 60 : Infinity
export const Pace = {
    get now() { return now },
    top() { return Math.min(hz, cap(Cfg.v.pace), battery && !battery.charging ? cap(Cfg.v.batteryPace) : Infinity) },
    set(n) { if (n !== now) D.setIntPref("layout.frame_rate", now = n) },
    /** Something was pressed, moved or scrolled in this window. */
    // shortcut: a window on another workspace is drawn at the slow pace too, the desktop doesn't tell this engine that nobody sees it
    touch(w) {
        last = Date.now(); if (waiting) return
        const r = w && Cc["@mozilla.org/gfx/screenmanager;1"].getService(Ci.nsIScreenManager).screenForRect(w.screenX, w.screenY, w.outerWidth, w.outerHeight).refreshRate; if (r > 0) hz = r
        this.set(this.top()); if (Cfg.v.pace !== "auto" || now <= 60) return; waiting = true
        const calm = () => { const left = REST - (Date.now() - last); if (left > 0) return setTimeout(calm, left); waiting = false; if (Cfg.v.pace === "auto") this.set(Math.min(60, this.top())) }; setTimeout(calm, REST)
    },
    watch(w) {
        for (const e of ["wheel", "mousemove", "mousedown", "keydown", "touchmove"]) w.addEventListener(e, () => this.touch(w), { capture: true, passive: true, mozSystemGroup: true })
        this.touch(w); if (battery === null) { battery = undefined; w.navigator.getBattery?.().then(b => { battery = b; b.onchargingchange = () => this.touch(); this.touch() }).catch(() => {}) }
    },
}
Cfg.on(c => { if (c.includes("pace") || c.includes("batteryPace")) { waiting = false; Pace.touch() } })

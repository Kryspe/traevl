// How many pictures a second are drawn: as many as the screen shows while the user does something, 60 while they only watch.
import { Cfg } from "chrome://traevl/content/cfg.sys.mjs"
const D = Services.prefs.getDefaultBranch(""), REST = 1500, GLIDE = 5000, // a strong swipe glides that long after the fingers left, and nothing tells us about it
     { setTimeout } = ChromeUtils.importESModule("resource://gre/modules/Timer.sys.mjs")
let now = 0, until = 0, waiting = false, battery = null, hz = 60
const cap = s => s === "120" ? 120 : s === "60" ? 60 : Infinity
export const Pace = {
    get now() { return now },
    top() { return Math.min(hz, cap(Cfg.v.pace), battery && !battery.charging ? cap(Cfg.v.batteryPace) : Infinity) },
    set(n) { if (n !== now) D.setIntPref("layout.frame_rate", now = n) },
    /** Something was pressed, moved or scrolled in this window. */
    // shortcut: a window on another workspace is drawn at the slow pace too, the desktop doesn't tell this engine that nobody sees it
    touch(w, ms = REST) {
        until = Math.max(until, Date.now() + ms); if (waiting) return
        const r = w && Cc["@mozilla.org/gfx/screenmanager;1"].getService(Ci.nsIScreenManager).screenForRect(w.screenX, w.screenY, w.outerWidth, w.outerHeight).refreshRate; if (r > 0) hz = r
        this.set(this.top()); if (Cfg.v.pace !== "auto" || now <= 60) return; waiting = true
        const calm = () => { const left = until - Date.now(); if (left > 0) return setTimeout(calm, left); waiting = false; if (Cfg.v.pace === "auto") this.set(Math.min(60, this.top())) }; setTimeout(calm, ms)
    },
    watch(w) {
        for (const e of ["wheel", "mousemove", "mousedown", "keydown", "touchmove"]) w.addEventListener(e, () => this.touch(w, e === "wheel" ? GLIDE : REST), { capture: true, passive: true, mozSystemGroup: true })
        this.touch(w); if (battery === null) { battery = undefined; w.navigator.getBattery?.().then(b => { battery = b; b.onchargingchange = () => this.touch(); this.touch() }).catch(() => {}) }
    },
}
Cfg.on(c => { if (c.includes("pace") || c.includes("batteryPace")) { waiting = false; Pace.touch() } })

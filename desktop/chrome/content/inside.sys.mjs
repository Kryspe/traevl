// The parts of ours that live beside the pages, in their processes.
import { LinkHandlerChild as FoxLinks } from "resource://traevl-fox/actors/LinkHandlerChild.sys.mjs"
const lazy = {}
ChromeUtils.defineESModuleGetters(lazy, { WebRTCChild: "resource://traevl-fox/actors/WebRTCChild.sys.mjs", FaviconLoader: "resource://traevl-fox/modules/FaviconLoader.sys.mjs" })
/** Firefox's own search for the icon of a page. Only its loader is somewhere else here. */
export class LinkHandlerChild extends FoxLinks { get iconLoader() { return this._iconLoader ??= new lazy.FaviconLoader(this) } }
/** Hands the engine's news about cameras and microphones to Firefox's own helper. */
export class TraevlProcessChild extends JSProcessActorChild { observe(...x) { lazy.WebRTCChild.observe(...x) } }

const wrote = d => {
    for (const e of d.querySelectorAll("textarea, input:not([type=hidden], [type=submit], [type=button], [type=search])")) if (/^(checkbox|radio)$/.test(e.type) ? e.checked !== e.defaultChecked : e.value !== e.defaultValue && e.value.trim()) return true
    const e = d.activeElement; return !!e?.isContentEditable && !!e.textContent.trim()
}
export class TraevlPageChild extends JSWindowActorChild {
    async receiveMessage({ name, data }) {
        const w = this.contentWindow, d = this.document; if (!w || !d) return null
        switch (name) {
            case "state": return { x: w.scrollX, y: w.scrollY, typed: wrote(d) }
            case "scroll": w.scrollTo(...data); return true
            case "rest": if (!!this.rests !== data) { this.rests = data; data ? w.windowUtils.suspendTimeouts() : w.windowUtils.resumeTimeouts() } return true
            case "fields": return Services.env.get("TRAEVL_REPORT") ? [...d.querySelectorAll("input")].map(e => e.value) : null // for the tests
            case "text": return { text: (d.querySelector("body.loaded .moz-reader-content") ?? d.body)?.innerText.slice(0, data || 200000) ?? "", title: d.title, picked: String(w.getSelection() ?? "") }
        }
        return null
    }
}

// Runs in page processes, only while it is turned on: the user's own scripts and styles, and dark pages.
const sheet = (w, css, kind) => w.windowUtils.loadSheetUsingURIString("data:text/css;charset=utf-8," + encodeURIComponent(css), w.windowUtils[kind])
export class TraevlScriptsChild extends JSWindowActorChild {
    handleEvent() {
        const w = this.contentWindow, d = this.document; if (!w || this.did === d) return; this.did = d
        const u = Services.io.newURI(d.documentURI), here = s => (!s.top || w === w.top) && !new MatchPatternSet(s.exclude, { ignorePath: false }).matches(u) && (!s.match.length && !s.include.length || new MatchPatternSet(s.match, { ignorePath: false }).matches(u) || s.include.some(g => new MatchGlob(g).matches(u.spec)))
        for (const s of Services.cpmm.sharedData.get("traevl:scripts") ?? []) {
            if (!here(s)) continue; if (s.css) { sheet(w, s.code, "AUTHOR_SHEET"); continue }
            // in a world of its own: it sees the page, the page doesn't see it. `unsafeWindow` is the page's own world.
            const run = () => { if (!this.contentWindow || this.document !== d) return; const box = Cu.Sandbox(d.nodePrincipal, { sandboxPrototype: w, sandboxName: s.name, wantXrays: true }); Cu.evalInSandbox("const unsafeWindow = window.wrappedJSObject, GM_addStyle = css => { const s = document.createElement('style'); s.textContent = css; (document.head ?? document.documentElement).append(s); return s }", box)
                try { Cu.evalInSandbox(`(() => {${s.code}\n})()`, box, "latest", s.name, 1) } catch (e) { w.console.error(`${s.name}: ${e}`) } }
            if (s.at === "document-start") run(); else if (s.at === "document-idle") w.addEventListener("load", () => w.setTimeout(run, 0), { once: true, mozSystemGroup: true }); else if (d.readyState === "loading") d.addEventListener("DOMContentLoaded", run, { once: true, mozSystemGroup: true }); else run()
        }
    }
}
const INVERT = "invert(1) hue-rotate(180deg) !important", DARK = `:root { filter: invert(.94) hue-rotate(180deg) !important; background-color: #fff !important } img, video, canvas, iframe, embed, object, picture > img, svg image, [style*="background-image"], dialog:modal, :popover-open { filter: ${INVERT} } :fullscreen, :fullscreen * { filter: none !important }`
const light = new Set // hosts found light before: they are turned dark at once, without a flash
/** Pages without a dark version are turned over, pictures and videos back again. */
export class TraevlDarkChild extends JSWindowActorChild {
    handleEvent(e) {
        const w = this.contentWindow, d = this.document; if (!w || !d?.documentElement || this.did === d) return; const h = d.location.host
        if (e.type === "DOMDocElementInserted" ? light.has(h) : this.isLight(w, d)) { this.did = d; light.add(h); sheet(w, DARK, "USER_SHEET") }
    }
    isLight(w, d) {
        for (const n of [d.body, d.documentElement]) { const c = n && w.getComputedStyle(n).backgroundColor.match(/[\d.]+/g)?.map(Number); if (c && (c[3] ?? 1) > 0.5) return c[0] * 0.299 + c[1] * 0.587 + c[2] * 0.114 > 128 }
        return !/dark/.test(w.getComputedStyle(d.documentElement).colorScheme) // nothing painted: the engine's own colour
    }
}

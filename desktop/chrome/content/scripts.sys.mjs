// The user's own scripts and styles: .js and .css files in a folder. The parts that run in pages exist only while there is something to run.
import { Cfg } from "chrome://traevl/content/cfg.sys.mjs"
export const FOLDER = PathUtils.join(PathUtils.profileDir, "scripts")
const actor = (name, events, more = {}) => ({ on: false, set(on) { if (on === this.on) return; this.on = on; on ? ChromeUtils.registerWindowActor(name, { child: { esModuleURI: "chrome://traevl/content/extras.sys.mjs", events }, matches: ["http://*/*", "https://*/*", "file:///*"], allFrames: true, safeForUntrustedWebProcess: true, messageManagerGroups: ["browsers"], ...more }) : ChromeUtils.unregisterWindowActor(name) } })
const run = actor("TraevlScripts", { DOMDocElementInserted: { capture: true } }), dark = actor("TraevlDark", { DOMDocElementInserted: { capture: true }, DOMContentLoaded: {}, pageshow: {} })
/** // @match and the like, from the beginning of the file. */
function read(name, code) {
    const css = name.endsWith(".css"), top = css ? code.match(/^\s*\/\*[\s\S]*?\*\//)?.[0] ?? "" : code.match(/^[\s\S]*?==\/UserScript==/)?.[0] ?? code.slice(0, 2000), all = k => [...top.matchAll(new RegExp(`@${k}[ \\t]+(.+?)[ \\t]*(?:\\*\\/)?$`, "gm"))].map(m => m[1])
    const fits = l => l.filter(p => { try { return new MatchPattern(p) } catch { return false } })
    return { name, css, code, match: fits(all("match")), include: all("include").filter(i => !i.startsWith("/")), exclude: fits(all("exclude-match").concat(all("exclude"))), at: all("run-at")[0] ?? "document-end", top: /@noframes/.test(top) }
}
export async function loadScripts() {
    const list = []
    if (Cfg.v.scripts) for (const p of (await IOUtils.getChildren(FOLDER, { ignoreAbsent: true })).sort()) if (/\.(js|css)$/.test(p)) try { list.push(read(PathUtils.filename(p), await IOUtils.readUTF8(p))) } catch (e) { Cu.reportError(e) }
    Services.ppmm.sharedData.set("traevl:scripts", list); Services.ppmm.sharedData.flush(); run.set(list.length > 0); return list.length
}
Cfg.on(c => { if (c.includes("scripts")) loadScripts(); if (c.includes("forceDark")) dark.set(Cfg.v.forceDark) })
export const start = () => { dark.set(Cfg.v.forceDark); return loadScripts() }

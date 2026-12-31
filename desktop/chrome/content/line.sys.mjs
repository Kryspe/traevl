// The command line: `traevl address…`, `--private`. A second start hands its line to the browser that already runs, and it arrives here too.
import { Session, windows } from "chrome://traevl/content/session.sys.mjs"
import { Subprocess } from "resource://gre/modules/Subprocess.sys.mjs"
import { PrivateBrowsingUtils } from "resource://gre/modules/PrivateBrowsingUtils.sys.mjs"
const OPENS = /^(https?|file):/i, NAME = "@traevl.invalid/line;1", ID = Components.ID("{6b0f7f0e-5a38-4c0b-9d0e-3c1f0a7d5b11}")

/** {urls, hidden}. Any program can start us with any text, so only addresses of sites and files are opened. */
export function read(line) {
    const hidden = line.handleFlag("private", false) || line.handleFlag("private-window", false), urls = []
    for (let i = 0; i < line.length; i++) {
        const a = line.getArgument(i); if (!a || a.startsWith("-")) continue
        if (/^[a-z][a-z\d+.-]*:/i.test(a) && !/^[\w.-]+:\d+(\/|$)/.test(a)) { if (OPENS.test(a)) urls.push(a); continue }
        const file = line.resolveFile(a); if (file?.exists()) urls.push(Services.io.newFileURI(file).spec); else try { urls.push(Services.uriFixup.getFixupURIInfo(a).preferredURI.spec) } catch {}
    }
    return { urls, hidden }
}
const handler = {
    QueryInterface: ChromeUtils.generateQI(["nsICommandLineHandler"]), helpInfo: "",
    handle(line) {
        if (line.state === line.STATE_INITIAL_LAUNCH) return; line.preventDefault = true // the first start has its own way, through the window
        const { urls, hidden } = read(line), all = windows(), normal = all.filter(w => !PrivateBrowsingUtils.isWindowPrivate(w)), last = Services.wm.getMostRecentWindow("navigator:browser"), w = normal.includes(last) ? last : normal.at(-1)
        if (hidden) return void all[0].openWindow({ urls, private: true })
        if (!w) return void all[0].openWindow({ urls, first: true }) // only private ones are open: what was there before comes back
        if (!urls.length) return void w.openWindow({}); urls.forEach((u, i) => w.Tabs.add(u, { active: !i })); w.focus()
    },
}
Components.manager.QueryInterface(Ci.nsIComponentRegistrar).registerFactory(ID, "Trævl", NAME, { createInstance: iid => handler.QueryInterface(iid) }); Services.catMan.addCategoryEntry("command-line-handler", "m-traevl", NAME, false, true)
// Firefox's own are built into the engine. They open the first window, and would open one more for every later line.
for (const { data } of Services.catMan.enumerateCategory("command-line-handler")) if (/@mozilla\.org\/browser\//.test(Services.catMan.getCategoryEntry("command-line-handler", data))) Services.catMan.deleteCategoryEntry("command-line-handler", data, false)

/** The browser that opens links of other programs. The entry in the menu is made by bin/traevl. */
export const Standard = {
    file: "traevl.desktop",
    async settings(...args) { try { const p = await Subprocess.call({ command: await Subprocess.pathSearch("xdg-settings"), arguments: args, stderr: "ignore" }), out = await p.stdout.readString(); return (await p.wait()).exitCode ? null : out.trim() } catch { return null } },
    async is() { return await this.settings("get", "default-web-browser") === this.file },
    async make() {
        const run = PathUtils.join(Services.dirsvc.get("XCurProcD", Ci.nsIFile).path, "bin", "traevl"); try { const p = await Subprocess.call({ command: run, arguments: ["--entry"] }); if ((await p.wait()).exitCode) return false } catch (e) { Cu.reportError(e); return false }
        return await this.settings("set", "default-web-browser", this.file) !== null && this.is()
    },
}

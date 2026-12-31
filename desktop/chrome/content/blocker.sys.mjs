// The ad blocker. "full" is the extension uBlock Origin. "light" is the blocker inside Firefox, a relative of Brave's that Mozilla ships switched off:
// half the time to start and 100 to 200 MB less, but it only stops requests. Empty boxes and ads inside a video player stay.
// shortcut: its lists go in through a setting that Mozilla made for its tests. When an update takes that away, `start` notices and uBlock comes back.
import { Cfg } from "chrome://traevl/content/cfg.sys.mjs"
const lazy = {}; ChromeUtils.defineESModuleGetters(lazy, { AddonManager: "resource://gre/modules/AddonManager.sys.mjs", setTimeout: "resource://gre/modules/Timer.sys.mjs" })
const D = Services.prefs.getDefaultBranch("privacy.trackingprotection.content.protection."), FOLDER = PathUtils.join(PathUtils.profileDir, "blocklists"), UBLOCK = "uBlock0@raymondhill.net"
const LISTS = [["easylist.txt", "https://easylist.to/easylist/easylist.txt"], ["easyprivacy.txt", "https://easylist.to/easylist/easyprivacy.txt"]]
try { const os = Cc["@mozilla.org/intl/ospreferences;1"].getService(Ci.mozIOSPreferences); if ([...os.systemLocales, ...os.regionalPrefsLocales].some(l => /^(cs|sk)\b/.test(l))) LISTS.push(["czech-slovak.txt", "https://easylist-downloads.adblockplus.org/easylistczechslovak.txt"]) } catch (e) { Cu.reportError(e) }
const pause = ms => new Promise(r => lazy.setTimeout(r, ms)), tell = text => Services.wm.getMostRecentWindow("navigator:browser")?.toast?.(text), path = name => PathUtils.join(FOLDER, name)
const service = () => Cc["@mozilla.org/content-classifier-service;1"].getService(Ci.nsIContentClassifierService)
const wake = () => { service(); Cc["@mozilla.org/url-classifier/dbservice;1"].getService(Ci.nsIUrlClassifierDBService) } // the second one has the thread that `blocks` is answered on, and would start with the first page

/** Would a page be kept from asking for this address? */
export async function blocks(url, page = "https://example.com/") {
    const r = await service().probeBlocking({ url, sourceUrl: page, topWindowUrl: page, requestType: "script", privateBrowsing: false, forceThirdPartyToTop: true, isNonRecommendedAddon: false, QueryInterface: ChromeUtils.generateQI(["nsIContentClassifierProbeRequest"]) })
    return r.status === Ci.nsIContentClassifierService.Hit || r.status === Ci.nsIContentClassifierService.ImportantHit
}
async function works(ms) { for (const end = Date.now() + ms; ;) { if (await blocks("https://securepubads.g.doubleclick.net/tag/js/gpt.js").catch(() => false)) return true; if (Date.now() > end) return false; await pause(30) } }
/** Fetches the lists that are missing or older than four days, which is what their authors ask for. The new ones are read at the next start. */
async function fetchLists() {
    await IOUtils.makeDirectory(FOLDER, { ignoreExisting: true })
    for (const [name, url] of LISTS) {
        const had = await IOUtils.stat(path(name)).catch(() => null); if (had && Date.now() - had.lastModified < 4 * 864e5) continue
        const r = await fetch(url, { credentials: "omit", cache: "no-store" }), text = r.ok ? await r.text() : ""; if (!text.startsWith("[Adblock") || text.length < 10000) throw new Error("no list at " + url)
        await IOUtils.writeUTF8(path(name), text, { tmpPath: path(name + ".new") })
    }
}
function light(on) {
    D.setBoolPref("enabled", on); if (!on) return
    // in this order: it reads the lists only when their addresses change while it runs
    D.setStringPref("engines", "test_block"); D.setStringPref("engines.pbmode", "test_block"); wake(); D.setStringPref("test_list_urls", ""); D.setStringPref("test_list_urls", LISTS.map(([name]) => PathUtils.toFileURI(path(name))).join("|"))
}
async function ublock(on) { const a = await lazy.AddonManager.getAddonByID(UBLOCK); if (a && a.userDisabled === on) await (on ? a.enable() : a.disable()) }
/** Never without a blocker: the new one has to work before the other one goes. */
async function change() {
    if (Cfg.v.blocker !== "light") { await ublock(true); light(false); return }
    try { await fetchLists(); light(true); if (!await works(8000)) throw new Error("the light blocker doesn't block") } catch (e) { Cu.reportError(e); back("The light ad blocker couldn't be set up, uBlock stays on"); return }
    await ublock(false); tell("The light ad blocker is on")
}
const back = text => { tell(text); Cfg.set("blocker", "full") } // which calls `change`
let turn = Promise.resolve(); Cfg.on(c => { if (c.includes("blocker")) turn = turn.then(change).catch(e => Cu.reportError(e)) })
/** How long the first page waited for the lists, in ms. */
export let waited = 0
/** Resolves when the first page may load. */
export async function start() {
    if (Cfg.v.blocker !== "light") return
    const from = Date.now(); try { light(true) } catch (e) { Cu.reportError(e) }
    const settle = async ok => { if (ok) await ublock(false); else back("The light ad blocker doesn't work any more, uBlock is back on") } // a new profile starts with uBlock on
    const soon = await works(1500); waited = Date.now() - from; if (soon) settle(true).catch(e => Cu.reportError(e)); else works(10000).then(settle).catch(e => Cu.reportError(e))
    lazy.setTimeout(() => fetchLists().catch(() => {}), 60000) // without a connection the old ones go on
}

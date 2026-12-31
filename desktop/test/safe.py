"""Is the window as well protected as Firefox itself? Pages in a sandbox, sites and extensions in their own processes, only signed extensions."""
import re, sys; from desk import *
PROBE = """
const w = Services.wm.getMostRecentWindow("navigator:browser"), wait = ms => new Promise(r => w.setTimeout(r, ms)); await wait(2500)
const ext = Cu.getGlobalForObject(Services).WebExtensionPolicy.getByID("uBlock0@raymondhill.net").extension, all = await ChromeUtils.requestProcInfo()
w.Tabs.add("http://news.test:" + new URL(Services.env.get("TRAEVL_URL")).port + "/two", { active: false }); await wait(1500)
return { level: Services.prefs.getIntPref("security.sandbox.content.level"), signed: Services.prefs.getBoolPref("xpinstall.signatures.required"), fission: Services.appinfo.fissionAutostart, ext: [ext.remote, ext.remoteType], ours: Services.prefs.getIntPref("extensions.autoDisableScopes"), pages: w.Tabs.all.map(t => [t.linkedBrowser.remoteType, t.linkedBrowser.browsingContext.currentWindowGlobal.osPid]) }
"""
D = Desk({"/": "<title>one</title><iframe src='http://cdn.taboola.com:0/'></iframe>one", "/two": "<title>two</title>two"}, [ROOT / "ext/ublock-origin.xpi"], PROBE); bad = 0
def ok(what, good, more=""):
    global bad; bad += not good; print("ok   " if good else "FAIL ", what, "" if good else more, flush=True)
try:
    r = D.wait(lambda: next((json.loads(x[2]) for x in D.seen if x[0] == "post"), None), 40) or {}; print(r)
    st = [open(f"/proc/{p}/status").read() for _, p in r.get("pages", [])]
    ok("Firefox's sandbox strength", r.get("level") == 6, r.get("level"))
    ok("and it is really on (the kernel filters what a page's process may ask for)", st and all(re.search(r"^Seccomp:\s+2", s, re.M) for s in st), [re.findall(r"^Seccomp.*", s, re.M) for s in st])
    ok("sites run apart from each other", r.get("fission") and all(p[0].startswith("webIsolated=") for p in r["pages"]), r)
    ok("extensions have their own process", r.get("ext") == [True, "extension"], r.get("ext"))
    ok("only signed extensions", r.get("signed") is True)
    ok("our settings win over Firefox's", r.get("ours") == 14, r.get("ours"))
finally:
    if bad: print(*D.said()[:12], *sorted(set(l[:300] for l in D.errors()))[:20], sep="\n")
    D.close()
sys.exit(bad)

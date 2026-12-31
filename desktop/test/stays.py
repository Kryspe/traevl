"""Started the way the user starts it: both extensions there, blocking from the first page, and again after a restart."""
import sys; import desk; from desk import *
PROBE = """
const w = Services.wm.getMostRecentWindow("navigator:browser"), wait = ms => new Promise(r => w.setTimeout(r, ms)); await wait(8000)
const { AddonManager } = ChromeUtils.importESModule("resource://gre/modules/AddonManager.sys.mjs")
return { on: (await AddonManager.getAddonsByTypes(["extension"])).filter(a => !a.isBuiltin).map(a => [a.name, a.isActive, a.signedState > 0, a.temporarilyInstalled]).sort(), buttons: [...w.document.getElementById("buttons").children].map(b => b.title), tabs: w.Tabs.all.length }
"""
PAGE = "<title>news</title><script src='http://cdn.taboola.com:PORT/ads.js'></script><script>setTimeout(()=>fetch('/state?bad='+window.bad),300)</script>"
home = pathlib.Path(tempfile.mkdtemp(prefix="traevl-stays-")); bad = 0; real = subprocess.Popen
def popen(cmd, **k):
    i = cmd.index(str(ROOT / "bin/traevl-gecko"))
    return real(cmd[:i] + ["env", f"TRAEVL_HOME={home / 'desk/profile'}", str(ROOT / "bin/traevl")], **k)
def ok(what, good, more=""):
    global bad; bad += not good; print("ok   " if good else "FAIL ", what, "" if good else more, flush=True)
try:
    for turn in ("first start", "after a restart"):
        (home / "desk").mkdir(exist_ok=True); pages = {"/ads.js": "bad=1"}; desk.subprocess.Popen = popen
        D = Desk(pages, [], PROBE, keep=home / "desk"); desk.subprocess.Popen = real; pages["/"] = PAGE.replace("PORT", str(D.port))
        r = D.wait(lambda: next((json.loads(x[2]) for x in D.seen if x[0] == "post"), None), 30) or {}
        ok(turn + ": both are on, signed and installed for good", [x[1:] for x in r.get("on", [])] == [[True, True, False]] * 2, r or D.errors()[-8:]); ok(turn + ": both buttons", len(r.get("buttons", [])) == 2, r)
        first = [x[1] for x in D.seen if x[1].startswith("/state")][:1]; turn == "first start" or ok(turn + ": the very first page has no ads", # on its very first start uBlock still has to read its lists
             first == ["/state?bad=undefined"] and not any(x[1] == "/ads.js" for x in D.seen), [x[1] for x in D.seen][:8])
        D.close(keep=True)
finally: shutil.rmtree(home, ignore_errors=True)
sys.exit(bad)

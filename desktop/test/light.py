"""The light ad blocker: works from the first page, can be turned off for a site, changes places with uBlock and gives it back when it fails. Nothing leaves the laptop."""
from desk import *
LIST = "[Adblock Plus 2.0]\n! short lists for the test\n" + "||cdn.taboola.com^$third-party\n||securepubads.g.doubleclick.net^\n"
PAGE = "<title>news</title><script src='http://cdn.taboola.com:PORT/ads.js'></script><script>document.title = window.bad ? 'ads' : 'clean'</script>"
XPI = ROOT / "ext/ublock-origin.xpi"; bad = 0
def ok(name, good, got=""):
    global bad; bad += not good; print("ok   " if good else "WRONG", name, "" if good else got, flush=True)
def begin(blocker, lists=True, xpis=(), there=False):
    keep = pathlib.Path(tempfile.mkdtemp(prefix="traevl-light-")); (keep / "profile/blocklists").mkdir(parents=True)
    if lists:
        for n in ("easylist.txt", "easyprivacy.txt", "czech-slovak.txt"): (keep / "profile/blocklists" / n).write_text(LIST)
    if there: (keep / "profile/extensions").mkdir(); shutil.copy(XPI, keep / "profile/extensions/uBlock0@raymondhill.net.xpi") # as bin/traevl does before the first start
    pages = {"/ads.js": "bad=1", "/": "<title>wait</title>"}; d = Desk(pages, xpis, probe=STEER, prefs={"traevl.settings": json.dumps({"welcomed": True, "blocker": blocker})}, keep=keep); pages["/"] = pages["/again"] = PAGE.replace("PORT", str(d.port)); return d
STATE = "const { AddonManager } = ChromeUtils.importESModule('resource://gre/modules/AddonManager.sys.mjs'), u = () => AddonManager.getAddonByID('uBlock0@raymondhill.net'), on = () => Services.prefs.getBoolPref('privacy.trackingprotection.content.protection.enabled'); "
asked = lambda d: sum(s[1] == "/ads.js" for s in d.seen)

d = begin("light") # alone: with uBlock beside it, nobody could tell which of them blocked
try:
    ok("the very first page has no ads", d.js("await until(() => ['ads', 'clean'].includes(title())); return title()", 25) == "clean" and asked(d) == 0, asked(d))
    got = d.js("return ChromeUtils.importESModule('chrome://traevl/content/blocker.sys.mjs').waited"); ok("the first page waits only as long as the lists take", isinstance(got, (int, float)) and got < 1200, got)
    got = d.js("await show('/again'); const { ContentBlockingAllowList: A } = ChromeUtils.importESModule('moz-src:///toolkit/components/antitracking/ContentBlockingAllowList.sys.mjs'), b = Tabs.active.linkedBrowser, r = [title()]; A.add(b); await show('/again'); r.push(title()); A.remove(Tabs.active.linkedBrowser); await show('/again'); r.push(title()); return r"); ok("the lock turns it off for a site, and on again", got == ["clean", "ads", "clean"], got)
finally: d.close()
d = begin("light", there=True)
try:
    got = d.js(STATE + "await until(async () => { const a = await u(); return a && !a.isActive }, 9000); return [on(), (await u())?.isActive]", 15); ok("in a new profile uBlock doesn't run beside it", got == [True, False], got)
    got = d.js(STATE + "Cfg.set('blocker', 'full'); await until(async () => !on() && (await u())?.isActive, 8000); return [on(), (await u())?.isActive]", 15); ok("full: uBlock is on and the light one off", got == [False, True], got)
    got = d.js(STATE + "Cfg.set('blocker', 'light'); await until(async () => on() && !(await u()).isActive, 9000); return [on(), (await u()).isActive, Cfg.v.blocker]", 15); ok("light: uBlock is off and the light one on", got == [True, False, "light"], got)
    got = d.js("openPage('settings', 'privacy'); const q = s => [...Tabs.active.linkedBrowser.contentDocument.querySelectorAll(s)]; await until(() => q('.set b').length); await sleep(300); const names = () => q('.set b').map(b => b.textContent), a = names(); Cfg.set('blocker', 'full'); await sleep(600); return [a.includes('Ad blocker'), a.includes('uBlock Origin'), names().includes('uBlock Origin')]"); ok("the settings show uBlock's row only with the full one", got == [True, False, True], got)
finally: d.close()
d = begin("full", lists=False, xpis=[XPI])
try:
    got = d.js(STATE + "await until(async () => (await u())?.isActive, 9000); Cfg.set('blocker', 'light'); await until(() => Cfg.v.blocker === 'full', 12000); await sleep(400); return [Cfg.v.blocker, on(), (await u())?.isActive, $('toast').textContent.includes('stays on')]", 28); ok("without a connection uBlock stays", got == ["full", False, True, True], got)
finally: d.close()
d = begin("light", lists=False, xpis=[XPI])
try:
    got = d.js(STATE + "await until(async () => (await u())?.isActive, 5000); await (await u()).disable(); await until(async () => Cfg.v.blocker === 'full' && (await u()).isActive && !on(), 16000); return [Cfg.v.blocker, on(), (await u())?.isActive]", 30); ok("when it stops working, uBlock comes back by itself", got == ["full", False, True], got)
finally: d.close()
sys.exit(bool(bad))

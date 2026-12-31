"""Dashlane, the real one from Mozilla's store, not signed in and without a network: does it start, open its popup and its own page, and reach into sign-in forms?"""
import sys; from desk import *
SHOT = sys.argv[1] if len(sys.argv) > 1 else None
FORM = """<title>sign in</title><h1>Sign in</h1><form action=/in method=post><input id=u name=username type=email autocomplete=username placeholder=E-mail> <input id=p name=password type=password autocomplete=current-password> <button>Sign in</button></form>
<script>setTimeout(()=>fetch('/state?extra='+[...document.querySelectorAll('*')].filter(e=>e.localName.includes('-')||[...e.attributes].some(a=>/dashlane|kwimpala|data-dash/i.test(a.name+a.value))).map(e=>e.localName+':'+[...e.attributes].map(a=>a.name).join('+')).slice(0,12).join('|')),6000)</script>"""
PROBE = """
const w = Services.wm.getMostRecentWindow("navigator:browser"), { Tabs } = w, wait = ms => new Promise(r => w.setTimeout(r, ms)), out = {}, id = u => u?.replace(/[0-9a-f]{8}-[0-9a-f-]{27}/, "ID")
await wait(7000)
const p = Cu.getGlobalForObject(Services).WebExtensionPolicy.getByID("jetpack-extension@dashlane.com")
out.background = p?.extension?.backgroundState; out.tabs = Tabs.all.map(t => [id(t.linkedBrowser.currentURI.spec).slice(0, 90), t.linkedBrowser.contentTitle])
Tabs.pick(Tabs.all[0]); Tabs.active.linkedBrowser.reload(); await wait(7500)
const b = [...w.document.getElementById("buttons").children]; out.buttons = b.map(x => [x.title, x.children[1].textContent, x.firstChild.naturalWidth, x.disabled])
b[0]?.click(); await wait(5000)
const q = w.document.getElementById("popup"), pb = q.querySelector("browser"), r = pb?.getBoundingClientRect(); out.popup = [q.state, id(pb?.currentURI.spec), r?.width | 0, r?.height | 0]; out.front = id(Tabs.active.url)
return out
"""
pages = {"/": FORM}
def theirs(D):
    return sorted(set(__import__("re").sub("[0-9a-f]{8}-[0-9a-f-]{27}", "ID", l) for l in D.errors() if "moz-extension://" in l))
F = Desk(pages, [ROOT / "ext/dashlane.xpi"], firefox=True, host="localhost") # what real Firefox says to the same
try: time.sleep(9); usual = theirs(F)
finally: F.close()
print("errors of Dashlane's own in real Firefox:", usual)
D = Desk(pages, [ROOT / "ext/dashlane.xpi"], PROBE, host="localhost"); bad = 0
def ok(what, good, more=""):
    global bad; bad += not good; print("ok   " if good else "FAIL ", what, "" if good else more, flush=True)
try:
    r = D.wait(lambda: next((json.loads(x[2]) for x in D.seen if x[0] == "post" and x[1] == "/report"), None), 45) or {}; print(json.dumps(r))
    if SHOT: D.shot(SHOT)
    ok("its background page runs", r.get("background") == "running", r.get("background"))
    ok("its button is there with an icon", bool(r.get("buttons")) and r["buttons"][0][2] > 0, r)
    # nobody is signed in: then it goes to its sign-up tab where there is one, and closes the popup by itself
    ok("its button leads to a popup with a real size or to its own tab", r.get("popup", [0])[0] == "open" and r["popup"][2] > 100 and r["popup"][3] > 100 or "/vault/index.html" in r.get("front", ""), (r.get("popup"), r.get("front")))
    ok("it opened its sign-up page by itself, like in Firefox", any("/vault/index.html" in t[0] and t[1] == "Dashlane" for t in r.get("tabs", [])), r.get("tabs"))
    new = [l for l in theirs(D) if l not in usual]; ok("no errors in its own code that real Firefox doesn't have", not new, new)
finally:
    if bad: print(*D.said()[:6], *sorted(set(l[:330] for l in D.errors() if "SelectableProfile" not in l and "formatURLPref" not in l))[:25], sep="\n")
    D.close()
sys.exit(bad)

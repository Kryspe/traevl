"""uBlock Origin, the real one from Mozilla's store: does it block, hide and count, and does its popup work?   All pages are ours, nothing leaves the laptop."""
import sys; from desk import *
SHOT = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else None
PAGE = """<title>news</title><h1>News</h1><p>Text of the page</p><div class="ads-banner" id=ad style="height:80px;background:#c33">AD</div>
<script src="/plain.js"></script><script src="http://cdn.taboola.com:PORT/ads.js"></script><script src="http://securepubads.g.doubleclick.net:PORT/pagead/js/adsbygoogle.js"></script>
<script>setTimeout(()=>fetch('/state?ad='+getComputedStyle(ad).display+'&plain='+window.plain+'&bad='+window.bad),2500)</script><a id=blank target=_blank href="/second">second</a>"""
pages = {"/plain.js": "plain=1", "/ads.js": "bad=1", "/pagead/js/adsbygoogle.js": "bad=1", "/second": "<title>second</title><h1>second"}
PROBE = """
const w = Services.wm.getMostRecentWindow("navigator:browser"), { Tabs, Buttons } = w, wait = ms => new Promise(r => w.setTimeout(r, ms)), out = {}
await wait(+Services.env.get("TRAEVL_WAIT") || 6000); Tabs.active.linkedBrowser.reload(); await wait(4000)
const b = [...w.document.getElementById("buttons").children]
out.buttons = b.map(x => [x.title, x.children[1].textContent, !x.children[1].hidden, x.firstChild.naturalWidth])
b[0].click(); await wait(2500)
const p = w.document.getElementById("popup"), pb = p.querySelector("browser"); out.popup = [p.state, pb?.currentURI.spec.replace(/[0-9a-f-]{36}/, "ID"), pb?.getBoundingClientRect().width | 0, pb?.getBoundingClientRect().height | 0]
return out
"""
D = Desk(pages, [ROOT / "ext/ublock-origin.xpi"], PROBE); pages["/"] = PAGE.replace("PORT", str(D.port)); bad = 0
def ok(what, good, more=""):
    global bad; bad += not good; print("ok   " if good else "FAIL ", what, "" if good else more, flush=True)
try:
    r = D.wait(lambda: next((json.loads(x[2]) for x in D.seen if x[0] == "post"), None), 40); print(r)
    if SHOT: D.shot(SHOT)
    states = [x[1] for x in D.seen if x[1].startswith("/state")]; after = states[-1] if states else ""
    n = [i for i, x in enumerate(D.seen) if x[1] == "/"][-1]; asked = [x[1] for x in D.seen[n:]]
    ok("the page itself works", "plain=1" in after, states)
    ok("the ad script never leaves the browser", not {"/pagead/js/adsbygoogle.js", "/ads.js"} & set(asked) and "bad=undefined" in after, asked)
    ok("the empty ad box is hidden", "ad=none" in after, after)
    ok("the button shows how much was blocked", bool(r) and bool(r.get("buttons")) and r["buttons"][0][1] not in ("", "0"), r)
    ok("its popup opens with a real size", bool(r) and r.get("popup", [0])[0] == "open" and r["popup"][2] > 100 and r["popup"][3] > 100, r)
finally:
    if bad: print(*D.said()[:12], *sorted(set(l[:300] for l in D.errors()))[:20], sep="\n")
    D.close()
sys.exit(bad)

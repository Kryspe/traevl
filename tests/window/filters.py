# uBlock's filters: requests, stand-ins, scriptlets, hidden elements, frames, and switching it all off for a site.
from common import *
ANYWAY = (626, 510)
own = """||tracker.localhost^
||standin.localhost^*tag.js$script,redirect=google-analytics_analytics.js
||bad.localhost^$all
*$removeparam=utm_source
main.localhost##.promo
##.late-banner
###general-ad
main.localhost##article:has-text(Sponsored):upward(section)
main.localhost##.odd:matches-css(position: fixed):remove()
main.localhost##+js(set-constant, adsAllowed, true)
frame.localhost##+js(set-constant, adsAllowed, true)
main.localhost##.styled:style(color: rgb(1, 2, 3) !important)"""
page = """<title>start</title><body><div class=promo>PROMO</div><section><article>Sponsored thing</article></section><section id=good><article>News</article></section>
<div class=odd style="position:fixed">ODD</div><p class=styled>styled</p><div id=general-ad>GENERAL</div>
<script>window.adsSeen = window.adsAllowed; window.standin = "none"</script>
<script src="http://standin.localhost:PORT/tag.js" onload="standin=typeof ga === 'function' ? 'loaded' : 'empty'" onerror="standin='failed'"></script>
<iframe src="http://frame.localhost:PORT/frame"></iframe>
<script>let frame = "?"; addEventListener("message", e => frame = e.data)
fetch("http://tracker.localhost:PORT/x").then(() => window.tracked = "came", () => window.tracked = "blocked")
setTimeout(() => { const d = document.createElement("div"); d.className = "late-banner"; d.textContent = "LATE"; document.body.append(d) }, 800)
setTimeout(() => { const gone = s => { const e = document.querySelector(s); return !e || !e.getClientRects().length }
  document.title = [gone(".promo"), gone("article"), !gone("#good"), !document.querySelector(".odd"), gone("#general-ad"), gone(".late-banner"), window.adsSeen === true, standin, tracked, frame,
  getComputedStyle(document.querySelector(".styled")).color === "rgb(1, 2, 3)", location.search].join(" ") }, 2600)</script>"""
P = {}
s = Site(P)
P.update({"/": page.replace("PORT", str(s.port)), "/frame": "<script>parent.postMessage(String(window.adsAllowed), '*')</script>", "/tag.js": "window.real=1", "/x": "x", "/other": "<title>other</title>other"})
r = Rig(int(os.environ.get("RIG_NUMBER", 82)), settings={"welcomed": True, "filterOwn": own})
try:
    home = f"http://main.localhost:{s.port}/"
    r.start(); time.sleep(1); addr(r, home, 4.5)     # new rules need a moment at the start
    title = lambda: json.loads((r.dir / "data/browser/session.json").read_text())[0]["title"]
    want = "true true true true true true true loaded blocked true true "
    ok("filters work on the first page", r.wait(lambda: title().strip() == want.strip(), 6), title())
    addr(r, home + "?id=1&utm_source=x", 4.5)
    ok("tracking cut from the address, all filters again", r.wait(lambda: title() == want + "?id=1", 6), title())
    ok("blocked requests never left", not any(h in ("/tag.js", "/x") for h in s.paths()), s.paths()[-6:])
    addr(r, f"http://bad.localhost:{s.port}/other", 2); r.shot("harmful")
    ok("a harmful site doesn't open", "/other" not in s.paths(), s.paths()[-3:])
    r.click(*ANYWAY); time.sleep(1.5); r.shot("anyway"); ok("unless it is opened anyway", "/other" in s.paths(), s.paths()[-3:])
    done(r)
finally: r.stop()

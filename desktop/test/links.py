"""What another site learns from a click: the site you come from, not the page, and no tracking codes."""
import json, sys; from desk import *
def page(r):
    port = d.port; return 200, {"Content-Type": "text/html"}, (f"<meta name=referrer content=unsafe-url><title>one</title><img src='http://track.test:{port}/img'><a style='position:absolute;left:0;top:0;width:200px;height:200px' href='http://shop.test:{port}/shop?fbclid=1&utm_source=2&igshid=3&igsh=4&item=7'>go</a>" if r.path.startswith("/one") else f"<title>shop</title>").encode()
def note(r): heard[r.path.split("?")[0]] = (r.path, r.headers.get("Referer")); return page(r)
heard = {}; bad = 0; d = Desk({"/one": note, "/shop": note, "/img": note}, probe=STEER, prefs={"traevl.settings": json.dumps({"welcomed": True}), "network.dns.localDomains": "news.test,shop.test,track.test"})
def ok(what, good, more=""):
    global bad; bad += not good; print("ok   " if good else "FAIL ", what, "" if good else more, flush=True)
try:
    def visit():
        heard.clear(); d.js("await show('http://news.test:%d/one?secret=1'); await until(() => title() === 'one'); await sleep(400); click(60, 60); await until(() => title() === 'shop'); await sleep(200); return 1" % d.port); return heard.get("/shop", ("", None)), heard.get("/img", ("", None))
    # the engine reads its list only when the first page asks for it, about a second later it is there
    d.js("const q = Cc['@mozilla.org/url-query-string-stripper;1'].getService(Ci.nsIURLQueryStringStripper); return await until(() => q.strip(Services.io.newURI('http://shop.test/?fbclid=1'), false, {}))")
    shop, img = visit(); home = f"http://news.test:{d.port}/"
    ok("tracking codes are gone, the rest of the address stays", shop[0] == "/shop?item=7", shop); ok("the next site sees only which site you come from", shop[1] == home, shop); ok("and so does what is loaded into the page", img[1] == home, img)
    d.js("Cfg.set('strict', false); return 1"); shop, img = visit(); ok("with the setting off nothing of it happens", "igshid=3" in shop[0] and shop[1] == home + "one?secret=1", shop)
finally: d.close()
print(f"{bad} wrong" if bad else "all fine"); sys.exit(bad > 0)

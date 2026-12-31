"""Everybody looks the same: what a site learns about this computer, the way out for one site, and that nothing of it stays when it is off."""
import http.server, json, sys, threading; from desk import *
FP = """<title>x</title><body><script>
const m = document.createElement("span"); m.textContent = "mmmmmmlliWW@#Qgj"; m.style.cssText = "font-size:72px;position:absolute;visibility:hidden;white-space:nowrap"; document.body.append(m)
const wide = f => { m.style.fontFamily = f; return m.offsetWidth }, base = wide("monospace"), has = f => wide(`"${f}", monospace`) !== base
const look = () => document.title = JSON.stringify({ zone: Intl.DateTimeFormat().resolvedOptions().timeZone, cores: navigator.hardwareConcurrency, page: [innerWidth, innerHeight], screen: [screen.width, screen.height], dark: matchMedia("(prefers-color-scheme: dark)").matches, lang: navigator.languages.join(), odd: has("Adwaita Sans") || has("JetBrains Mono") || has("Source Sans 3"), common: has("DejaVu Sans"), at: location.search })
setTimeout(look, 600); addEventListener("resize", () => setTimeout(look, 300))
</script>"""
class Router(http.server.BaseHTTPRequestHandler):
    def do_GET(self): router.append(self.path); self.send_response(204); self.end_headers()
    def log_message(self, *a): pass
router = []; r = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Router); threading.Thread(target=r.serve_forever, daemon=True).start()
bad = 0; d = Desk({"/fp": FP, "/nosy": "<title>nosy</title><script>setTimeout(() => { fetch('http://127.0.0.1:%d/router', { mode: 'no-cors' }).then(() => document.title = 'in', () => document.title = 'refused') }, 500)</script>" % r.server_address[1]}, probe=STEER, prefs={"traevl.settings": json.dumps({"welcomed": True, "https": False, "secureDns": False}), "network.dns.localDomains": "news.test,shop.test"})
def ok(what, good, more=""):
    global bad; bad += not good; print("ok   " if good else "FAIL ", what, "" if good else more, flush=True)
def see(host, n): return json.loads(d.js(f"await show('http://{host}:{d.port}/fp?{n}'); return await until(() => title().includes('?{n}') && title())"))
def even(x): w, h = x; return w % (200 if w > 500 else 50) == 0 and h % (100 if h > 500 else 50) == 0
try:
    a = see("news.test", 1); print("     ", a)
    ok("the clock, the processor and the language are everybody's", a["zone"] == "Atlantic/Reykjavik" and a["cores"] in (4, 8) and a["lang"] == "en-US,en", a); ok("pages have even sizes and the screen is as big as the page", even(a["page"]) and a["page"] == a["screen"] and a["page"][0] >= 600, a)
    ok("only common fonts exist", a["common"] and not a["odd"], a); ok("pages are dark like the browser", a["dark"], a)
    mid = d.js("const p = $('pages').getBoundingClientRect(), b = Tabs.active.linkedBrowser.getBoundingClientRect(); return [b.left - p.left, p.right - b.right, b.top - p.top, p.bottom - b.bottom]"); ok("the page stands in the middle", abs(mid[0] - mid[1]) < 2 and abs(mid[2] - mid[3]) < 2 and min(mid) >= 0, mid)
    own = d.js("Tabs.add('chrome://traevl/content/own.html#settings/privacy'); await sleep(600); const p = $('pages').getBoundingClientRect(), b = Tabs.active.linkedBrowser.getBoundingClientRect(); return [p.width, b.width, p.height, b.height]"); ok("our own pages keep the whole room", own[0] == own[1] and own[2] == own[3], own)
    got = d.js("await show('http://news.test:%d/fp?x'); press($('site')); const sw = await until(() => $$('.row').find(r => r.textContent.includes('Protection against tracking'))?.querySelector('button')); await sleep(400); press(sw); await sleep(700); key('KEY_Escape'); return 'pressed'" % d.port); assert got == "pressed", got
    b, c = see("news.test", 2), see("shop.test", 3); ok("the lock lets one site see this computer, the others still don't", b["zone"] != "Atlantic/Reykjavik" and c["zone"] == "Atlantic/Reykjavik", (b, c))
    # the test's own server counts as the internet here, so the other one is what a router at home is for a real site
    d.js("Services.prefs.setStringPref('network.lna.address_space.public.override', '127.0.0.1:%d'); return 1" % d.port)
    got = d.js("await show('http://shop.test:%d/nosy'); const a = await until(() => $$('.asks').find(x => x.textContent.includes('wants to'))); await sleep(500); return [title(), a ? a.textContent : '']" % d.port); ok("a site has to ask before it reaches this computer", not router and got[0] == "nosy" and "shop.test" in got[1] and "wants to reach programs on this computer" in got[1], (got, router))
    got = d.js("$$('.asks button').find(b => b.textContent.includes('Allow once')).click(); await until(() => title() === 'in'); return title()"); ok("and gets there when the user agrees", got == "in" and router == ["/router"], (got, router)); router.clear()
    d.js("Cfg.set('shield', false); await sleep(500); return 1"); e = see("shop.test", 4); got = d.js("await show('http://shop.test:%d/nosy?2'); await until(() => title() === 'in'); return title()" % d.port); ok("off means off", e["zone"] != "Atlantic/Reykjavik" and not even(e["page"]) and router == ["/router"], (e, got, router))
    p = d.js("Cfg.set('shield', true); Cfg.set('secureDns', true); const b = Services.prefs; return [b.getIntPref('network.trr.mode'), b.getBoolPref('network.lna.blocking'), b.prefHasUserValue('privacy.fingerprintingProtection.overrides'), b.prefHasUserValue('font.system.whitelist')]"); ok("addresses are looked up encrypted, sites must ask for the home network, nothing is written into the profile", p == [3, True, False, False], p)
finally: d.close()
print(f"{bad} wrong" if bad else "all fine"); sys.exit(bad > 0)

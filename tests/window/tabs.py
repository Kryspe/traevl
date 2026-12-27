"""Everything comes back as it was, the tabs used last stay loaded and the others rest."""
from common import *
P = {f"/{i}": f"<title>Page {i}</title>page {i}" for i in range(7)}
P.update({"/in": "<title>Sign in</title><form method=post action=/done><input name=user autofocus><input name=pass type=password><button>Go</button></form>", "/done": "<title>Done</title>done", "/ping": "", "/told": "",
    "/js": "<title>Js</title><style>button{position:fixed;inset:0;width:100%}</style><button onclick=\"window.open('/child')\">x</button><script>onmessage=e=>fetch('/told?'+e.data)</script>", "/child": "<title>Child</title><script>opener.postMessage('hello','*')</script>",
    "/busy": "<title>Busy</title><script>setInterval(()=>fetch('/ping'),200)</script>busy", "/links": "<title>Links</title><style>a{position:fixed;inset:0;display:block}</style><a href=/busy>all of it is a link</a>"})
s = Site(P); base = f"http://main.localhost:{s.port}"
P["/frames"] = "<title>Frames</title>" + "".join(f"<iframe src='http://f{i}.localhost:{s.port}/0'></iframe>" for i in range(3))
r = Rig(96, settings={"welcomed": True, "keepTabs": 3}); data = r.dir / "data/browser"
def quit(): r.key("ctrl+q"); r.wait(lambda: r.browser.poll() is not None, 6)
def session(): return json.loads((data / "session.json").read_text())
def shown(): r.key("ctrl+l", 0.1); r.key("ctrl+c", 0.15); text = subprocess.run(["wl-paste", "-n"], env=r.env, capture_output=True, text=True, timeout=5).stdout; r.key("esc", 0.15); return text.replace(base, "")
def pages(): return [p for p in s.paths() if p != "/favicon.ico"]
def grep(word): return [str(p.relative_to(r.dir)) for p in data.rglob("*") if p.is_file() and any(w in p.read_bytes() for w in (word.encode(), word.encode("utf-16-le")))]
try:
    r.start(base + "/0")
    for i in range(1, 6): r.key("ctrl+t", 0.2); addr(r, f"{base}/{i}", 0.5)
    r.key("ctrl+2", 0.4); addr(r, base + "/6", 0.6); r.key("ctrl+5", 0.4); r.key("ctrl+2", 0.6); quit()      # used last: the second with /1 and /6, the fifth, the sixth
    s.seen.clear(); r.start(); time.sleep(3.5); r.shot("1-back")
    ok("the open tab is the one from last time", shown() == "/6", shown())
    ok("the tabs used last load by themselves, the others don't", sorted(pages()) == ["/4", "/5", "/6"], pages())
    ok("the open one loads first", pages()[:1] == ["/6"], pages())
    r.key("alt+left", 0.8); ok("Back works after a restart", shown() == "/1", shown()); r.key("alt+right", 0.8); ok("and Forward", shown() == "/6", shown())
    addr(r, base + "/0", 0.8); r.key("alt+left", 0.8); ok("a new page is added to them", shown() == "/6", shown()); r.key("alt+right", 0.8)
    quit(); r.start(); time.sleep(1); r.key("alt+left", 0.8); r.key("alt+left", 0.8); ok("Back lasts for more than one restart", shown() == "/1", shown())
    s.seen.clear(); r.key("ctrl+1", 0.8); ok("a tab that isn't loaded loads when it is clicked", pages() == ["/0"], pages())

    # a password that was sent stays out of the file
    addr(r, base + "/in", 0.8); r.type("me"); r.key("tab"); r.type("Zebra-77", True); time.sleep(1); addr(r, base + "/3", 1); ok("the form was sent", any(x[0] == "POST" and b"Zebra-77" in x[4] for x in s.seen)); quit()
    ok("Back is in the session file", any(base + "/in" in (t["trail"] or {}).get("pages", []) for t in session()), session()); ok("a password isn't", not grep("Zebra-77"), grep("Zebra-77"))
    r.start(); time.sleep(1); r.key("ctrl+h", 0.6); r.shot("2-history"); r.key("esc", 0.3)
    r.key("ctrl+comma"); r.type("delete browsing"); time.sleep(0.6); r.shot("3-delete"); r.click(552, 228); r.key("esc", 0.4); r.key("alt+left", 0.8); ok("deleting the history empties Back", shown() == "/3", shown()); quit()
    ok("in the file too", all(len((t["trail"] or {"pages": []})["pages"]) < 2 for t in session()), session())

    # a start that never got finished
    before = len(session()); (data / "starting.json").write_text("1"); s.seen.clear(); r.start(); time.sleep(1.5); r.shot("4-careful")
    ok("after a start that failed the tabs wait", pages() == [], pages()); quit(); ok("and are not lost", len(session()) == before, (len(session()), before))

    # rest, in seconds instead of minutes
    r.settings({"welcomed": True, "startWith": "home", "keepTabs": 2, "sleep": 0.04}); r.start(base + "/0")
    for i in (1, 2): r.key("ctrl+t", 0.2); addr(r, f"{base}/{i}", 0.6)
    time.sleep(5); r.shot("5-rest"); s.seen.clear(); r.key("ctrl+2", 0.8); ok("one of the tabs used last stays loaded", pages() == [], pages())
    time.sleep(5); r.key("ctrl+1", 0.9); ok("an older one is unloaded", pages() == ["/0"], pages())
    addr(r, base + "/links", 0.8); r.click(700, 400, button=2); pings = lambda: s.paths().count("/ping"); ok("a link opens in the background", r.wait(pings, 4)); time.sleep(4.5); before = pings(); time.sleep(1.5)
    ok("and that tab goes to rest without being looked at", pings() == before, (before, pings()))
    addr(r, base + "/js", 0.8); r.click(700, 400); ok("a pop-up can still talk to its page", r.wait(lambda: "/told?hello" in s.paths(), 4), s.paths()[-3:])
    r.key("ctrl+comma"); r.type("loaded"); time.sleep(0.8); r.shot("6-settings"); r.key("esc")
    addr(r, base + "/frames", 1.5); ok("sites inside a page have their own process", sum("type=renderer" in c for _, c in r.mine()) >= 4, [c[:60] for _, c in r.mine() if "type=renderer" in c])
    done(r)
finally: r.stop()

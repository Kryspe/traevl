"""What hands do without thinking: the wheel, the keys of other browsers, taking a step back."""
from common import *
P = {f"/{i}": f"<title>Page {i}</title>page {i}" for i in range(5)}
P["/own"] = "<title>Map</title><body style='height:3000px'><script>addEventListener('wheel', e => { if (e.ctrlKey) e.preventDefault() }, { passive: false })</script>map"
P["/mail"] = "<title>Mail</title><a target=_blank href='mailto:a@b.cz' style='position:fixed;inset:0'>x</a>"
P["/pop"] = "<title>Pop</title><script>setTimeout(() => open('/4'), 300)</script>pop"
P["/words"] = "<title>Words</title>" + "<p>needle</p>" * 3
s = Site(P); base = f"http://main.localhost:{s.port}"
P["/"] = "<title>Front</title>front"
r = Rig(60, settings={"welcomed": True, "startWith": "tabs", "bookmarksBar": True}); data = r.dir / "data/traevl"; data.mkdir(parents=True, exist_ok=True)
(data / "history.json").write_text(json.dumps([{"url": "http://www.mybank.cz/", "title": "Bank", "n": 9, "at": time.time() * 1000}]))
(data / "bookmarks.json").write_text(json.dumps([{"title": "Third", "url": base + "/3", "folder": "Box"}, {"title": "Fourth", "url": base + "/4", "folder": "Box"}]))
def shown(): r.key("ctrl+l", 0.1); r.key("ctrl+c", 0.15); text = subprocess.run(["wl-paste", "-n"], env=r.env, capture_output=True, text=True, timeout=5).stdout; r.key("esc", 0.15); return text.replace(base, "")
def grab(x, y, w, h): return r.x.screen().root.get_image(x, y, w, h, X.ZPixmap, 0xffffffff).data
def toast_away(): time.sleep(8)
def tabs(): time.sleep(1.2); return [t["url"].replace(base, "") for t in json.loads((data / "session.json").read_text())]
def wheel(up):
    ctrl = r.x.keysym_to_keycode(XK.XK_Control_L); xtest.fake_input(r.x, X.KeyPress, ctrl); r.click(760, 400, 4 if up else 5); xtest.fake_input(r.x, X.KeyRelease, ctrl); r.x.sync(); time.sleep(0.6)
try:
    r.start(); addr(r, base + "/0")
    wheel(True); r.shot("1-wheel"); ok("Ctrl and the wheel make it bigger", r.saved().get("zooms") == {"main.localhost": 110}, r.saved().get("zooms")); wheel(False); ok("and smaller again", not r.saved().get("zooms"), r.saved().get("zooms"))
    addr(r, base + "/own"); wheel(True); ok("a map keeps the wheel for itself", not r.saved().get("zooms"), r.saved().get("zooms"))
    addr(r, base + "/0")
    for i in (1, 2): r.key("ctrl+t", 0.2); addr(r, f"{base}/{i}", 0.6)
    r.key("ctrl+pageup", 0.5); ok("Ctrl+PgUp goes to the tab before", shown() == "/1", shown()); r.key("ctrl+pagedown", 0.5); ok("Ctrl+PgDn to the next", shown() == "/2", shown())
    r.key("f6"); r.type(base + "/3", True); time.sleep(0.8); ok("F6 goes to the address field", shown() == "/3", shown()); r.key("ctrl+k"); r.type(base + "/2", True); time.sleep(0.8); ok("so does Ctrl+K", shown() == "/2", shown())
    r.key("ctrl+u", 1.2); ok("Ctrl+U shows the source", shown() == f"view-source:/2", shown()); r.key("ctrl+w", 0.6)
    # one closed on purpose before must stay closed
    r.key("ctrl+t", 0.3); addr(r, base + "/4", 0.6); r.key("ctrl+w", 0.6); r.key("ctrl+1", 0.4); before = tabs(); r.click(120, 200, 3); r.shot("2-menu"); [r.key("up", 0.05) for _ in range(9)]; r.key("esc")
    ok("three are open", before == ["/0", "/1", "/2"], before)
    # the bar of bookmarks
    r.click(45, 69, pause=0.6); r.shot("3-folder"); n = len(tabs()); r.click(120, 105, 2, 0.8); r.shot("3-beside"); now = tabs(); ok("the middle button opens a bookmark from a folder in a tab of its own", len(now) == n + 1 and "/3" in now, now); [r.key("ctrl+w") for _ in range(1) if shown() == "/3"]
    # a word with a dot that is no address
    s.seen.clear(); r.key("ctrl+l"); r.type("Main", True); time.sleep(1); r.shot("4-capital"); ok("a known address may begin with a capital letter", "/" in s.paths(), (s.paths(), shown()))
    addr(r, base + "/words"); r.key("ctrl+f"); r.type("needle"); time.sleep(0.5); r.shot("5-find"); count = grab(540, 95, 70, 34); r.key("f3", 0.5); r.shot("5-next"); ok("F3 goes to the next place", grab(540, 95, 70, 34) != count); r.key("esc")
    page = grab(400, 0, 400, 30); r.key("ctrl+s"); ok("Ctrl+S asks where to save the page", r.wait(lambda: grab(400, 0, 400, 30) != page, 10)); time.sleep(1.5); r.shot("6-save"); r.key("enter"); files = lambda: [p.name for p in r.dir.rglob("*") if p.suffix in (".mhtml", ".part")]; r.wait(lambda: files() == ["Words.mhtml"], 8); r.shot("6-saved"); found = files(); ok("and it is there", found == ["Words.mhtml"], found)
    # a name that every object in JavaScript has
    addr(r, "constructor"); ok("any word can be searched for", "constructor" in shown() and "main." not in shown(), shown())
    for typed in ("mybank.cz", "myba"): addr(r, typed); ok(f"{typed} is opened encrypted, whatever the history says", shown().startswith("https://"), shown())
    # links to other programs, and pop-ups
    for turn in ("first", "second"): (addr(r, base + "/mail") if turn == "first" else None); r.click(700, 300, pause=1); text = said(r); ok(f"a mail link that opens a tab asks, the {turn} time", "another program" in text, text); r.key("esc", 0.3); toast_away()
    addr(r, base + "/pop", 1.5); text = said(r); ok("a pop-up is blocked", "blocked" in text and "/4" not in tabs(), text); r.shot("7-pop"); r.click(804, 754, pause=1.2); ok("and opened on the user's word", shown() == "/4", shown())
    done(r)
finally: r.stop()

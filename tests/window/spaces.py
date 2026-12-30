"""Workspaces, search shortcuts, pages that couldn't be loaded, and what was used lately completes first."""
import http.server, socket, threading
from common import *
s = Site({**{f"/{n}": f"<title>{n.upper()}</title><body style='background:#ace'>{n}" for n in "abcdef"}, "/": "<title>Front</title>front", "/find": "<title>Found</title>found", "/late": "<title>Late</title>late"})
base = f"http://main.localhost:{s.port}"; now = time.time() * 1000
with socket.socket() as free: free.bind(("127.0.0.1", 0)); dead = free.getsockname()[1]
r = Rig(97, settings={"welcomed": True, "shortcuts": f"sh http://shop.localhost:{s.port}/find?q=%s"})
(r.dir / "data/traevl").mkdir(parents=True, exist_ok=True)
(r.dir / "data/traevl/history.json").write_text(json.dumps([{"url": f"http://oldies.localhost:{s.port}/", "title": "Oldies", "icon": "", "at": now - 1e7, "n": 4}, {"url": f"http://oldmail.localhost:{s.port}/", "title": "Oldmail", "icon": "", "at": now - 200 * 864e5, "n": 9}]))
def tabs(): time.sleep(1.8); return json.loads((r.dir / "data/traevl/session.json").read_text())
spots = lambda: {t["url"].replace(base, ""): t.get("space", "") for t in tabs()}
hosts = lambda: [v[1].split(".")[0] + v[2] for v in s.seen if "favicon" not in v[2]]
words = lambda name: " ".join(subprocess.run(f"magick '{r.dir}/{name}.png' -crop 1040x700+240+60 +repage -colorspace gray -negate -resize 200% png:- | tesseract - - --psm 6", shell=True, capture_output=True, text=True).stdout.split())
def on(name, word, which=0):
    """Where a word stands in a picture."""
    for how in ("-negate", ""):
        rows = [l.split("\t") for l in subprocess.run(f"magick '{r.dir}/{name}.png' -colorspace gray {how} -resize 200% png:- | tesseract - - --psm 11 tsv", shell=True, capture_output=True, text=True).stdout.splitlines()]
        found = [(int(l[6]) // 2 + int(l[8]) // 4, int(l[7]) // 2 + int(l[9]) // 4) for l in rows if l[-1] == word]
        if found: return sorted(found, key=lambda at: at[1])[which]
    raise SystemExit(f"FAIL  no {word} in {name}.png")
def menu(x, y, *way):
    """The right button there, then these words one after another."""
    r.click(x, y, button=3, pause=0.5)
    for n, word in enumerate(way): r.shot(f"menu-{way[-1]}-{n}"); r.click(*on(f"menu-{way[-1]}-{n}", word, -1), pause=0.6)   # the lowest, a menu lies under its button
try:
    r.start(base + "/a")
    # what is typed
    r.key("ctrl+t"); r.type("old"); time.sleep(0.4); s.seen.clear(); r.key("enter", 0.9); ok("the site used lately completes first", hosts() == ["oldies/"], hosts())
    s.seen.clear(); r.key("ctrl+l"); r.type("sh red shoes"); time.sleep(0.4); r.shot("1-short"); r.key("enter", 0.9); ok("a shortcut searches its own site", hosts() == ["shop/find?q=red+shoes"], hosts())
    s.seen.clear(); r.key("ctrl+l"); r.type("? sh red", True); time.sleep(0.8); ok("after a question mark it is an ordinary search", not hosts(), hosts())
    # a page that can't be loaded
    addr(r, f"http://main.localhost:{dead}/x", 1.2); r.shot("2-refused"); said1 = words("2-refused"); ok("an own page says what went wrong", "refused the connection" in said1 and "Check the connection" in said1, said1)
    at = r.dir / "2-refused.png"; ok("and it is dark", int(float(subprocess.run(["magick", str(at), "-crop", "900x100+300+80", "-colorspace", "gray", "-format", "%[fx:mean*255]", "info:"], capture_output=True, text=True).stdout)) < 60)
    r.click(*on("2-refused", "Check"), pause=1.2); r.shot("2-checked"); ok("the check finds the reason", "is there and refuses" in words("2-checked"), words("2-checked"))
    class Late(http.server.BaseHTTPRequestHandler):
        def do_GET(self): time.sleep(1.6); self.send_response(200); self.send_header("Content-Type", "text/html"); self.end_headers(); self.wfile.write(b"<title>Up</title><body style='background:#ace'><h1>up again")
        def log_message(self, *a): pass
    up = http.server.ThreadingHTTPServer(("127.0.0.1", dead), Late); threading.Thread(target=up.serve_forever, daemon=True).start()
    r.key("ctrl+r", 0.6); r.shot("2-again"); time.sleep(2.2); r.shot("2-up"); ok("it stays while it tries again, and goes when the site answers", "refused the connection" in words("2-again") and "up again" in words("2-up"), (words("2-again"), words("2-up")))
    addr(r, base + "/nothing", 1); r.shot("2-missing"); addr(r, base + "/b", 1); r.shot("2-fine"); ok("it goes with the next page", "refused" not in words("2-fine"), words("2-fine"))
    # workspaces
    r.key("ctrl+t"); addr(r, base + "/c"); r.key("ctrl+alt+w", 0.5); r.shot("3-name"); r.type("School", True); time.sleep(0.8); r.shot("3-new"); addr(r, base + "/d"); r.key("ctrl+t"); addr(r, base + "/e"); r.shot("3-two")
    names = [p["name"] for p in r.saved().get("spaces", [])]; at = spots(); ok("a new workspace starts empty and gets the new tabs", names == ["Main", "School"] and at["/a"] == at["/c"] == "" and at["/d"] == at["/e"] != "", (names, at))
    s.seen.clear(); r.key("ctrl+tab", 0.5); r.key("ctrl+r", 0.8); r.key("ctrl+tab", 0.5); r.key("ctrl+r", 0.8); ok("Ctrl+Tab stays in it", s.paths() == ["/d", "/e"], s.paths())
    s.seen.clear(); r.key("ctrl+alt+w", 0.6); r.shot("3-main"); opened = [t["url"].replace(base, "") for t in tabs() if t["open"]]; ok("the other one comes back where it was, without loading", opened == ["/c"] and not s.paths(), (opened, s.paths()))
    s.seen.clear(); r.key("ctrl+1", 0.5); r.key("ctrl+r", 0.8); r.key("ctrl+9", 0.5); r.key("ctrl+r", 0.8); ok("Ctrl+1 and Ctrl+9 count only what is listed", s.paths() == ["/a", "/c"], s.paths())
    r.key("ctrl+w", 0.8); at = spots(); opened = [t["url"].replace(base, "") for t in tabs() if t["open"]]; ok("after closing the last one you stay in it", "/c" not in at and opened and at[opened[0]] == "", (at, opened))
    r.key("ctrl+alt+w", 0.6); [r.key("ctrl+w", 0.6) for _ in range(2)]; r.shot("4-empty"); at = spots(); ok("an emptied workspace takes nothing from the other", "/d" not in at and "/e" not in at and "/a" in at, at)
    r.key("ctrl+shift+t", 0.8); at = spots(); school = r.saved()["spaces"][1]["id"]; ok("a closed tab comes back into its workspace", at.get("/d", at.get("/e")) == school, at)
    # after a restart
    r.key("ctrl+t"); addr(r, base + "/f"); time.sleep(1.8); r.key("ctrl+q", 2); r.wait(lambda: r.browser.poll() is not None); s.seen.clear(); r.start(); time.sleep(1.2); r.shot("5-again"); at = spots(); ok("all of it is there after a restart", at["/f"] == school and at["/a"] == "" and "/f" in s.paths(), (at, s.paths()))
    # the menus: School has /f open
    x, y = on("5-again", "F"); menu(x, y, "workspace", "Main"); r.shot("6-moved"); at = spots(); opened = [t["url"].replace(base, "") for t in tabs() if t["open"]]; ok("a tab moves by its menu and you stay", at["/f"] == "" and at.get(opened[0]) == school, (at, opened))
    menu(*on("6-moved", "School"), "Remove,"); r.shot("6-removed"); at = spots(); ok("a removed workspace leaves its tabs", not r.saved().get("spaces") and set(at.values()) == {""} and "/f" in at and len(at) == 4, (at, r.saved().get("spaces")))
    r.key("ctrl+q", 2); r.wait(lambda: r.browser.poll() is not None); r.settings({**r.saved(), "tabs": "top", "spaces": [{"id": "", "name": "Main"}, {"id": "x", "name": "Games"}]}); r.start(); time.sleep(1); r.key("ctrl+alt+w", 0.8); addr(r, base + "/e"); r.shot("7-top"); r.click(*on("7-top", "Games")); r.shot("7-list"); r.click(*on("7-list", "Main"), pause=0.8); r.shot("7-main")
    seen = words("7-main"); ok("the same with tabs at the top", spots()["/e"] == "x" and [t["url"] for t in tabs() if t["open"]] != [base + "/e"], (spots(), seen)); done(r)
finally: r.stop()

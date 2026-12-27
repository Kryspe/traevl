from common import *
r = Rig(82, settings={"welcomed": True, "startWith": "home", "keepTabs": 1})
seen_cookie = lambda s, p: [x for x in s.seen if x[2] == p][-1][3].get("Cookie", "")
def setc(h, b): h.send_response(200); h.send_header("Set-Cookie", "own=1; Max-Age=9999"); h.send_header("Content-Type", "text/html"); h.end_headers(); h.wfile.write(b"<title>Signed in</title>c<script>localStorage.x=1</script>")
def slow(h, b):
    h.send_response(200); h.send_header("Content-Disposition", "attachment; filename=big.bin"); h.send_header("Content-Type", "application/octet-stream"); h.send_header("Content-Length", "400"); h.end_headers()
    try:
        for _ in range(40): h.wfile.write(b"0123456789"); h.wfile.flush(); time.sleep(0.4)
    except OSError: pass
s = Site({"/": "<title>Front</title>f", "/in": setc, "/a": "<title>Page A</title>a", "/b": "<title>Page B</title>b", "/nobody-saw-this": "<title>US</title><p>us", "/quiet": "<title>Quiet</title>q", "/slow": slow}); base = f"http://main.localhost:{s.port}"
def quit(): r.key("ctrl+q"); r.wait(lambda: r.browser.poll() is not None, 6)
data = r.dir / "data/browser"; OUT, YES = (713, 228), (957, 755)     # the button in the settings, the one in the message
def grep(word): return [str(p.relative_to(r.dir)) for top in ("data", "config", "cache") for p in (r.dir / top).rglob("*") if p.is_file() and word.encode() in p.read_bytes()]
try:
    r.start(); addr(r, base + "/in"); r.key("ctrl+t"); addr(r, base + "/a"); r.key("ctrl+t"); addr(r, base + "/b"); time.sleep(1); quit()
    ok("history and tabs stored", "Page A" in (data / "history.json").read_text() and "Page B" in (data / "session.json").read_text())
    ok("files are private", all((data / f).stat().st_mode & 0o077 == 0 for f in ("history.json", "session.json")))
    r.start(); r.shot("1-home"); before = len(s.seen); r.click(548, 252); time.sleep(1); r.shot("2-restored")
    ok("tabs come back, only the open one loads", s.paths()[before:].count("/b") == 1 and "/a" not in s.paths()[before:], s.paths()[before:])
    addr(r, base + "/"); ok("still signed in after a restart", "own=1" in seen_cookie(s, "/"))
    r.key("ctrl+h"); r.shot("3-history"); r.key("esc")
    r.key("ctrl+shift+p"); time.sleep(2.5); r.shot("4-private"); r.type(base + "/nobody-saw-this", True); time.sleep(1); ok("private window has no cookies", "/nobody-saw-this" in s.paths() and "own" not in seen_cookie(s, "/nobody-saw-this"), s.paths()[-2:]); time.sleep(3.2)
    r.shot("5-private"); r.key("ctrl+q"); time.sleep(1.2); ok("private window leaves nothing", not grep("/nobody-saw-this"), grep("/nobody-saw-this")); ok("the normal window stays", r.browser.poll() is None)
    x = r.x.screen().root.query_tree().children; r.click(640, 400); quit()
    r.settings({"welcomed": True, "remember": False}); r.start(); addr(r, base + "/in"); addr(r, base + "/a"); time.sleep(1.5); quit()
    ok("forgetting mode leaves nothing", not grep("main.localhost"), grep("main.localhost"))
    r.start(); addr(r, base + "/"); ok("forgetting mode forgets cookies", "own" not in seen_cookie(s, "/")); quit()
    # tabs closed while no history is kept
    r.settings({"welcomed": True, "startWith": "home"}); r.start(); r.key("ctrl+t"); addr(r, base + "/a"); r.key("ctrl+w", 0.5); quit()
    r.settings({"welcomed": True, "startWith": "home", "history": False}); r.start(); r.key("ctrl+t"); addr(r, base + "/quiet"); r.key("ctrl+w", 0.5); quit()
    r.settings({"welcomed": True, "startWith": "home"}); r.start(); r.key("ctrl+t"); addr(r, base + "/b"); r.key("ctrl+w", 0.5); quit()
    shut = [t["url"].replace(base, "") for t in json.loads((data / "closed.json").read_text())]; ok("a tab closed while no history is kept is never written down", shut[-2:] == ["/a", "/b"] and not grep("/quiet"), (shut, grep("/quiet")))
    # signing out that is called off, because something isn't finished
    r.start(); addr(r, base + "/in"); r.key("ctrl+t"); addr(r, base + "/slow"); r.key("ctrl+comma", 0.6); r.type("delete browsing"); time.sleep(0.6); r.shot("6-settings"); r.click(*OUT); time.sleep(0.8); r.shot("6-out"); r.click(*YES, pause=1.4); r.shot("6-waits"); text = said(r)
    ok("signing out waits for a download", "finished" in text and r.browser.poll() is None and not (data / "forget-sites").exists(), text); r.key("esc"); time.sleep(0.6); r.key("esc"); r.key("ctrl+t"); addr(r, base + "/"); ok("called off, nobody is signed out", "own=1" in seen_cookie(s, "/"))
    time.sleep(max(0, 16)); quit(); ok("nor at the next start", not (data / "forget-sites").exists()); r.start(); addr(r, base + "/"); ok("which is still signed in", "own=1" in seen_cookie(s, "/"))
    r.key("ctrl+comma", 0.6); r.type("delete browsing"); time.sleep(0.6); r.click(*OUT); time.sleep(0.8); before = len(s.seen); r.click(*YES, pause=0.5); r.wait(lambda: r.browser.poll() is not None, 8); time.sleep(3); r.shot("6-new"); again = [p for p, a in r.mine() if a.startswith(BROWSER)]
    first = [x[3].get("Cookie", "") for x in s.seen[before:] if x[2] == "/"][:1]     # later ones are signed in again by the tab that comes back
    r.x.screen().root.query_tree().children[0].set_input_focus(X.RevertToParent, X.CurrentTime); ok("a real one signs out and starts again", len(again) == 1 and first == [""], (again, first)); r.key("ctrl+q", 2)
    (r.dir / "config/browser/settings.json").write_text("{broken"); r.start(); r.shot("6-damaged"); ok("survives a damaged settings file", r.browser.poll() is None and (r.dir / "config/browser/settings.damaged").exists()); quit()
    r.settings({"welcomed": True, "sidebarWidth": "wide", "services": None, "theme": 5}); r.start(); r.shot("7-odd"); ok("survives odd settings", r.browser.poll() is None); quit()
    r.settings({"welcomed": True, "startWith": "tabs"}); r.start(); addr(r, base + "/a"); r.browser.kill(); time.sleep(2); 
    ok("a killed browser leaves nothing running", not r.orphans() and not [p for p in r.mine() if "rowser" in p[1] or "WebEngine" in p[1]], r.mine())
    done(r)
finally: r.stop()

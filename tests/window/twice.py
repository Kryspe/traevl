"""Started twice at the same moment, and what comes back after a start when only the open tab stays loaded."""
from common import *
s = Site({f"/{n}": f"<title>{n.upper()}</title>{n}" for n in "abcd"}); base = f"http://main.localhost:{s.port}"
r = Rig(55, settings={"welcomed": True, "keepTabs": 1})
(r.dir / "data/browser").mkdir(parents=True, exist_ok=True); (r.dir / "data/browser/session.json").write_text(json.dumps([{"url": base + "/a", "title": "A", "open": True, "side": "left"}, {"url": base + "/b", "title": "B", "side": "right"}]))
try:
    two = [subprocess.Popen([BROWSER, base + p], env=r.env, stdout=open(r.dir / "browser.log", "a"), stderr=subprocess.STDOUT) for p in ("/c", "/d")]
    r.wait(lambda: any(p.poll() is not None for p in two), 12); time.sleep(3); alive = [p for p in two if p.poll() is None]; r.shot("1-both")
    ok("of two that start together one stays", len(alive) == 1, [p.poll() for p in two]); r.browser = alive[0]; r.procs += two
    ok("and it opens what both were asked for", {"/c", "/d"} <= set(s.paths()), s.paths())
    r.x.screen().root.query_tree().children[0].set_input_focus(X.RevertToParent, X.CurrentTime); r.x.sync(); r.key("ctrl+1", 2); r.shot("2-pair"); ok("both sides of a pair load", {"/a", "/b"} <= set(s.paths()), s.paths())
    time.sleep(1); tabs = json.loads((r.dir / "data/browser/session.json").read_text()); ok("no tab is lost", (lambda u: u[:2] == ["/a", "/b"] and sorted(u[2:]) == ["/c", "/d"])([t["url"].replace(base, "") for t in tabs]), tabs)
    done(r)
finally: r.stop()

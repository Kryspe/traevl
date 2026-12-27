"""More than one window: what is shared, what isn't, and how they close."""
from jobs import *
P = {f"/{i}": f"<title>Page {i}</title>page {i}" for i in range(8)}
P["/link"] = "<title>Links</title><a href=/5 style='position:fixed;left:0;top:0;width:900px;height:300px;font-size:40px'>five</a>"
P["/form"] = "<title>Form</title><textarea id=t autofocus oninput=\"document.title='Form '+value\" style='width:900px;height:300px'></textarea><script>onbeforeunload=e=>{if(t.value)e.preventDefault()}</script>"
P["/tell"] = "<title>Tell</title><body onclick=\"window.open('/6','','width=300,height=300')\" style='height:900px'>tell"
s = Site(P); base = f"http://main.localhost:{s.port}"
r = Rig(61, settings={"welcomed": True, "startWith": "tabs"}); data = r.dir / "data/traevl"; ANYWAY, UNDO, GONE, CARD = (890, 755), (816, 762), (1134, 231), (800, 200)     # buttons in the message
r.env["NIRI_SOCKET"] = str(next((r.dir / "run").glob("niri.*.sock")))
def niri(*a): return subprocess.run(["niri", "msg", "-j", *a], env=r.env, capture_output=True, text=True, timeout=5).stdout
def windows(): return sorted(({**w, "title": w["title"].removesuffix(" — Trævl")} for w in json.loads(niri("windows"))), key=lambda w: w["id"])
def names(): return [w["title"] for w in windows()]
def look(n): niri("action", "focus-window", "--id", str(windows()[n]["id"])); time.sleep(0.6)
def session(): time.sleep(1.8); return [(t["url"].replace(base, ""), t.get("window", 0)) for t in json.loads((data / "session.json").read_text())]
def shown(): r.key("ctrl+l", 0.1); r.key("ctrl+c", 0.15); text = subprocess.run(["wl-paste", "-n"], env=r.env, capture_output=True, text=True, timeout=5).stdout; r.key("esc", 0.15); return text.replace(base, "")
def gone(p): return bool(r.wait(lambda: p.poll() is not None, 6))
try:
    m = two = None; free = socket.socket(); free.bind(("127.0.0.1", 0)); port = free.getsockname()[1]; free.close()
    p = r.start(); addr(r, base + "/0"); r.key("ctrl+t", 0.3); addr(r, base + "/1")
    r.key("ctrl+n", 1.5); ok("Ctrl+N opens a window", len(windows()) == 2, names()); addr(r, base + "/2"); r.shot("1-second")
    ok("with tabs of its own", session() == [("/0", 0), ("/1", 0), ("/2", 1)], session())
    # the keys go to one window only
    r.key("ctrl+t", 0.4); addr(r, base + "/3"); ok("the keys go to the window in front", session() == [("/0", 0), ("/1", 0), ("/2", 1), ("/3", 1)], session())
    r.key("ctrl+w", 0.6); look(0); ok("the first one hasn't moved", shown() == "/1", shown()); r.key("ctrl+shift+t", 0.8); ok("a tab closed in one can be opened again in the other", shown() == "/3", shown()); r.key("ctrl+w", 0.5)
    # started once more
    subprocess.run([BROWSER], env=r.env, timeout=8); time.sleep(1.2); ok("starting it again opens a window", len(windows()) == 3, names()); r.key("ctrl+shift+w", 0.8); ok("a window without pages just closes", len(windows()) == 2 and p.poll() is None, names())
    look(1); subprocess.run([BROWSER, base + "/4"], env=r.env, timeout=8); time.sleep(1.2); ok("a link from another program opens where the user is", session()[-1] == ("/4", 1), session())
    # Shift and a click, a window of a site, a tab that moves
    addr(r, base + "/link"); shift = r.x.keysym_to_keycode(XK.XK_Shift_L); xtest.fake_input(r.x, X.KeyPress, shift); r.click(600, 200); xtest.fake_input(r.x, X.KeyRelease, shift); r.x.sync(); time.sleep(1.2); r.shot("2-shift")
    ok("Shift and a click open a link in a window", len(windows()) == 3 and shown() == "/5", (names(), shown())); r.key("ctrl+shift+w", 0.8)
    look(1); addr(r, base + "/tell"); r.click(600, 400, pause=1.2); now = session(); ok("a small window of a site becomes a tab beside it", now[-1] == ("/6", 1) and len(windows()) == 2, (now, names())); r.key("ctrl+w", 0.6)
    # a tab that moves
    look(0); r.key("ctrl+1", 0.4); before = session(); r.click(120, 121, 3, 0.6); r.shot("3-menu"); r.click(236, 369, pause=1.5); now = session(); r.shot("3-moved")
    ok("a tab moves to a window of its own", len(windows()) == 3 and before[0] == ("/0", 0) and now == [("/1", 0), *before[2:], ("/0", 2)], (before, now)); r.key("ctrl+shift+w", 1); ok("which closes again", len(windows()) == 2, names())
    # bookmarks: Undo in one window leaves alone what the other has added since
    marks = lambda: [m["url"].replace(base, "") for m in json.loads((data / "bookmarks.json").read_text())]
    look(0); r.key("ctrl+d", 0.6); r.key("esc", 0.3); had = marks(); r.key("ctrl+d", 0.6); r.shot("4-removed"); look(1); r.key("ctrl+d", 0.8); r.key("esc", 0.3); between = marks(); look(0); r.click(*UNDO, pause=0.8); r.shot("4-undone"); now = marks()
    ok("Undo of a bookmark keeps those made in the other window", had == ["/1"] and len(between) == 1 and between != had and sorted(now) == sorted(had + between), (had, between, now))
    # history: Undo in one window doesn't bring back what the other has deleted
    seen = lambda: {h["url"].replace(base, "") for h in json.loads((data / "history.json").read_text())}
    look(0); r.key("ctrl+t", 0.4); addr(r, base + "/2"); r.key("ctrl+w", 0.6)     # searched with a slash: the port can hold any digit
    look(0); r.key("ctrl+h", 0.8); r.type("/2"); time.sleep(0.6); r.move(700, 200); r.shot("4-history"); look(1); r.key("ctrl+h", 0.8); r.type("/5"); time.sleep(0.6); had = seen()
    look(0); r.click(*GONE, pause=0.8); r.shot("4-gone"); look(1); r.click(*GONE, pause=0.8); between = seen(); look(0); r.click(*UNDO, pause=0.8); now = seen(); r.key("esc"); look(1); r.key("esc")
    ok("Undo brings back only what was deleted there", {"/2", "/5"} <= had and not {"/2", "/5"} & between and "/2" in now and "/5" not in now, (had, between, now))
    shut = lambda: [c["url"].replace(base, "") for c in json.loads((data / "closed.json").read_text())]; ok("and the closed tab with it", r.wait(lambda: "/2" in shut(), 5), shut())
    # a key for an AI server: the other window chooses another server before it is sent
    for n in (0, 1): look(n); r.key("ctrl+comma", 0.8); r.type("another server"); time.sleep(0.6); r.click(*CARD, pause=0.6)
    ADDRESS, KEY, CONNECT = (900, 279), (900, 350), (571, 398); keys = lambda: [(x[2], x[3].get("Authorization", "")) for x in s.seen if "/models" in x[2]]
    look(0); r.click(*ADDRESS); r.type(f"http://first.localhost:{s.port}/a"); r.key("tab", 0.4); r.click(*KEY); r.type("sk-only-for-first"); look(1); r.shot("4-same"); r.click(*ADDRESS); r.key("ctrl+a"); r.type(f"http://second.localhost:{s.port}/b"); r.key("tab", 0.6)
    look(0); r.shot("4-other"); r.click(*CONNECT, pause=1.5); r.shot("4-asked"); ok("a key typed for one server never goes to another", keys() and all(p.startswith("/b") and not k for p, k in keys()), keys()); [(look(n), r.key("esc"), r.key("esc")) for n in (0, 1)]
    # closing one that has something unsaved
    form = lambda words: (addr(r, base + "/form"), r.click(600, 200), r.type(words), time.sleep(0.5))
    look(1); form("words"); r.key("ctrl+shift+w", 1); r.shot("5-asks"); asked = said(r); ok("a window asks for what isn't saved", len(windows()) == 2 and "may not be saved" in asked, (names(), asked)); r.key("esc", 0.5); ok("and stays as it was", "Form words" in names(), names())
    # Ctrl+Q with an objection in the second window. Meanwhile somebody writes in the first, which had agreed
    look(0); addr(r, base + "/form"); look(1); r.key("ctrl+q", 1.2); r.shot("6-second"); look(0); r.click(600, 200); r.type("late"); time.sleep(0.5); look(1); time.sleep(0.6); r.click(*ANYWAY, pause=1.4); r.shot("6-first"); front = [w["title"] for w in windows() if w["is_focused"]]; asked = said(r); ok("what was written while it asked is asked about too", p.poll() is None and front == ["Form late"] and "may not be saved" in asked, (front, asked)); r.key("esc", 0.4)
    # the same, but the other window is closed in between
    look(1); r.click(600, 200); r.key("ctrl+a"); r.key("delete", 0.6); look(0); r.key("ctrl+n", 1.2); addr(r, base + "/7"); r.key("ctrl+q", 1.2); r.shot("7-waits"); wide = [i for i, w in enumerate(windows()) if w["title"].startswith("Page 7")]; look(wide[0]); r.key("ctrl+shift+w", 1); ok("a window can go while another one asks", len(windows()) == 2 and p.poll() is None, names())
    look(0); time.sleep(0.6); r.click(*ANYWAY, pause=1); ok("and the end still comes", gone(p), names())
    # the first window goes before the others
    (data / "session.json").unlink(); p = r.start(base + "/1"); r.key("ctrl+n", 1.2); addr(r, base + "/2"); r.key("ctrl+t", 0.3); addr(r, base + "/3"); look(0); r.key("ctrl+shift+w", 1); ok("the first window closes and the other stays", len(windows()) == 1 and p.poll() is None and shown() == "/3", names())
    ok("only the tabs of the other are kept", session() == [("/2", 0), ("/3", 0)], session()); r.key("ctrl+n", 1.2); addr(r, base + "/6"); before = session(); ok("the next one is the second again", before == [("/2", 0), ("/3", 0), ("/6", 1)], before)
    r.key("ctrl+q", 1); ok("Ctrl+Q ends all of them", gone(p), names()); left = [c for _, c in r.mine() if "WebEngine" in c or c.startswith(BROWSER)]; ok("and leaves nothing behind", not left, left)
    p = r.start(); time.sleep(1.8); r.shot("8-back"); ok("they come back as they were", sorted(names()) == ["Page 3", "Page 6"], names()); ok("with their tabs", session() == before, (session(), before))
    # the last tab of the last window leaves an empty one, and the last window ends the program
    look(1); r.key("ctrl+w", 1); ok("closing the last tab of a window closes it", len(windows()) == 1 and p.poll() is None, names()); shut = json.loads((data / "closed.json").read_text()); ok("and it is remembered once", [t["url"].replace(base, "") for t in shut].count("/6") == 1, shut[-3:])
    r.key("ctrl+shift+w", 1.2); ok("closing the last window ends the program", gone(p), names())
    # an agent works in the first window
    (data / "session.json").unlink(); m = Mcp(r, port); p = r.start(base + "/1"); assert r.wait(lambda: "Trævl" in m("browsers"), 14); time.sleep(0.8)
    got = text(m, "open", url=base + "/3", job="Reading"); r.key("ctrl+n", 1.2); addr(r, base + "/2"); mine = later(m, "ask_user", question="Go on?"); time.sleep(0.8); look(0); r.key("ctrl+shift+w", 1.2); r.shot("9-agent"); words = said(r)
    ok("a window where an agent works asks before it closes", "Page 3" in got and len(windows()) == 2 and "agent" in words, (got, names(), words)); time.sleep(0.3); r.click(*ANYWAY, pause=1.2); r.shot("9-closed"); ok("then it stops the agent", len(windows()) == 1 and r.wait(lambda: mine, 5) and "stopped" in mine[0], (names(), mine))
    two = Mcp(r, port); r.wait(lambda: "Trævl" in two("browsers"), 8); got = text(two, "open", url=base + "/4", job="Another"); time.sleep(1.2); r.shot("9-again"); ok("a new one brings its window back", "Page 4" in got and len(windows()) == 2, (got, names())); r.key("ctrl+q", 1.5); r.shot("9-end"); ok("and everything still ends", gone(p), names())
    done(r)
finally:
    for x in (m, two):
        if x: x.p.stdin.close(); x.p.wait(5)
    r.stop()

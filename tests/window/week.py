"""What annoys within the first week: the wrong tab after closing one, lost downloads, keys that editors need, questions on the wrong page."""
import threading
from common import *
bin = HOLD / "week-bin"; bin.mkdir(parents=True, exist_ok=True)
(bin / "notify-send").write_text('#!/bin/sh\necho "$*" >> "$RIG/notes"\nsleep 0.3\ncase "$*" in *--action=default=Open*) echo default;; esac\n'); (bin / "notify-send").chmod(0o755)
slow = threading.Event()
def attach(h, b):
    h.send_response(200); h.send_header("Content-Type", "application/zip"); h.send_header("Content-Disposition", "attachment; filename=box.zip")
    if "slow" in h.path: h.send_header("Content-Length", "9000"); h.end_headers(); h.wfile.write(b"x" * 5000); h.wfile.flush(); slow.wait(60); return
    h.end_headers(); h.wfile.write(b"x" * 5000)
def twin(h, b): h.send_response(200); h.send_header("Content-Type", "application/zip"); h.send_header("Content-Disposition", "attachment; filename=twin.zip"); h.end_headers(); h.wfile.write(h.path[-1].encode())
def never(h, b): slow.wait(60)
def cookie(h, b): h.send_response(200); h.send_header("Set-Cookie", "third=1; SameSite=None; Secure"); h.end_headers(); h.wfile.write(b"frame")
full = "position:fixed;inset:0;width:100%;height:100%"
s = Site({**{f"/{n}": f"<title>{n.upper()}</title>{n}" for n in "abcd"}, "/note": "", "/key": "", "/box": attach, "/twin": twin, "/both": "<title>Both</title><body><script>for(const i of [1,2]){const f=document.createElement('iframe');f.src='/twin?'+i;document.body.append(f)}</script>", "/links": "<title>Links</title><style>a{display:block;font-size:40px}</style><a href=/a>AAAAAA</a><a href=/b>BBBBBB</a><a href=/c>CCCCCC</a>", "/box-slow": attach, "/never.png": never, "/frame": cookie,
    "/signin": f"<title>Sign in</title><button style='{full}' onclick=\"open('/provider')\">x</button>", "/provider": "<title>Provider</title><script>setTimeout(close,900)</script>",
    "/editor": f"<title>Editor</title><div contenteditable style='{full}'>text</div><script>onkeydown=e=>{{if(e.ctrlKey&&'bh'.includes(e.key)){{e.preventDefault();fetch('/key?'+e.key)}}}}</script>",
    "/half": f"<title>Half</title><textarea style='width:700px;height:300px'></textarea><img src=/never.png><script>setTimeout(()=>location='/box',2500)</script>", "/blank": f"<title>Blank</title><a style='{full}' target=_blank href=/box>x</a>",
    "/tell": f"<title>Tell</title><button style='{full}' onclick=\"Notification.requestPermission().then(p=>{{fetch('/note?'+p);window.n=new Notification('Hi',{{body:'there'}});n.onclick=()=>fetch('/note?clicked')}})\">x</button>"})
base = f"http://main.localhost:{s.port}"; r = Rig(54, path=str(bin), settings={"welcomed": True, "downloadFolder": str(HOLD / "d54/down"), "askNotifications": True}); down = r.dir / "down"
tabs = lambda: json.loads((r.dir / "data/browser/session.json").read_text()); at = lambda: next(t["url"] for t in tabs() if t["open"]).replace(base, "")
def said(what): return [p.split("?")[1] for p in s.paths() if p.startswith(what + "?")]
try:
    r.start(base + "/a")
    for n in ("signin", "c", "d"): r.key("ctrl+t"); addr(r, base + "/" + n, 0.6)
    r.key("ctrl+2", 0.5); r.click(700, 400, pause=0.8); r.shot("1-provider"); time.sleep(3); ok("after a sign-in window you are where you were", at() == "/signin", at())
    r.key("ctrl+t", 0.5); r.key("ctrl+w", 2.5); ok("and after a new tab that wasn't needed", at() == "/signin", at())
    # keys
    r.key("ctrl+t"); addr(r, base + "/editor"); r.click(700, 400); r.key("ctrl+b"); r.key("ctrl+h", 0.6); r.shot("2-editor"); ok("an editor gets its keys", said("/key") == ["b", "h"], said("/key"))
    r.key("ctrl+shift+y", 0.6); r.shot("2-downloads"); r.key("esc"); r.key("ctrl+1", 0.5); r.click(700, 400); r.key("ctrl+b", 0.6); ok("where the page has no use for them they are ours", r.saved().get("sidebar") is False or (time.sleep(1.5) or r.saved().get("sidebar") is False), r.saved())
    r.click(700, 400); r.move(0, 400, 0.6); r.shot("2-edge"); r.move(700, 400, 0.5); r.shot("2-gone"); r.key("ctrl+b", 0.5)
    # the address field
    r.key("ctrl+t"); r.type("mai"); time.sleep(0.4); r.shot("3-typed"); s.seen.clear(); r.key("enter", 0.9); ok("a known address completes itself", "/" in s.paths(), s.seen)
    r.click(63, 28); [r.key("ctrl+l"), r.type(base + "/a", True)]; time.sleep(0.6); addr(r, base + "/b", 0.6); addr(r, base + "/c", 0.6); r.click(63, 26, button=3); r.shot("3-way"); r.key("down"); r.key("down"); s.seen.clear(); r.key("enter", 2.6); ok("Back has a list", at() == "/a", at())
    r.key("ctrl+t"); r.type("main.localhost"); time.sleep(0.3); r.shot("3-whole"); r.key("ctrl+a"); r.type("127.0.0.1"); time.sleep(0.3); r.shot("3-number"); r.key("ctrl+w", 0.4)
    # what lies over the page goes first, links open in their order
    r.key("ctrl+t"); addr(r, base + "/links", 2.5); n = len(tabs()); r.key("ctrl+comma", 0.5); r.key("ctrl+w", 2); ok("Ctrl+W puts the settings away, not the page behind them", len(tabs()) == n and at() == "/links", at())
    [r.click(300, y, button=2, pause=0.4) for y in (85, 135, 185)]; time.sleep(2); order = [t["url"].replace(base, "") for t in tabs()]; i = order.index("/links"); ok("links open in the order they were pressed", order[i + 1:i + 4] == ["/a", "/b", "/c"], order); [r.key(f"ctrl+{i + 2}") or r.key("ctrl+w", 0.3) for _ in range(3)]
    # questions stay with their page
    r.key("ctrl+t"); addr(r, base + "/tell"); r.click(700, 400, pause=0.7); r.shot("4-asks"); r.key("ctrl+1", 0.5); r.shot("4-elsewhere"); r.key("ctrl+9", 0.5); r.click(1216, 78, pause=1.4); r.key("ctrl+1", 0.2); time.sleep(0.6); r.shot("4-allowed")
    ok("a click on a notification leads to its page", said("/note")[:1] == ["granted"] and "clicked" in said("/note") and "main.localhost" in (r.dir / "notes").read_text(), (said("/note"), (r.dir / "notes").read_text()[:200])); ok("a site that may notify stays awake", "main.localhost" in (time.sleep(1) or r.saved().get("awake", "")), r.saved())
    # downloads
    n = len(tabs()); r.key("ctrl+t"); addr(r, base + "/half", 0.6); r.click(500, 200); r.type("mine"); time.sleep(2.6); r.shot("5-half"); time.sleep(1.5); ok("a page that is still loading isn't closed by its download", (down / "box.zip").exists() and at() == "/half", at())
    addr(r, base + "/blank"); n = len(tabs()); r.click(700, 400, pause=3); r.shot("5-blank"); ok("a tab only for a download goes away", (down / "box (1).zip").exists() and len(tabs()) == n and at() == "/blank", (n, len(tabs()), at(), list(down.iterdir())))
    r.key("ctrl+comma"); r.type("ask where"); time.sleep(0.4); r.click(1238, 192, pause=0.4); r.shot("6-set"); r.key("esc"); addr(r, base + "/box", 1.4); r.shot("6-dialog"); ok("while the user chooses nothing is lost", any(p.name.startswith(".") for p in down.iterdir()), list(down.iterdir()))
    r.type("chosen.zip"); r.key("enter", 1); r.shot("6-chosen"); found = [str(p.relative_to(r.dir)) for p in r.dir.rglob("chosen.zip*")]; ok("and it lands where they want it", found and not any(p.name.startswith(".") for p in down.iterdir()), (found, list(down.iterdir())))
    addr(r, base + "/both", 1.4); r.shot("6-first"); r.type("one"); r.key("enter", 1.4); r.shot("6-second"); r.type("two"); r.key("enter", 1.2); r.shot("6-both"); got = {p.name: p.read_text() for p in r.dir.rglob("*.zip") if p.name[:3] in ("one", "two")}
    ok("two files of the same name keep apart", sorted(got.values()) == ["1", "2"] and not any(p.name.startswith(".") for p in down.iterdir()), (got, list(down.iterdir())))
    # it doesn't end unnoticed
    r.key("ctrl+comma"); r.type("ask where"); time.sleep(0.4); r.click(1238, 192, pause=0.4); r.key("esc"); addr(r, base + "/links", 0.8); r.click(300, 85, button=3, pause=0.4); [r.key("down") for _ in range(5)]; r.shot("6-menu"); r.key("enter", 1.5); r.shot("6-link"); r.type("link.txt"); r.key("enter", 1.2); r.shot("6-saved")
    ok("Save link as asks where, whatever the settings say", [p.read_text() for p in r.dir.rglob("link.txt*")] == ["<title>A</title>a"], [str(p) for p in r.dir.rglob("link*")]); addr(r, base + "/box-slow", 1); r.key("ctrl+q", 1.2); r.shot("7-asks"); ok("a running download is mentioned before the end", r.browser.poll() is None); slow.set()
    done(r)
finally: slow.set(); r.stop()

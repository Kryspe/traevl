"""What a hostile page tries, and what must not get lost when things go wrong."""
import re
from common import *
bin = HOLD / "attack-bin"; bin.mkdir(parents=True, exist_ok=True)
(bin / "xdg-open").write_text('#!/bin/sh\necho "$*" >> "$RIG/opened"\n'); (bin / "xdg-open").chmod(0o755)
whole = "position:fixed;inset:0;width:100%;height:100%"
P = {"/": "<title>Front</title><body style='background:#fff'>front", "/a": "<title>A</title>a", "/b": "<title>B</title>b", "/mail": f"<title>Mail</title><a style='{whole}' href='mailto:a@b.cz?attach=/etc/passwd'>x</a>", "/ad": "", "/granted": "", "/denied": "",
    "/full": f"<title>Full</title><body style='margin:0'><button style='{whole};background:#fff;border:0' onclick='document.documentElement.requestFullscreen().then(() => {{ const a = document.createElement(`a`); a.href = `/a`; a.download = `Update.html`; a.click() }})'></button>",
    "/click": f"<title>Click</title><body style='margin:0'><button style='{whole}' onclick='Notification.requestPermission().then(p=>fetch(\"/\"+p))'>x</button>",
    "/plink": f"<title>Link</title><a style='{whole}' href='/secret-place'>x</a>", "/secret-place": "<title>Private</title>x"}
s = Site(P); P["/ads"] = f"<title>Ads</title><img src='http://tracker.localhost:{s.port}/ad'>"
here = f"http://localhost:{s.port}"; base = f"http://main.localhost:{s.port}"
r = Rig(58, path=str(bin), settings={"welcomed": True, "startWith": "tabs", "filterOwn": "||tracker.localhost^", "allowed": "localhost"}); data = r.dir / "data/browser"
tabs = lambda: json.loads((data / "session.json").read_text()) if (data / "session.json").exists() else []
dot = lambda x, y: tuple(r.x.screen().root.get_image(x, y, 1, 1, X.ZPixmap, 0xffffffff).data[:3])
opened = lambda: (r.dir / "opened").read_text() if (r.dir / "opened").exists() else ""
NOTE = (640, 28)     # above everything, while a page fills the screen
try:
    # a page that was downloaded
    (r.dir / "secret.txt").write_text("private words"); page = r.dir / "x.html"
    page.write_text(f"<title>File</title>file<script>const x = new XMLHttpRequest(); x.onloadend = () => document.title = 'got ' + (x.responseText || 'nothing'); try {{ x.open('GET', 'file://{r.dir}/secret.txt'); x.send() }} catch (e) {{ document.title = 'got nothing' }}</script>")
    r.start(f"file://{page}"); time.sleep(4); ok("a downloaded page can't read other files", [t["title"] for t in tabs()] == ["got nothing"], tabs())
    # nor any other way, until the user trusts it. Workers too: the blocker never sees what they load
    down = r.dir / "home/Downloads"; site = down / "site"; (site / "pages").mkdir(parents=True); (site / "own.js").write_text("var OWN = 1"); (site / "own.css").write_text("body{background:#a00000}"); (site / "words.txt").write_text("private words")
    subprocess.run(["magick", "-size", "4x4", "xc:red", str(site / "own.png")], check=True)
    parts = """<!doctype html><link rel=stylesheet href=BASEown.css><script src=BASEown.js></script><img id=own src=BASEown.png><iframe id=f src=BASEwords.txt></iframe><script>
let out = [typeof OWN], w; const add = (n, v) => { out.push(n + "=" + v); document.title = out.join(" ") }, file = new URL("BASEwords.txt", location).href
const get = async (n, f) => { let v; try { v = await f() } catch (e) { } add(n, v || "no") }, xhr = to => new Promise(done => { const x = new XMLHttpRequest(); x.onloadend = () => done(x.responseText); x.open("GET", to); x.send() })
onload = async () => { add("own", own.naturalWidth); await get("frame", () => /private/.test(f.contentDocument.body.textContent)); await get("xhr", () => xhr(file)); await get("folder", () => xhr(new URL(".", file).href))
  await get("worker", () => new Promise((done, no) => { const k = new Worker(URL.createObjectURL(new Blob([`const x = new XMLHttpRequest(); x.open("GET", "${file}", false); try { x.send(); postMessage(x.responseText) } catch (e) { postMessage("") }`]))); k.onmessage = e => done(e.data); k.onerror = no })) }
onclick = () => { w = open(file); setTimeout(() => get("window", () => /private/.test(w.document.body.textContent)), 1200) }</script>"""
    (site / "pages/a.html").write_text(parts.replace("BASE", "../")); (down / "loose.html").write_text(parts.replace("BASE", "site/"))
    none = "undefined own=0 frame=no xhr=no folder=no worker=no"
    addr(r, f"file://{site}/pages/a.html", 3.2); r.shot("0-local"); text = said(r); ok("a local page gets no other file by itself", tabs()[0]["title"] == none, tabs()[0]["title"]); ok("and the user is asked", "only if you trust them" in text and "Downloadssitepages" in re.sub(r"\W", "", text), text)
    r.click(990, 750, pause=3.4); r.shot("0-allowed"); ok("a trusted one looks as it should", tabs()[0]["title"].startswith("number own=4") and dot(700, 600)[::-1] == (160, 0, 0), (tabs()[0]["title"], r.saved().get("localPages")))
    addr(r, f"file://{down}/loose.html", 3.2); r.shot("0-loose"); ok("that counts for the pages of its folder only", tabs()[0]["title"] == none and r.saved().get("localPages") == f"file://{site}/pages/", (tabs()[0]["title"], r.saved().get("localPages"))); text = said(r); ok("in Downloads a page is asked about alone", "Allow it?" in text, text)
    (site / "pages/deep").mkdir(); (site / "pages/deep/b.html").write_text(parts.replace("BASE", "../../")); addr(r, f"file://{site}/pages/deep/b.html", 3.2); r.shot("0-deep"); ok("and not for a folder inside it", tabs()[0]["title"] == none, tabs()[0]["title"]); addr(r, f"file://{down}/loose.html", 3.2)
    r.click(700, 600, pause=5.5); ok("nor can it read a window that it opens", any("words.txt" in t["url"] for t in tabs()) and any("window=no" in t["title"] for t in tabs()), tabs()); r.key("ctrl+w", 0.8)
    # looks like another site
    addr(r, f"http://www.mybank.cz:443-login@main.localhost:{s.port}/"); r.shot("1-user"); r.key("ctrl+l"); r.key("ctrl+c"); shown = subprocess.run(["wl-paste", "-n"], env=r.env, capture_output=True, text=True, timeout=5).stdout; ok("a user name isn't shown as the site", "mybank" not in shown and "main.localhost" in shown, shown); r.key("esc")
    addr(r, base + "/full"); r.click(700, 400, pause=1); r.shot("2-full"); ok("full screen says whose it is", dot(20, 400) == (255, 255, 255) and dot(*NOTE) != (255, 255, 255), (dot(20, 400), dot(*NOTE))); r.key("esc", 1)
    addr(r, f"http://www.mybank.cz.online-login-{'x' * 50}.{'y' * 60}.{'z' * 60}.main.localhost:{s.port}/a"); r.shot("1-long")
    # other programs
    addr(r, base + "/mail", 1.5); r.click(700, 300, pause=1.2); r.shot("3-mail"); ok("a page can't start another program", opened() == "", opened())
    r.click(1001, 750, pause=0.8); r.shot("3-opened"); ok("the user can", "mailto:a@b.cz" in opened(), opened())
    # a bar that appears under a click.
    given = lambda: "/granted" in s.paths()
    addr(r, base + "/click"); r.click(700, 400, pause=0.1); [r.click(1216, 78, pause=0.08) for _ in range(12)]; r.shot("4-bar"); ok("clicks that were meant for the page allow nothing", not given() and "/denied" not in s.paths(), s.paths()[-3:])
    time.sleep(0.7)
    r.click(1216, 78, pause=1.2); r.shot("4-allowed"); ok("a later one does", given(), s.paths()[-3:])
    addr(r, base + "/ads"); ok("blocked elsewhere", "/ads" in s.paths() and "/ad" not in s.paths()); addr(r, here + "/ads"); ok("switched off for a name without a dot", "/ad" in s.paths(), s.paths()[-3:])
    # another account can read arguments
    before = {p for p, _ in r.mine()}; addr(r, base + "/plink"); r.click(700, 400, 3, 0.6); r.shot("4-link"); r.click(828, 531, pause=0); ok("the link opens in a private window", r.wait(lambda: "/secret-place" in s.paths(), 6), s.paths()[-3:]); ok("which has no address in its arguments", any("--private" in a for _, a in r.mine()) and not any("secret-place" in a for p, a in r.mine() if p not in before), [a for p, a in r.mine() if p not in before][:3]); r.key("ctrl+q", 1.2)
    r.x.screen().root.query_tree().children[0].set_input_focus(X.RevertToParent, X.CurrentTime); r.x.sync()
    # the plug is pulled
    addr(r, base + "/a"); r.key("ctrl+t"); addr(r, base + "/b"); r.key("ctrl+t"); addr(r, base + "/"); time.sleep(4); r.shot("5-before"); r.browser.kill(); time.sleep(1.5); (data / "bookmarks.json").write_bytes(b'[\xff"mine"'); s.seen.clear(); r.start(); time.sleep(1.5); urls = [t["url"].replace(base, "") for t in tabs()]; r.shot("5-after")
    ok("open tabs survive a crash", {"/a", "/b", "/"} <= set(urls) and {"/a", "/b", "/"} <= set(s.paths()) and r.browser.poll() is None, (urls, s.paths())); r.key("ctrl+d", 1); r.key("esc"); r.shot("5-marked"); ok("bookmarks that can't be read are put aside", (data / "bookmarks.damaged").read_bytes() == b'[\xff"mine"' if (data / "bookmarks.damaged").exists() else False, list(data.iterdir()))
    done(r)
finally: r.stop()

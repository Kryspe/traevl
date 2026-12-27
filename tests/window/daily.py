"""Small things of every day: two pages side by side, the side buttons of a mouse, security keys, the size of each site, tabs that come back whole, old downloads, a restart that asks once."""
from common import *
def attach(h, b): h.send_response(200); h.send_header("Content-Type", "application/zip"); h.send_header("Content-Disposition", "attachment; filename=box.zip"); h.end_headers(); h.wfile.write(b"x" * 5000)
text = "Voda je nejrozšířenější látka na povrchu Země a bez ní by tu nebyl život, jak ho známe dnes. " * 6
size = "<script>const say=()=>fetch('/size?'+location.pathname+','+innerWidth+','+devicePixelRatio);onresize=say;say()</script>"
s = Site({**{f"/{n}": f"<title>{n.upper()}</title><body style='background:#ace'>{n}{size}<script>onclick=()=>fetch('/hit?{n}')</script>" for n in "abc"}, "/size": "", "/hit": "", "/box": attach,
          "/news": "<title>Noviny</title><body style='background:#ff0'><script>const show=n=>{document.querySelector('article')?.remove();const a=document.createElement('article');a.innerHTML='<h1>Zpráva '+n+'</h1>'+('<p>" + text + "</p>').repeat(5);document.body.append(a)};show(1);onclick=()=>{history.pushState(0,'','?2');show(2)};onpopstate=()=>show(1)</script>",
          "/key": "<title>Key</title><body style='background:#ace'><script>onclick=()=>navigator.credentials.get({publicKey:{challenge:new Uint8Array(32),rpId:location.hostname,timeout:60000,allowCredentials:[]}}).then(()=>fetch('/end?yes'),e=>fetch('/end?'+e.name))</script>", "/end": "",
          "/dirty": "<title>Dirty</title><textarea id=t style='width:900px;height:500px'></textarea><script>onbeforeunload = e => { if (t.value) e.preventDefault() }</script>"})
base = f"http://main.localhost:{s.port}"; r = Rig(53, settings={"welcomed": True, "downloadFolder": str(HOLD / "d53/down")})
asked = lambda what: [p.split("?")[1] for p in s.paths() if p.startswith(what + "?")]
session = lambda: json.loads((r.dir / "data/browser/session.json").read_text())
pic = lambda name, x, y: subprocess.run(["convert", str(r.dir / f"{name}.png"), "-format", f"%[pixel:p{{{x},{y}}}]", "info:"], capture_output=True, text=True).stdout
try:
    r.start(base + "/a"); time.sleep(0.6); r.key("ctrl+t"); addr(r, base + "/b"); r.key("ctrl+alt+s", 1); r.shot("1-split")
    wide = {p.split(",")[0]: int(p.split(",")[1]) for p in asked("/size")}; ok("two pages share the window", abs(wide["/a"] - wide["/b"]) < 12 and 400 < wide["/a"] < 600, wide)
    s.seen.clear(); r.click(1000, 500); r.click(400, 500); r.shot("1-other"); ok("a click goes right into either of them", asked("/hit") == ["a", "b"], asked("/hit"))
    r.key("ctrl+t"); addr(r, base + "/c"); r.shot("1-third"); wide = asked("/size")[-1]; r.key("ctrl+1", 0.8); r.shot("1-back"); ok("another tab has the window to itself, and the pair waits", int(wide.split(",")[1]) > 900 and pic("1-back", 1200, 600) == pic("1-back", 400, 600) and pic("1-back", 760, 600) != pic("1-back", 400, 600), wide)
    r.key("ctrl+alt+s", 0.8); r.shot("1-alone"); ok("and ends", asked("/size")[-1].startswith("/a,") and int(asked("/size")[-1].split(",")[1]) > 900, asked("/size")[-1]); r.key("ctrl+alt+s", 2.4)
    # sizes
    s.seen.clear(); [r.key("ctrl+plus", 0.3) for _ in range(2)]; r.key("ctrl+t"); addr(r, f"http://other.localhost:{s.port}/c"); r.key("ctrl+t"); addr(r, base + "/c", 1.3); got = [p.split(",")[2] for p in asked("/size") if p.startswith("/c")]
    ok("each site keeps its own size", got[-1] == "1.25" and "1" in got, got); r.key("ctrl+0")
    # a closed tab
    r.key("ctrl+t"); addr(r, base + "/a"); addr(r, base + "/b"); r.key("ctrl+w", 0.6); s.seen.clear(); r.key("ctrl+shift+t", 1); r.key("alt+Left", 1); ok("a tab comes back with its way back", asked("/size")[-1].startswith("/a,") and "/b" in s.paths(), s.paths())
    s.seen.clear(); r.click(700, 500, button=9, pause=0.8); r.click(700, 500, button=8, pause=0.8); ok("the side buttons of the mouse go forward and back", [p.split(",")[0] for p in asked("/size")] == ["/b", "/a"], s.paths())
    r.key("ctrl+t"); addr(r, base + "/key"); r.click(700, 500, pause=1.2); r.shot("2-key"); r.click(1238, 78, pause=0.8); r.shot("2-key-off"); ok("a site that asks for a security key gets an answer", asked("/end") == ["NotAllowedError"], asked("/end"))
    # an article that makes way for another without a new page
    r.key("ctrl+t"); addr(r, base + "/news", 0.8); r.click(1200, 700, pause=1.2); r.key("ctrl+alt+r", 0.9); r.shot("2-reader"); r.key("alt+Left", 1.2); r.shot("2-next"); ok("the reader doesn't keep the article before", "255,255,0" not in pic("2-reader", 300, 780) and "255,255,0" in pic("2-next", 300, 780), pic("2-next", 300, 780))
    addr(r, base + "/box", 1.4); r.key("ctrl+t"); addr(r, base + "/dirty"); r.click(600, 300); r.type("mine"); time.sleep(1.8)
    # a restart asks once and brings everything back
    r.key("ctrl+comma"); r.type("keep sites"); time.sleep(0.4); r.click(1236, 211); time.sleep(0.5); r.shot("3-changed"); before = {p for p, a in r.mine() if a.startswith(BROWSER)}
    r.click(1200, 140); time.sleep(1.4); r.shot("3-asked"); still = {p for p, a in r.mine() if a.startswith(BROWSER) or "kill -0" in a}; ok("a restart asks first and starts nothing yet", still == before, (before, still))
    r.click(890, 755, pause=0.5); there = r.wait(lambda: r.browser.poll() is not None and {p for p, a in r.mine() if a.startswith(BROWSER)} - before, 8); time.sleep(3); r.shot("3-again"); now = [a for p, a in r.mine() if a.startswith(BROWSER) or "kill -0" in a]; ok("after one yes it is there again, once", there and len(now) == 1 and r.browser.poll() is not None, now)
    sides = [t.get("side") for t in session()]; ok("the pair is kept", sorted(filter(None, sides)) == ["left", "right"], sides); r.x.screen().root.query_tree().children[0].set_input_focus(X.RevertToParent, X.CurrentTime); r.key("ctrl+shift+y", 0.8); r.shot("4-downloads"); row = r.x.screen().root.get_image(388, 220, 50, 18, X.ZPixmap, 0xffffffff).data; ok("earlier downloads are still listed", sum(v > 200 for v in row[1::4]) > 40 and "box.zip" in (r.dir / "data/browser/downloads.json").read_text(), sum(v > 200 for v in row[1::4]))
    r.key("esc"); r.key("ctrl+q", 2); done(r)
finally: r.stop()

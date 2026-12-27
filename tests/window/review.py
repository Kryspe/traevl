"""What the first customer found broken, 26 December 2026."""
from common import *
import ssl
P = {}
s = Site(P); base = f"http://main.localhost:{s.port}"
safe = Site({"/": "<title>Bad certificate</title>secret page", "/two": "<title>Two</title>two"}); key = HOLD / "bad"; key.mkdir(parents=True, exist_ok=True)
subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-keyout", key / "k.pem", "-out", key / "c.pem", "-days", "2", "-subj", "/CN=somebody.else"], check=True, capture_output=True)
context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); context.load_cert_chain(key / "c.pem", key / "k.pem"); safe.server.socket = context.wrap_socket(safe.server.socket, server_side=True)
bad = f"https://bad.localhost:{safe.port}/"
P.update({"/": "<title>One</title><body style='margin:0;font:20px sans-serif'><a href='/two' style='display:block;height:60px'>two</a><a href='/two?new' target=_blank style='display:block;height:60px'>new</a>"
                "<button style='display:block;width:100%;height:100px' onclick='document.documentElement.requestFullscreen()'>full</button><div class='ad-slot' style='height:200px;background:red'></div><p id=p>after</p>"
                "<script>document.onfullscreenchange=()=>fetch('/fs?'+!!document.fullscreenElement);onresize=()=>fetch('/size?'+innerHeight);fetch('/gpc?'+navigator.globalPrivacyControl);onload=()=>setTimeout(()=>fetch('/p?'+Math.round(p.getBoundingClientRect().top)),400)</script>",
          "/two": "<title>Two</title>two", "/three": "<title>Three</title>three", "/fs": "", "/size": "", "/gpc": "", "/p": "",
          "/v1/models": ("application/json", '{"data":[{"id":"m"}]}'), "/v1/chat/completions": ("text/event-stream", 'data: {"choices":[{"delta":{"content":"fine"}}]}\n\ndata: [DONE]\n\n')})
last = [{"url": base + f"/old{i}", "title": f"Old {i}"} for i in range(6)]
r = Rig(89, settings={"welcomed": True, "startWith": "home", "aiService": "custom", "services": {"custom": {"on": True, "url": base + "/v1", "model": "m"}}})
(r.dir / "data/browser").mkdir(parents=True, exist_ok=True); (r.dir / "data/browser/session.json").write_text(json.dumps(last))
session = lambda: json.loads((r.dir / "data/browser/session.json").read_text())
def shown():
    """What the address field says, read the way a person copies it."""
    r.key("ctrl+l", 0.1); r.key("ctrl+c", 0.15); text = subprocess.run(["wl-paste", "-n"], env=r.env, capture_output=True, text=True, timeout=5).stdout; r.key("esc", 0.15); return text
def at(name, path): got = shown(); ok(name, got == path, (got, path))
def is_tall(x, y1, y2, name): """The colours in one column of a picture"""; return subprocess.run(["magick", str(r.dir / f"{name}.png"), "-crop", f"1x{y2 - y1}+{x}+{y1}", "+repage", "-unique-colors", "-format", "%w", "info:"], capture_output=True, text=True).stdout
try:
    r.start(base + "/"); time.sleep(0.8)
    r.click(700, 85); time.sleep(0.7); at("the address follows a link", base + "/two")
    r.key("alt+left"); time.sleep(0.6); at("and Back", base + "/"); r.key("alt+right"); time.sleep(0.6); at("and Forward", base + "/two")
    r.key("alt+left"); time.sleep(0.5); r.click(700, 145); time.sleep(0.8); at("and a link in a new tab", base + "/two?new"); r.key("ctrl+w")
    fake = f"http://xn--pple-43d.localhost:{s.port}/two"; addr(r, fake); at("a name with a foreign letter that looks like ours is shown as it is", fake); r.key("alt+left"); time.sleep(0.6)
    r.move(700, 85, 0.5); r.shot("1-hover")
    ok("GPC is visible to scripts", "/gpc?true" in s.paths(), s.paths()); ok("an empty ad box takes no room", any(p.startswith("/p?") and int(p[3:]) < 300 for p in s.paths()), [p for p in s.paths() if p.startswith("/p")])
    fs = lambda: [p for p in s.paths() if p.startswith("/fs")][-1:]
    r.click(700, 230); time.sleep(0.9); ok("a page gets the whole screen", fs() == ["/fs?true"], fs()); r.shot("2-full"); r.key("esc"); time.sleep(0.8); ok("Esc leaves it", fs() == ["/fs?false"], fs())
    r.click(700, 230); time.sleep(0.9); r.key("F11"); time.sleep(0.8); ok("F11 leaves it", fs() == ["/fs?false"], fs()); r.shot("3-back")
    r.click(700, 230); time.sleep(0.9); r.key("ctrl+w"); time.sleep(0.8); r.shot("4-closed"); addr(r, base + "/"); at("closing the tab leaves it too", base + "/")
    r.key("F11"); time.sleep(0.7); r.move(700, 400); r.shot("5-wide"); r.move(700, 0, 0.6); r.shot("6-peek"); r.move(700, 400, 0.6); r.key("F11"); time.sleep(0.5)
    n = len([p for p in s.paths() if p.startswith("/v1/chat")]); r.key("ctrl+j"); r.key("ctrl+comma"); time.sleep(0.4); r.click(1080, 757); r.type("why", True); time.sleep(1.2); r.shot("7-asked")
    ok("a question asked over the settings is answered", len([p for p in s.paths() if p.startswith("/v1/chat")]) == n + 1); r.key("ctrl+j")
    addr(r, bad, 1.2); r.shot("8-certificate"); ok("a bad certificate stops the page", "/" not in safe.paths(), safe.paths())
    r.key("ctrl+q"); time.sleep(1.2); ok("tabs from last time wait on", len(session()) >= 7 and sum("/old" in t["url"] for t in session()) == 6, session()); done(r)
finally: r.stop()

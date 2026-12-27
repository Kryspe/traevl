"""What the customer found broken the second time, 26 December 2026."""
from common import *
import ssl
P = {}
s = Site(P); base = f"http://main.localhost:{s.port}"
safe = Site({"/": "<title>Bad certificate</title>secret"}); key = HOLD / "bad2"; key.mkdir(parents=True, exist_ok=True)
subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-keyout", key / "k.pem", "-out", key / "c.pem", "-days", "2", "-subj", "/CN=somebody.else"], check=True, capture_output=True)
context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); context.load_cert_chain(key / "c.pem", key / "k.pem"); safe.server.socket = context.wrap_socket(safe.server.socket, server_side=True)
def attach(h, b): h.send_response(200); h.send_header("Content-Type", "application/zip"); h.send_header("Content-Disposition", "attachment; filename=box.zip"); h.end_headers(); h.wfile.write(b"x" * 5000)
P.update({f"/{i}": f"<title>Page {i}</title><script>const seen=()=>document.hidden||fetch('/seen{i}');document.onvisibilitychange=seen;seen()</script><h1>{i}</h1>" for i in range(16)})
P.update({f"/seen{i}": "" for i in range(16)}); P.update({"/box": attach, "/yes": "", "/no": "",
    "/cam": "<title>Camera</title><script>navigator.mediaDevices.getUserMedia({video:true}).then(()=>fetch('/yes'),()=>fetch('/no'))</script>camera"})
r = Rig(90, settings={"welcomed": True, "tabs": "top", "downloadFolder": str(HOLD / "d90/down")})
r.env["QTWEBENGINE_CHROMIUM_FLAGS"] = "--use-fake-device-for-media-stream"
(r.dir / "data/browser").mkdir(parents=True, exist_ok=True)
tabs = lambda: len(json.loads((r.dir / "data/browser/session.json").read_text()))
red = lambda name: int(subprocess.run(["magick", str(r.dir / f"{name}.png"), "-crop", "900x600+200+110", "+repage", "-fuzz", "6%", "-fill", "white", "+opaque", "#f7768e", "-format", "%[fx:int(w*h*(1-mean))]", "info:"], capture_output=True, text=True).stdout or 0)
try:
    r.start(base + "/0"); time.sleep(0.8)
    for i in (1, 2): r.key("ctrl+t"); addr(r, f"{base}/{i}", 0.7)
    s.seen.clear(); r.key("f11", 0.8); r.move(640, 400); r.move(640, 0, 0.5)
    for y in (20, 40, 55, 70): r.move(100, y, 0.12)
    r.shot("1-f11"); r.click(100, 74); time.sleep(0.5); ok("a tab can be clicked in full screen", "/seen0" in s.paths(), s.paths())
    r.move(640, 400, 0.5); r.shot("2-f11-page"); r.key("f11", 0.8)
    for i in range(3, 15): r.key("ctrl+t", 0.15); addr(r, f"{base}/{i}", 0.35)
    r.key("ctrl+1", 0.6); r.wait(lambda: tabs() == 15, 5); r.shot("3-many")
    row = lambda: r.x.screen().root.get_image(10, 60, 1100, 30, X.ZPixmap, 0xffffffff).data
    was = row()
    for _ in range(3): r.click(1189, 74)
    time.sleep(1.8); r.shot("4-moved"); ok("the arrow moves the tabs and closes none", tabs() == 15 and row() != was, (tabs(), row() != was))
    s.seen.clear(); r.click(1100, 74); time.sleep(0.5); ok("the last ones are reached", bool({"/seen12", "/seen13", "/seen14"} & set(s.paths())), s.paths())

    view = lambda: r.x.screen().root.get_image(300, 120, 900, 560, X.ZPixmap, 0xffffffff).data
    r.key("ctrl+t"); addr(r, f"https://bad.localhost:{safe.port}/", 1.2); r.shot("5-warning"); warned = view(); addr(r, base + "/box", 1.5); r.shot("6-still")
    ok("a download leaves the certificate warning", (r.dir / "down/box.zip").exists() and not any(p == "/" for p in safe.paths()) and sum(a != b for a, b in zip(view(), warned)) < len(warned) / 200 and sum(warned[1::4]) > 100000, (sum(a != b for a, b in zip(view(), warned)), len(warned)))
    r.click(228, 26); r.shot("7-panel"); r.key("esc")
    addr(r, "http://main.localhost:1/", 1.5); r.click(228, 26); r.shot("8-failed"); r.key("esc")

    addr(r, base + "/cam", 1.2); r.shot("9-camera"); r.click(1200, 124); ok("the camera is allowed", r.wait(lambda: "/yes" in s.paths(), 4), s.paths()[-3:])
    r.key("ctrl+r"); ok("and not asked about again", r.wait(lambda: s.paths().count("/yes") == 2, 4), s.paths()[-4:]); r.click(228, 26); r.shot("10-given"); r.key("esc")
    r.key("ctrl+q", 1.2); r.browser.wait(8)

    r.start("--private", base + "/1"); time.sleep(0.8); r.key("ctrl+w", 0.5)
    ok("a private window ends with its last tab", r.wait(lambda: r.browser.poll() is not None, 5) and r.browser.returncode == 0, r.browser.poll())
    done(r)
finally: r.stop()

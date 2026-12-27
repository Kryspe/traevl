"""Moving the tabs around, bookmarks in folders, opening a bad certificate anyway."""
from common import *
import ssl
key = HOLD / "bad2"; key.mkdir(parents=True, exist_ok=True)
subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-keyout", key / "k.pem", "-out", key / "c.pem", "-days", "2", "-subj", "/CN=somebody.else"], check=True, capture_output=True)
safe = Site({"/": "<title>Bad certificate</title>secret page"}); context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); context.load_cert_chain(key / "c.pem", key / "k.pem"); safe.server.socket = context.wrap_socket(safe.server.socket, server_side=True)
s = Site({"/": "<title>One</title>one"}); base = f"http://main.localhost:{s.port}"
r = Rig(87, settings={"welcomed": True, "bookmarksBar": True})
marks = r.dir / "data/browser/bookmarks.json"; marks.parent.mkdir(parents=True, exist_ok=True)
marks.write_text(json.dumps([{"url": base + "/", "title": "One"}, {"url": "https://b.example/", "title": "Beta", "folder": "School"}, {"url": "https://a.example/", "title": "Alpha", "folder": "School"}]))
settings = r.dir / "config/browser/settings.json"
def colours(name, x, y1, y2): return int(subprocess.run(["magick", str(r.dir / f"{name}.png"), "-crop", f"1x{y2 - y1}+{x}+{y1}", "+repage", "-unique-colors", "-format", "%w", "info:"], capture_output=True, text=True).stdout or 0)
try:
    r.start(base + "/"); time.sleep(0.5); r.key("ctrl+shift+o"); time.sleep(0.4); r.shot("1-folders")
    r.key("ctrl+comma"); r.click(330, 248); time.sleep(0.4); r.shot("2-bars")
    for name, downs in (("right", 1), ("top", 1), ("left", 2)):
        r.click(1130, 235, pause=0.5); [r.key("down" if name != "left" else "up", 0.1) for _ in range(downs)]; r.key("enter"); time.sleep(0.6); r.shot("3-" + name)
        ok("tabs move: " + name, r.wait(lambda: r.saved().get("tabs", "left") == name, 3), r.saved())
    ok("the sidebar is whole again", colours("3-left", 40, 60, 780) > 3, colours("3-left", 40, 60, 780)); r.key("esc")
    addr(r, f"https://bad.localhost:{safe.port}/", 1.2); r.shot("4-warning"); ok("a bad certificate stops the page", not safe.paths())
    r.click(626, 542, pause=1.2); r.shot("5-anyway"); ok("it opens when the user insists", "/" in safe.paths(), safe.paths())
    r.key("alt+left"); time.sleep(0.7); r.shot("6-back"); r.key("alt+right"); time.sleep(0.7); r.shot("7-again"); done(r)
finally: r.stop()

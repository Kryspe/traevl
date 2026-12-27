"""What must neither be lost nor come back: a cancelled download, sign-ins and what sites keep, both warnings at once."""
import threading
from common import *
slow = threading.Event()
def big(h, b): h.send_response(200); h.send_header("Content-Type", "application/zip"); h.send_header("Content-Disposition", "attachment; filename=big.zip"); h.send_header("Content-Length", "9000"); h.end_headers(); h.wfile.write(b"x" * 5000); h.wfile.flush(); slow.wait(60)
keeps = "<title>Keeps</title>keeps<script>fetch('/had?' + (localStorage.draft ?? 'nothing')); localStorage.draft = 'mine'</script>"
s = Site({"/big": big, "/keeps": keeps, "/had": ""}); base = f"http://main.localhost:{s.port}"
r = Rig(57, settings={"flags": "--mark-of-old", "welcomed": True, "downloadFolder": str(HOLD / "d57/down"), "askWhere": True})
had = lambda: [p.split("?")[1] for p in s.paths() if p.startswith("/had?")]
try:
    r.start(base + "/keeps"); time.sleep(1); addr(r, base + "/keeps", 1); ok("a site keeps something", had() == ["nothing", "mine"], had())
    # signing out
    r.key("ctrl+comma"); r.type("sign out"); time.sleep(0.5); r.shot("1-search"); r.click(710, 227, pause=0.8); r.shot("1-asks"); r.key("esc", 0.6); r.shot("1-left"); s.seen.clear(); r.click(958, 754, pause=0)
    ok("it starts again by itself", r.wait(lambda: r.browser.poll() is not None and had(), 12)); time.sleep(1); given = [open(f"/proc/{p}/environ").read() for p, a in r.mine() if a.split(" ")[0] == BROWSER]; ok("switches of the engine come from the settings alone, not from the copy before", len(given) == 1 and "mark-of-old" not in given[0], len(given)); r.shot("1-again"); ok("and nothing is left of it", had()[:1] == ["nothing"], had())
    s.seen.clear(); addr(r, base + "/keeps", 1); ok("only once", had() == ["mine"], had())
    # a cancelled download
    addr(r, base + "/big", 1.4); r.type("there"); r.key("enter", 1); running = "/big" in s.paths(); alive = lambda: [a for _, a in r.mine() if a.split(" ")[0] == BROWSER]; r.key("ctrl+q", 1.2); r.shot("2-asks"); running = running and bool(alive()); r.key("ctrl+shift+y", 0.8); r.shot("2-running"); r.click(1120, 211, pause=0.8); r.shot("2-cancelled"); r.key("esc")
    r.key("ctrl+q", 1.5); r.shot("2-closed"); ok("a download that runs does hold it up", running); ok("a cancelled one doesn't", not (left := [a for _, a in r.mine() if a.startswith(BROWSER)]), left)
    done(r)
finally: slow.set(); r.stop()

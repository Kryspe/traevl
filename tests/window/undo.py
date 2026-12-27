"""Things that can be taken back, and questions that don't cover each other."""
from common import *
def file(h, b): h.send_response(200); h.send_header("Content-Disposition", "attachment; filename=box.zip"); h.end_headers(); h.wfile.write(b"x")
dirty = "<textarea id=t style='width:900px;height:500px'></textarea><script>onbeforeunload = e => { if (t.value) e.preventDefault() }</script>"
s = Site({"/a": "<title>A</title>a", "/b": "<title>B</title>b", "/box": file, "/one": "<title>One</title>" + dirty, "/two": "<title>Two</title>" + dirty, "/print": "<title>Ticket</title>ticket<script>setTimeout(print, 300)</script>"})
base = f"http://main.localhost:{s.port}"; r = Rig(56, settings={"welcomed": True, "downloadFolder": str(HOLD / "d56/down")}); down = r.dir / "down"
data = lambda name: json.loads((r.dir / "data/browser" / name).read_text()); urls = lambda: [t["url"].replace(base, "") for t in data("session.json")]
try:
    r.start(base + "/a"); addr(r, base + "/b"); addr(r, base + "/box", 1.5)
    # the history and what hangs on it
    r.key("ctrl+h", 0.6); r.shot("1-history"); r.click(1107, 146, pause=0.8); r.shot("1-cleared"); ok("the history goes, and the list of downloads", data("downloads.json") == [], data("downloads.json"))
    r.click(816, 762, pause=0.8); r.shot("1-undone"); ok("Undo brings the downloads back", [d["downloadFileName"] for d in data("downloads.json")] == ["box.zip"], data("downloads.json"))
    r.key("esc"); s.seen.clear(); r.key("alt+Left", 1.2); r.shot("1-back"); ok("and the way back", "/a" in s.paths(), s.paths())
    # a page that prints itself
    addr(r, base + "/print", 1.5); r.shot("2-print"); before = [p.name for p in down.iterdir()]; r.click(824, 762, pause=2); ok("a page is printed only on the user's word", not any("pdf" in n for n in before) and any(p.name.startswith("Ticket") for p in down.iterdir()), (before, list(down.iterdir())))
    # close the others. One that was closed before on purpose stays closed
    r.key("ctrl+t"); addr(r, base + "/a"); r.key("ctrl+w", 0.6)
    for n in ("one", "two"): r.key("ctrl+t"); addr(r, f"{base}/{n}"); r.click(600, 300); r.type("mine")
    r.click(100, 111, button=3, pause=0.5); r.shot("3-menu"); r.click(200, 390, pause=1.5); r.shot("3-asked"); time.sleep(2); ok("one question for both", urls() == ["/print", "/one", "/two"], urls())
    r.click(877, 762, pause=3); r.shot("3-closed"); ok("and one answer", urls() == ["/print"], urls())
    r.click(785, 762, pause=2.5); r.shot("3-back"); ok("Undo brings back those two", urls() == ["/print", "/one", "/two"], urls())
    done(r)
finally: r.stop()

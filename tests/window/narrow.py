"""Half a screen: everything can still be reached, and nothing pushes the page out."""
from common import *
s = Site({"/": "<title>Front</title><body style='margin:0;background:#a00000'><input autofocus>", "/a": "<title>A</title>a", "/granted": "", "/denied": "", "/dirty": "<title>Dirty</title><textarea id=t autofocus style='width:500px;height:500px'></textarea><script>onbeforeunload = e => { if (t.value) e.preventDefault() }</script>", "/ask": "<title>Ask</title><body style='margin:0'><button style='position:fixed;inset:0;width:100%;height:100%' onclick='Notification.requestPermission().then(p=>fetch(\"/\"+p))'>x</button>"})
base = f"http://main.localhost:{s.port}"; r = Rig(59, settings={"startWith": "tabs"}, half=True)
dot = lambda x, y: tuple(r.x.screen().root.get_image(x, y, 1, 1, X.ZPixmap, 0xffffffff).data[:3][::-1])
RED = (160, 0, 0)
try:
    r.start(); r.shot("0-welcome"); r.click(100, 760, pause=0.6); r.shot("0-started"); ok("the way on is always in sight", r.saved().get("welcomed") is True, r.saved())
    addr(r, base + "/"); r.shot("1-page"); ok("the page has the whole width", dot(20, 400) == RED and dot(620, 400) == RED, (dot(20, 400), dot(620, 400)))
    r.click(24, 26, pause=0.6); r.shot("2-tabs"); ok("the tabs lie over it", dot(100, 400) != RED and dot(500, 400) == RED, (dot(100, 400), dot(500, 400))); r.click(500, 500, pause=0.8); r.move(500, 520); r.shot("2-gone")
    ok("and go away again", dot(100, 400) == RED, dot(100, 400)); r.key("ctrl+j", 0.8); r.shot("3-ai"); ok("Ask AI has room", dot(20, 400) != RED and dot(620, 400) != RED)
    addr(r, base + "/"); r.shot("3-left"); ok("a new address puts it away", dot(20, 400) == RED and dot(620, 400) == RED, (dot(20, 400), dot(620, 400))); r.key("ctrl+j", 0.8); r.key("ctrl+j", 0.5)
    addr(r, base + "/ask"); r.click(300, 500, pause=1); r.shot("4-asks"); r.click(588, 106, pause=1.2); r.shot("4-allowed"); ok("a question can be answered", "/granted" in s.paths(), s.paths()[-2:])
    grab = lambda: r.x.screen().root.get_image(10, 60, 620, 700, X.ZPixmap, 0xffffffff).data
    low = lambda: r.x.screen().root.get_image(10, 200, 620, 560, X.ZPixmap, 0xffffffff).data     # without the blinking cursor
    r.key("ctrl+j", 0.8); panel = grab(); r.key("ctrl+comma", 0.6); r.shot("5-settings"); settings = grab(); rest = low(); ok("settings come to the front", settings != panel); r.key("ctrl+j", 0.8); r.key("ctrl+comma", 0.6); ok("also when they are open behind it", low() == rest); r.type("search with"); time.sleep(0.5); r.shot("5-row"); ok("and find something", grab() != settings); r.key("esc"); r.key("ctrl+h", 0.6); r.shot("6-history"); ok("the history too", grab() != settings and dot(20, 400) != (255, 255, 255)); r.key("esc")
    # what is written there waits while it is away
    addr(r, base + "/"); r.key("ctrl+shift+j", 0.8); r.key("ctrl+f", 0.6); r.shot("6-find"); ok("so does the field to search the page", dot(320, 500) == RED, dot(320, 500)); r.key("esc")
    addr(r, base + "/dirty"); r.click(300, 300); r.type("mine"); r.key("ctrl+j", 0.8); r.shot("6-panel"); clear = dot(320, 742); r.key("ctrl+q", 1.5); r.shot("6-asked"); ok("a question lies above Ask AI", r.browser.poll() is None and dot(320, 742) != clear, (dot(320, 742), clear)); r.key("ctrl+j", 0.5); r.click(300, 300); r.key("ctrl+a"); r.key("backspace")
    # the button is at one end of the window and the list at the other
    now = r.saved(); r.key("ctrl+q"); r.wait(lambda: r.browser.poll() is not None, 6); r.settings({**now, "tabs": "right"}); r.start(); addr(r, base + "/"); r.click(24, 26, pause=1.8); r.shot("7-right"); ok("the tabs wait at the other end", dot(560, 400) != RED and dot(100, 400) == RED, (dot(560, 400), dot(100, 400)))
    r.key("esc", 0.6); ok("Escape puts them away", dot(560, 400) == RED, dot(560, 400))
    done(r)
finally: r.stop()

"""What makes a long day easier: spelling, the reader, sites that never sleep. Downloads two dictionaries."""
from common import *
words = "Voda je nejrozšířenější látka na povrchu Země a bez ní by tu nebyl život, jak ho známe dnes. " * 6
s = Site({"/write": "<title>-</title><textarea id=t autofocus spellcheck=true lang=cs style='font:40px sans-serif;width:900px;height:300px' oninput='document.title=this.value'></textarea>",
          "/news": f"<title>Voda | Noviny</title><body style='background:#ff0'><nav><a href=/x>Menu</a> <a href=/x>Sport</a></nav><div class=ad>BUY NOW</div><article><h1>Voda</h1><p class=byline>Jana Malá</p>{''.join(f'<p>{words}</p>' for _ in range(5))}<p><a href=/write>dál</a></p></article><script>document.title += ''</script>",
          "/plain": "<title>Plain</title><p>short</p>", "/chat": "<title>Chat</title><script>setInterval(() => fetch('/still'), 200)</script>", "/quiet": "<title>Quiet</title><script>setInterval(() => fetch('/frozen'), 200)</script>", "/still": "", "/frozen": ""})
base = f"http://main.localhost:{s.port}"
r = Rig(48, online=True, settings={"welcomed": True, "awake": "www.chat.localhost", "freezeAfter": 0}); r.env.update(LC_ALL="", LANG="en_US.UTF-8", LC_TIME="cs_CZ.UTF-8")
title = lambda i: json.loads((r.dir / "data/browser/session.json").read_text())[i]["title"]
try:
    r.start(base + "/write"); words = r.dir / "data/browser/dictionaries"
    ok("the dictionaries of this computer arrive", r.wait(lambda: sorted(f.name for f in words.glob("*")) == ["cs.bdic", "en.bdic"], 40), list(words.glob("*")))
    time.sleep(1); r.click(600, 200); r.type("hello kravva "); time.sleep(1); r.shot("1-wavy"); r.click(400, 90, button=3); time.sleep(0.5); r.shot("1-menu"); r.click(440, 112); time.sleep(2.6)
    ok("a word is corrected", title(0).startswith("hello k") and "kravva" not in title(0), title(0))
    r.key("ctrl+t"); addr(r, base + "/news", 1.8); r.shot("2-page"); r.key("ctrl+alt+r", 0.8); r.shot("2-reader"); r.key("ctrl+alt+r", 0.8); r.shot("2-back")
    pic = lambda name, x, y: subprocess.run(["convert", str(r.dir / f"{name}.png"), "-format", f"%[pixel:p{{{x},{y}}}]", "info:"], capture_output=True, text=True).stdout
    ok("the reader shows the article in the browser's own colours", "255,255,0" in pic("2-page", 300, 780) and "0,0,0" in pic("2-reader", 300, 780), pic("2-reader", 300, 780)); ok("and gives the page back as it was", pic("2-back", 300, 780) == pic("2-page", 300, 780))
    r.key("ctrl+t"); addr(r, base + "/plain", 1.5); r.key("ctrl+alt+r", 0.6); r.shot("3-none")
    r.key("ctrl+t"); addr(r, f"http://chat.localhost:{s.port}/chat"); r.key("ctrl+t"); addr(r, base + "/quiet"); r.key("ctrl+t"); addr(r, base + "/plain", 5); count = lambda: [s.paths().count(p) for p in ("/still", "/frozen")]; a = count(); time.sleep(4); b = count(); ok("a site that never sleeps goes on, the others pause", b[0] >= a[0] + 3 and b[1] == a[1], (a, b))
    r.click(100, 235, 3); time.sleep(0.4); r.shot("4-menu"); r.key("esc"); r.key("ctrl+comma"); r.type("spelling"); time.sleep(0.4); r.shot("5-settings"); r.key("esc"); r.key("ctrl+t"); addr(r, "no-such-place.invalid", 2.5); r.shot("6-nowhere"); r.key("ctrl+q", 1.5); done(r)
finally: r.stop()

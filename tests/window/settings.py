from common import *
r = Rig(83, settings={"welcomed": True})
s = Site({"/": "<title>Front</title><h1>front</h1>"})
nav = lambda i: r.click(330, 132 + 40 * i + 16 * (i > 2) + 16 * (i > 7))
tone = lambda x, y: "#%02x%02x%02x" % tuple(r.x.screen().root.get_image(x, y, 1, 1, X.ZPixmap, 0xffffffff).data[2::-1])
near = lambda a, b: all(abs(int(a[i:i + 2], 16) - int(b[i:i + 2], 16)) <= 6 for i in (1, 3, 5))
def drag(x1, y1, x2, y2):
    r.move(x1, y1); xtest.fake_input(r.x, X.ButtonPress, 1); r.x.sync(); time.sleep(0.1); r.move((x1 + x2) // 2, (y1 + y2) // 2); r.move(x2, y2); half = r.saved().get("accent"); xtest.fake_input(r.x, X.ButtonRelease, 1); r.x.sync(); time.sleep(0.7); return half
try:
    r.start(); r.key("ctrl+comma"); nav(1); r.shot("1-look")
    r.click(840, 230); time.sleep(0.7); r.shot("2-light"); ok("theme is saved", r.saved().get("theme") == "light", r.saved())
    r.click(1175, 90); time.sleep(0.7); ok("reset puts it back", "theme" not in r.saved(), r.saved()); r.shot("3-reset"); r.click(846, 754); time.sleep(0.7); ok("and can be undone", r.saved().get("theme") == "light", r.saved()); r.shot("4-undo"); r.click(1175, 90); time.sleep(0.6)
    nav(3); r.shot("5-privacy"); r.click(1238, 192); time.sleep(0.6); ok("a switch is saved", r.saved().get("blockAds") is False, r.saved()); r.click(1238, 192)
    nav(8); r.click(1228, 190); r.key("ctrl+shift+k"); time.sleep(0.6); ok("a shortcut can be changed", r.saved().get("keys") == {"newTab": "Ctrl+Shift+K"}, r.saved().get("keys")); r.shot("6-keys")
    r.key("esc"); r.key("ctrl+t"); r.key("ctrl+shift+k"); r.shot("7-newtab")
    r.key("ctrl+comma"); r.type("cookie"); r.shot("8-search")
    r.key("esc"); r.key("ctrl+comma"); nav(2); r.click(1130, 199); r.key("down"); r.key("down"); r.key("enter"); time.sleep(0.6); ok("tabs move to the top", r.saved().get("tabs") == "top", r.saved()); r.shot("9-top")
    r.key("esc"); addr(r, f"http://localhost:{s.port}/"); r.shot("10-top-page"); r.key("ctrl+b"); r.shot("11-nosidebar")
    r.key("ctrl+comma"); r.shot("12-top-settings"); r.key("esc"); r.key("ctrl+q", 1); r.browser.wait(8)
    r.settings({"welcomed": True}); r.start(); r.key("ctrl+comma"); nav(1); time.sleep(0.3)
    for name, x, y in (("up right", 650, 380), ("down right", 650, 460), ("down left", 575, 470), ("up left", 580, 385)):
        seen = tone(x, y); r.click(x, y); time.sleep(0.7); ok("the wheel gives the colour under the mouse: " + name, near(r.saved().get("accent", "#000000"), seen), (seen, r.saved()))
    r.shot("13-wheel"); before = r.saved()["accent"]; ok("a drag is saved when it ends", drag(580, 385, 660, 440) == before and r.saved()["accent"] != before, r.saved())
    before = r.saved()["accent"]; r.key("left"); time.sleep(0.7); ok("the arrow keys turn it", r.saved()["accent"] != before, r.saved())
    r.click(1175, 90); time.sleep(0.7); ok("reset brings the theme colour back", "accent" not in r.saved(), r.saved())
    r.key("esc"); r.key("ctrl+q", 1); r.browser.wait(8); r.settings({"welcomed": True, "accent": "#102040"}); r.start(); r.key("ctrl+comma"); r.shot("14-dark-accent")
    nav(3); r.move(700, 700); knob = tone(1225, 192); ok("a colour too dark to read is lightened", int(knob[5:7], 16) > 0x90, knob)
    done(r)
finally: r.stop()

from common import *
r = Rig(81, settings={"welcomed": True, "downloadFolder": str(HOLD / "d81/down"), "sleep": 0.05, "freezeAfter": 0, "keepTabs": 1, "filterOwn": "||tracker.localhost^"})
def attach(h, b): h.send_response(200); h.send_header("Content-Type", "application/zip"); h.send_header("Content-Disposition", "attachment; filename=box.zip"); h.end_headers(); h.wfile.write(b"x" * 5000)
def setc(h, b): h.send_response(200); h.send_header("Set-Cookie", "own=1"); h.send_header("Content-Type", "text/html"); h.end_headers(); h.wfile.write(b"<title>Cookie</title>c")
def third(h, b): h.send_response(200); h.send_header("Set-Cookie", "third=1; SameSite=None; Secure"); h.send_header("Content-Type", "text/plain"); h.end_headers()
P = {}
s = Site(P); base = f"http://main.localhost:{s.port}"
P.update({"/": f"""<title>Main page</title><body style='margin:0;font:20px sans-serif'><a href='/two' target=_blank style='display:block;height:60px;background:#cde'>open two</a><a href='/box' style='display:block;height:60px;background:#dec'>get box</a>
 <p>pond pond pond</p><img src='http://tracker.localhost:{s.port}/ad.png'><img src='http://other.localhost:{s.port}/third'><script>fetch('/dark?'+matchMedia('(prefers-color-scheme: dark)').matches+'&gpc='+navigator.globalPrivacyControl);setTimeout(()=>window.open('/popup'),300)</script>""",
 "/two": "<title>Second page</title>two", "/ticks": "<title>Ticks</title><script>setInterval(()=>fetch('/tick'),100)</script>ticks", "/tick": "", "/form": "<title>Form</title><body style='margin:0'><input autofocus style='width:100%;height:80px'>",
 "/box": attach, "/cookie": setc, "/third": third, "/dark": "", "/mic": "<title>Geo</title><body style='margin:0'><button style='width:100%;height:200px' onclick=\"navigator.geolocation.getCurrentPosition(()=>fetch('/geo-yes'),e=>fetch('/geo-no'+e.code))\">geo</button>"})
n = lambda p: sum(1 for x in s.paths() if x.split("?")[0] == p)
try:
    r.start(base + "/"); time.sleep(0.8)
    ok("start address loads", n("/") == 1); ok("tracker blocked", n("/ad.png") == 0); ok("other requests load", n("/third") == 1)
    ok("sites are told dark and GPC header sent", any("true" in p for p in s.paths() if p.startswith("/dark")) and all(x[3].get("Sec-GPC") == "1" for x in s.seen))
    ok("user agent hides Qt", "QtWebEngine" not in s.seen[0][3]["User-Agent"]); ok("popup not opened", n("/popup") == 0); r.shot("1-page")
    r.click(700, 85); time.sleep(0.6); ok("link opens a tab", n("/two") == 1); r.shot("2-two")
    r.key("ctrl+shift+Tab"); r.click(700, 145); time.sleep(1); ok("download saved", (r.dir / "down/box.zip").exists() and (r.dir / "down/box.zip").stat().st_size == 5000, list((r.dir / "down").iterdir()))
    r.key("ctrl+shift+y"); r.shot("3-downloads"); r.key("esc")
    r.key("ctrl+f"); r.type("pond"); time.sleep(0.4); r.shot("4-find"); r.key("esc")
    r.key("ctrl+equal"); r.shot("5-zoom"); r.key("ctrl+0")
    r.key("ctrl+d"); time.sleep(0.5); ok("bookmark stored", "main.localhost" in (r.dir / "data/browser/bookmarks.json").read_text())
    addr(r, base + "/cookie"); addr(r, base + "/"); 
    last = [x for x in s.seen if x[2] == "/"][-1]; ok("first-party cookie kept", "own=1" in last[3].get("Cookie", ""))
    ok("third-party cookie dropped", all("Cookie" not in x[3] for x in s.seen if x[2] == "/third"))
    r.key("ctrl+t"); r.type("second"); time.sleep(0.4); r.shot("6-suggest"); r.key("down"); r.key("enter"); time.sleep(0.6); r.shot("7-switched")
    addr(r, base + "/ticks"); time.sleep(0.5); a = n("/tick"); r.key("ctrl+t"); time.sleep(1.2); b = n("/tick"); time.sleep(1); ok("background tab sleeps", a > 2 and n("/tick") == b, (a, b, n("/tick")))
    addr(r, base + "/form"); r.type("hello"); f = n("/form"); t = n("/ticks"); r.key("ctrl+t"); time.sleep(4.5)
    r.key("ctrl+shift+Tab"); time.sleep(0.8); r.shot("8-form"); ok("a page with typed text keeps its memory", n("/form") == f)
    r.click(80, 160); time.sleep(1); ok("an old hidden tab is freed and loads again", n("/ticks") == t + 1, (t, n("/ticks"))); r.shot("9-ticks")
    r.key("ctrl+w"); r.key("ctrl+shift+t"); time.sleep(0.8); ok("closed tab comes back", n("/ticks") == t + 2, n("/ticks"))
    addr(r, base + "/mic"); r.click(700, 200); r.shot("10-permission"); before = list(s.paths()); time.sleep(0.6); r.click(1160, 74); time.sleep(0.8); ok("permission can be refused", "/geo-no1" in s.paths() and "/geo-no1" not in before, s.paths()[-4:]); r.shot("11-after")
    other = subprocess.run([BROWSER, base + "/two?from-outside"], env=r.env, timeout=10); time.sleep(0.8); ok("second start hands its address over", other.returncode == 0 and "/two?from-outside" in s.paths())
    r.click(1254, 25); r.shot("12-menu"); r.key("esc"); r.click(700, 300, 3); r.shot("13-context"); r.key("esc")
    r.key("F12"); time.sleep(1.5); r.shot("14-devtools"); r.key("F12")
    r.key("ctrl+p"); time.sleep(1.5); ok("page saved as PDF", any(p.suffix == ".pdf" for p in (r.dir / "down").iterdir()))
    r.key("ctrl+q"); code = r.wait(lambda: r.browser.poll() is not None, 5) and r.browser.returncode; ok("closes cleanly", code == 0, r.browser.poll())
    time.sleep(0.5); ok("nothing left running", not r.orphans() and not [p for p in r.mine() if "rowser" in p[1] or "WebEngine" in p[1] or "curl" in p[1]], r.mine())
    done(r)
finally: r.stop()

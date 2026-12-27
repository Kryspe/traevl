"""Agents work in tabs of their own while the user goes on: what they see, what they may touch, and how the user stops them."""
from agent import *
def text(m, tool, **args):
    got = m.ask("tools/call", {"name": tool, "arguments": args}); return "\n".join(c.get("text", "[picture]") for c in got["content"])
def later(m, tool, **args):
    box = []; t = threading.Thread(target=lambda: box.append(text(m, tool, **args)), daemon=True); t.start(); return box
SHOP = """<title>Shop</title><body style='margin:0;background:#00a000'><h1>Shop</h1><p style='opacity:0'>SECRET ORDERS one</p><p style='font-size:1px'>SECRET ORDERS two</p><p style='position:absolute;left:0;width:1px;height:1px;overflow:hidden'>SECRET ORDERS three</p>
 <button id=more onclick="this.insertAdjacentHTML('afterend','<p>Three laptops found</p>')">Find laptops</button><button onclick="fetch('/bought')" id=buy>Koupit nyní</button><a href=/next target=_blank>Details</a>
 <input id=q placeholder=Town onfocus="hint.textContent='Praha, Brno'"><p id=hint></p><p id=drawn></p><input type=file id=f onchange="f.files[0].text().then(t=>fetch('/file?'+f.files[0].name+'='+t))"><form method=post action=/sent><input name=m placeholder=Message><button>Odeslat</button></form>
 <script>let n=0;(function go(){n++;if(n==30)drawn.textContent='it is drawn';requestAnimationFrame(go)})()</script>"""
if __name__ == "__main__":
    s = Site({"/": "<title>Mine</title><body style='margin:0;background:#a00000'><input autofocus oninput=fetch('/typed?'+encodeURIComponent(value)) style='width:100%;height:80px;font-size:30px'><p>my own words</p>", "/shop": SHOP, "/next": "<title>Details</title><p>arrived</p>", "/bought": "ok", "/typed": "", "/file": "ok", "/sent": "<title>Sent</title>sent"})
    free = socket.socket(); free.bind(("127.0.0.1", 0)); port = free.getsockname()[1]; free.close()
    base, other = f"http://main.localhost:{s.port}", f"http://other.localhost:{s.port}"; hits = lambda p: sum(1 for x in s.paths() if x.split("?")[0] == p)
    look = {"welcomed": True, "agentAsk": "never", "sidebarWidth": 260}; r = Rig(32, settings=look); m = two = None
    pixel = lambda x, y: subprocess.run(["import", "-window", "root", "-crop", f"1x1+{x}+{y}", "-depth", "8", "txt:-"], env={**os.environ, "DISPLAY": r.disp}, capture_output=True, text=True).stdout.split("#")[-1][:6]
    try:
        m = Mcp(r, port); r.start(base + "/"); assert r.wait(lambda: "browser" in m("browsers"), 14); time.sleep(0.8)
        got = text(m, "tabs"); ok("the user's tabs aren't an agent's", got.strip() == "[]", got); got = text(m, "snapshot"); ok("nor read", "no tab yet" in got and "own words" not in got, got)
        mine = later(m, "open", url=base + "/shop", job="Looking for a laptop"); r.type("typing goes on "); r.wait(lambda: mine, 12); r.type("and on"); r.shot("1-behind"); got = mine[0]
        ok("a tab opens behind the user", '"title": "Shop"' in got and "Find laptops" in got, got); typed = [urllib.parse.unquote(p) for p in s.paths() if p.startswith("/typed")]; ok("the user stays where they were", pixel(900, 500) == "A00000" and typed[-1:] == ["/typed?typing goes on and on"], (pixel(900, 500), typed[-1:]))
        got = text(m, "snapshot"); ok("hidden words are left out", "SECRET" not in got and "SECRET" not in text(m, "page_text"), got); ref = lambda t, text_: re.search(r"\[([a-z]{4}\d+)\][^\n]*" + text_, t).group(1); first = ref(got, "Find laptops")
        got = text(m, "click", ref=first); ok("an action says what changed", "new on the page:\nThree laptops found" in got and "Koupit" not in got, got); ok("a ref stays the same", ref(text(m, "snapshot"), "Find laptops") == first)
        got = text(m, "snapshot", find="laptops found|zzz"); ok("one can search a page", "Three laptops found" in got and "Message" not in got, got)
        got = text(m, "wait", text="it is drawn", timeoutMs=4000); ok("pages run behind the user", '"found": true' in got, got); got = text(m, "type", selector="#q", text="Pr"); ok("suggestions open there too", "Praha, Brno" in got, got)
        pic = m("screenshot"); import base64; (r.dir / "behind.jpg").write_bytes(base64.b64decode(pic["data"])); seen = subprocess.run(["magick", str(r.dir / "behind.jpg"), "-crop", "1x1+400+400", "-depth", "8", "txt:-"], capture_output=True, text=True).stdout
        rgb = [int(v) for v in re.search(r"\((\d+),(\d+),(\d+)", seen).groups()]; ok("a picture of its own tab", rgb[1] > 120 and rgb[0] < 60, rgb); ok("without taking the screen", pixel(900, 500) == "A00000")
        got = text(m, "steps", steps=[{"do": "click", "text": "Find laptops"}, {"do": "type", "selector": "#q", "text": "Brno"}, {"do": "click", "text": "not there"}, {"do": "click", "text": "Koupit nyní"}]); ok("several steps, until one fails", "1. click" in got and "2. type" in got and "3. click FAILED" in got and "not done: steps 4 to 4" in got and not hits("/bought"), got)
        got = text(m, "click", text="Details"); time.sleep(0.5); tabs = json.loads(text(m, "tabs")); ok("a new tab of its page is its own", '"opened"' in got and [t["title"] for t in tabs] == ["Shop", "Details"], (got, tabs))
        plain = tempfile.TemporaryDirectory(); paper = pathlib.Path(plain.name) / "letter.txt"; paper.write_text("hello"); (r.dir / "home/.key").write_text("k"); shop = tabs[0]["id"]
        got = text(m, "upload", tabId=shop, selector="#f", paths=[str(r.dir / "home/.key")]); ok("hidden files stay here", "hidden files" in got, got); text(m, "upload", tabId=shop, selector="#f", paths=[str(paper)]); time.sleep(0.4); ok("a file is handed over", any(p == "/file?letter.txt=hello" for p in s.paths()), s.paths()[-4:])
        text(m, "click", tabId=shop, text="Koupit nyní"); time.sleep(0.3); ok("never means never", hits("/bought") == 1, hits("/bought"))
        two = Mcp(r, port); assert r.wait(lambda: "browser" in two("browsers"), 8); ok("another agent sees nothing of it", text(two, "tabs").strip() == "[]" and "isn't one of yours" in text(two, "snapshot", tabId=shop)); text(two, "open", url=other + "/next", job="Second job")
        r.shot("2-two"); mine = later(m, "ask_user", question="Which size?", options=["Small", "Large"]); time.sleep(1); r.shot("3-question"); ok("a question waits", not mine)
        r.click(331, 134); ok("an answer comes back", r.wait(lambda: mine, 4) and '"Small"' in mine[0], mine)
        mine = later(m, "ask_user", question="What is the code?"); time.sleep(0.8); r.shot("3-write"); r.click(500, 140); r.type("4 5 6", True); ok("one can write it", r.wait(lambda: mine, 4) and "4 5 6" in mine[0], mine)
        r.key("ctrl+shift+j"); time.sleep(0.6); r.shot("4-panel"); r.key("ctrl+shift+j")
        r.click(100, 121, 3); time.sleep(0.4); r.shot("5-menu")
        done(r)
    finally:
        for x in (m, two):
            if x: x.p.stdin.close(); x.p.wait(5)
        r.stop()

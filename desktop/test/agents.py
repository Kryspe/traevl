"""An agent in a terminal uses the browser: the real browser-mcp server from a copy, on a port, with a token and in folders of its own."""
import re, socket, urllib.parse
from desk import *
SOURCE = pathlib.Path(os.environ.get("BROWSER_MCP") or pathlib.Path.home() / "Projects/browser-mcp")
def free_port():
    s = socket.socket(); s.bind(("127.0.0.1", 0)); p = s.getsockname()[1]; s.close(); return p
class Mcp:
    def __init__(self, d, port, name="test"):
        code = d.d / f"mcp-{time.time_ns()}"; shutil.copytree(SOURCE / "extension", code / "extension"); (code / "server").mkdir()
        for f in SOURCE.glob("server/*.mjs"): shutil.copy(f, code / "server")
        shutil.copy(SOURCE / "server/package.json", code / "server"); (code / "server/node_modules").symlink_to(SOURCE / "server/node_modules"); self.n = 0; self.lock = threading.Lock(); self.got = {}
        self.p = subprocess.Popen(["node", str(code / "server/index.mjs")], env={**d.env, "BROWSER_MCP_PORT": str(port)}, cwd=d.d, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=open(d.d / "mcp.log", "a"), text=True)
        threading.Thread(target=self.read, daemon=True).start(); self.ask("initialize", {"protocolVersion": "2025-06-18", "capabilities": {}, "clientInfo": {"name": name, "version": "0"}}); self.say({"method": "notifications/initialized"})
    def read(self):
        for l in self.p.stdout:
            m = json.loads(l)
            if "id" in m: self.got[m["id"]] = m.get("result") or m
    def say(self, m): self.p.stdin.write(json.dumps({"jsonrpc": "2.0", **m}) + "\n"); self.p.stdin.flush()
    def send(self, method, params):
        with self.lock: self.n += 1; n = self.n; self.say({"id": n, "method": method, "params": params}); return n
    def wait(self, n, secs=50):
        end = time.time() + secs
        while n not in self.got and time.time() < end: time.sleep(0.01)
        return self.got.pop(n, {"content": [{"type": "text", "text": "NO ANSWER"}]})
    def ask(self, method, params): return self.wait(self.send(method, params))
    def later(self, tool, **args): return self.send("tools/call", {"name": tool, "arguments": args})
    def text(self, r): return "\n".join(c.get("text", "[picture]") for c in r.get("content", [{"text": str(r)}]))
    def __call__(self, tool, **args):
        c = self.ask("tools/call", {"name": tool, "arguments": args})["content"][0]; return c.get("text") if c["type"] == "text" else c
    def all(self, tool, **args): return self.text(self.ask("tools/call", {"name": tool, "arguments": args}))
    def json(self, tool, **args): return json.loads(self(tool, **args))
    def end(self): self.p.stdin.close(); self.p.wait(6)
bad = 0
def ok(what, good, more=""):
    global bad; bad += not good; print("ok   " if good else "WRONG", what, "" if good else "  " + str(more)[:700], flush=True)
def finish(d):
    for l in dict.fromkeys(d.errors()): print("  said:", l[:300])
SHOP = """<title>Shop</title><body style='margin:0;background:#00a000'><h1>Shop</h1><p style='opacity:0'>SECRET ORDERS one</p><p style='font-size:1px'>SECRET ORDERS two</p><p style='position:absolute;left:0;width:1px;height:1px;overflow:hidden'>SECRET ORDERS three</p>
 <button id=more onclick="this.insertAdjacentHTML('afterend','<p>Three laptops found</p>')">Find laptops</button><button onclick="fetch('/bought')" id=buy>Koupit nyní</button><a href=/next target=_blank>Details</a>
 <input id=q placeholder=Town onfocus="hint.textContent='Praha, Brno'"><p id=hint></p><p id=drawn></p><input type=file id=f onchange="f.files[0].text().then(t=>fetch('/file?'+f.files[0].name+'='+t))"><form method=post action=/sent><input name=m placeholder=Message><button>Odeslat</button></form>
 <script>let n=0;(function go(){n++;if(n==30)drawn.textContent='it is drawn';requestAnimationFrame(go)})()</script>"""
def slow(h): time.sleep(9); return 200, {"Content-Type": "text/html"}, b"<title>Slow</title>"
PAGES = {"/": "<title>Front</title><h1>front</h1><script>const inner = 7; console.log('hello', 42)</script><a href=/next>Go on</a><button onclick=\"document.title=confirm('Sure?')?'yes':'pressed'\">Press me</button><input id=q placeholder=Word><input id=p type=password value=hush><select id=c><option value=1>One<option value=2>Two</select><input type=checkbox id=k>",
    "/mine": "<title>Mine</title><body style='margin:0;background:#a00000'><input id=i autofocus style='width:100%;height:80px'><p>my own words</p>", "/shop": SHOP, "/next": "<title>Next</title><p>arrived</p>", "/bought": "ok", "/file": "ok", "/slow": slow, "/secret": "<title>Secret</title><p>private words</p>",
    "/strict": lambda h: (200, {"Content-Type": "text/html", "Content-Security-Policy": "script-src 'self'"}, b"<title>Strict</title><p>x</p>"), "/open": "<title>Open</title><button onclick=\"for (let i = 0; i < 6; i++) window.open('/next?' + i)\">Many</button><button onmousedown=\"if (event.isTrusted) document.title = 'real'\" id=t>Real</button><button onclick=f.click()>Files</button><input type=file id=f>",
    "/dirty": "<title>Dirty</title><textarea id=t></textarea><script>onbeforeunload = e => { if (t.value) e.preventDefault() }</script>", "/form": "<title>Form</title>" + "".join(f"<p><input aria-label=f{i} oninput=\"fetch('/f?{i}')\"></p>" for i in range(12)), "/f": "ok",
    "/frame": lambda h: (200, {"Content-Type": "text/html"}, f"<title>Frame</title><p>outside</p><iframe src='http://localhost:{h.server.server_address[1]}/card' width=400 height=200></iframe>".encode()), "/card": "<p>card details</p><input id=n placeholder='Card number'><button onclick=\"this.textContent='paid '+n.value\">Pay</button>",
    "/loud": "<title>Loud</title><p>alert next</p><script>setTimeout(() => { alert('hey'); document.title = 'went on' }, 200)</script>"}
SETTINGS = {"traevl.settings": json.dumps({"welcomed": True, "agentAsk": "never", "agentBlocked": "bank.test"}), "network.dns.localDomains": "news.test,my.bank.test"}
if __name__ == "__main__":
    port = free_port(); d = Desk(PAGES, probe=STEER, prefs=SETTINGS); base = f"http://news.test:{d.port}"; bank = f"http://my.bank.test:{d.port}"; hits = lambda p: sum(1 for h, x in [s[:2] for s in d.seen if s[0] != "post"] if x.split("?")[0] == p); two = m = None
    try:
        m = Mcp(d, port); d.js("await until(() => title() === 'Front'); window.dispatchEvent(new Event('activate')); return 1", 30); there = d.wait(lambda: "Trævl" in m("browsers"), 14); ok("the browser connects by its name", there, (m("browsers"), d.js("return [Hub.status, Hub.server]")))
        if not there: raise SystemExit(1)
        d.js("await show('/mine'); return 1"); got = m.all("tabs"); ok("the user's tabs aren't an agent's", got.strip() == "[]", got); got = m.all("snapshot"); ok("nor read", "no tab yet" in got and "own words" not in got, got)
        got = m.all("open", url=base + "/shop", job="Looking for a laptop"); ok("a tab opens behind the user", '"title": "Shop"' in got and "Find laptops" in got and d.js("return title()") == "Mine", got)
        got = m.all("snapshot"); ref = lambda t, x: re.search(r"\[([a-z]{4}\d+)\][^\n]*" + x, t).group(1); ok("hidden words are left out", "SECRET" not in got and "SECRET" not in m.all("page_text"), got); first = ref(got, "Find laptops")
        got = m.all("click", ref=first); ok("an action says what changed", "new on the page:\nThree laptops found" in got and "Koupit" not in got, got); ok("a ref stays the same", ref(m.all("snapshot"), "Find laptops") == first); got = m.all("snapshot", find="laptops found|zzz"); ok("one can search a page", "Three laptops found" in got and "Message" not in got, got)
        got = m.all("wait", text="it is drawn", timeoutMs=4000); ok("pages run behind the user", '"found": true' in got, got); d.js("click(50, 30); for (let i = 0; i < 14; i++) { key('KEY_Tab'); await sleep(40) } return 1"); ok("the Tab key never leads into an agent's page", d.js("return Services.focus.focusedContentBrowsingContext !== Tabs.all.at(-1).linkedBrowser.browsingContext && document.activeElement !== Tabs.all.at(-1).linkedBrowser") is True and "shop" not in str(m("eval", code="document.hasFocus() ? 'shop' : ''")))
        got = m.all("type", selector="#q", text="Pr"); ok("suggestions open there too", "Praha, Brno" in got, got)
        pic = m("screenshot", format="png"); import base64; raw = isinstance(pic, dict) and base64.b64decode(pic["data"]); seen = raw and subprocess.run(["magick", "-", "-crop", "1x1+400+400", "-depth", "8", "txt:-"], input=raw, capture_output=True).stdout.decode(); rgb = [int(v) for v in re.search(r"\((\d+),(\d+),(\d+)", seen).groups()] if seen else []; ok("a picture of its own tab", rgb and rgb[1] > 120 and rgb[0] < 60, (rgb, str(pic)[:200]))
        got = m.all("steps", steps=[{"do": "click", "text": "Find laptops"}, {"do": "type", "selector": "#q", "text": "Brno"}, {"do": "click", "text": "not there"}, {"do": "click", "text": "Koupit nyní"}]); ok("several steps, until one fails", "1. click" in got and "2. type" in got and "3. click FAILED" in got and not hits("/bought"), got)
        got = m.all("click", text="Details"); tabs = m.json("tabs"); ok("a new tab of its page is its own", '"opened"' in got and [t["title"] for t in tabs] == ["Shop", "Next"] and d.js("return title()") == "Mine", (got, tabs)); shop = tabs[0]["id"]
        paper = d.d / "letter.txt"; paper.write_text("hello"); m.all("upload", tabId=shop, selector="#f", paths=[str(paper)]); ok("a file is handed over", d.wait(lambda: any(s[1] == "/file?letter.txt=hello" for s in d.seen), 3)); m.all("click", tabId=shop, text="Koupit nyní"); ok("never means never", d.wait(lambda: hits("/bought") == 1, 3))
        got = m.all("open", url=base + "/", newTab=True); snap = m.all("snapshot"); ok("a password isn't read", '"Press me"' in snap and "hush" not in snap, snap); got = m.all("click", text="Press me"); ok("dialogs are answered", '"title": "pressed"' in got and "answered Cancel" in got, got)
        got = m.all("fill_form", fields=[{"selector": "#c", "value": "Two"}, {"selector": "#k", "value": True}, {"selector": "#q", "value": "ahoj světe"}]); ok("a form is filled", '"filled": 3' in got, got); got = m("eval", code="new Promise(go => setTimeout(() => go([document.querySelector('#c').value, document.querySelector('#k').checked, document.querySelector('#q').value, inner]), 100))"); ok("code runs in the page and is waited for", got.startswith("[") and json.loads(got) == ["2", True, "ahoj světe", 7], got)
        got = m("eval", code="throw new EvalError('test')"); ok("and says what it throws", "test" in got and "failed" in got, got); got = m.all("console"); ok("the console is read", "hello 42" in got, got); got = m.all("network"); ok("requests are listed", f"{base}/" in got, got)
        got = m.all("click", text="Go on"); ok("a link is followed", '"title": "Next"' in got, got); got = m("go", action="back"); ok("back works", re.search(r'"url": "http://news.test:\d+/"', got), got); got = m.all("open", url=base + "/strict"); got = m("eval", code="document.title + 1"); ok("code runs on strict pages", got == "Strict1", got)
        m.all("open", url=base + "/frame"); snap = m.all("snapshot"); ok("a part of a page from elsewhere is read", "outside" in snap and "from localhost" in snap and "card details" in snap, snap); r = re.search(r"\[([a-z]{4}\d+)\][^\n]*Card number", snap); got = m.all("type", ref=r.group(1), text="42") if r else ""; got = m.all("click", ref=ref(snap, "Pay")) if r else ""; ok("and used", "paid 42" in m.all("snapshot"), got)
        m.all("open", url=base + "/open"); got = m.all("click", text="Many"); ok("a page can't open tabs without end", got.count('"id"') <= 4 and hits("/next") <= 5, got); got = m.all("trusted_click", selector="#t"); ok("a real mouse", '"title": "real"' in got, got); m.all("click", text="Files"); time.sleep(0.6); ok("no file dialog lands in front of the user", d.js("return Services.focus.activeWindow === window") is True)
        got = m.all("open", url=base + "/loud"); time.sleep(0.5); got = m.all("tabs"); ok("nor does an alert", "went on" in got and d.js("return document.getElementById('dialogs').childElementCount") == 0, got)
        n = m.later("open", url=base + "/slow"); time.sleep(1); m.say({"method": "notifications/cancelled", "params": {"requestId": n}}); time.sleep(0.6); left = m.json("tabs"); ok("a page whose opening was called off stops loading", not any("still loading" in str(t) for t in left), left)
        got = m.all("open", url=bank + "/secret"); ok("a blocked site isn't opened", got.startswith("blocked: bank.test"), got); got = [m.all("open", url=u) for u in ("file:///etc/passwd", "javascript:alert(1)", "about:blank", "example.com")]; ok("only web addresses open", all(g.startswith("only full http") for g in got), got)
        d.js(f"await show('{bank}/secret'); return 1"); got = m.all("history"); ok("history hides blocked sites and an agent's own pages", '"Mine"' in got and "bank" not in got and '"Shop"' not in got, got); d.js("Hub.give(Tabs.active, Hub.jobs[0]); return 1"); got = [m.all(t) for t in ("snapshot", "screenshot", "console")]; ok("a blocked site isn't read when it is given", all("blocked" in g for g in got), got); got = m.all("tabs"); ok("nor named", "[blocked site]" in got and "bank" not in got and "Secret" not in got, got)
        d.js("Hub.take(Tabs.active); await show('/'); return 1"); got = m.all("bookmarks", action="add", url=base + "/next", title="Later"); ok("bookmarks", m.json("bookmarks", query="later")[0]["title"] == "Later", got); ok("downloads", m.all("downloads").strip() == "[]", m.all("downloads")); ok("windows", m.json("windows")[0]["incognito"] is False, m.all("windows"))
        for t, a in (("cookies", {}), ("trusted_text", {"text": "x"}), ("reload_extension", {}), ("windows", {"action": "create"})): got = m.all(t, **a); ok(f"{t} says it can't", "not" in got or "no extension" in got, got)
        two = Mcp(d, port, "claude-code"); d.wait(lambda: "Trævl" in two("browsers"), 8); got = two.all("snapshot", tabId=shop); ok("another agent sees nothing of it", two.all("tabs").strip() == "[]" and "isn't one of yours" in got, got)
        n = m.later("ask_user", question="Which size?", options=["Small", "Large"]); got = d.js("const b = await until(() => button('#agentBar', 'Small')); await sleep(600); b.click(); return $('agentBar').textContent"); got = m.text(m.wait(n, 5)); ok("a question reaches the user, and the answer the agent", '"Small"' in got, got)
        n = m.later("ask_user", question="What is the code?"); d.js("const i = await until(() => $$('#agentBar input')[0]); i.focus(); type('4 5 6'); key('KEY_Enter'); return 1"); got = m.text(m.wait(n, 5)); ok("one can write it", "4 5 6" in got, got)
        fills = lambda: len({s[1] for s in d.seen if s[1].startswith("/f?")}); got = m.all("open", url=base + "/form"); n = m.later("fill_form", fields=[{"selector": "input", "index": i, "value": "x"} for i in range(12)]); d.js("Tabs.pick(Tabs.all.at(-1)); return 1"); fields = [{"selector": "input", "index": i, "value": "x"} for i in range(12)]; m.wait(n); d.seen.clear()
        n = m.later("fill_form", fields=fields); d.wait(lambda: fills() >= 2, 4); d.js("button('#agentBar', 'Take over').click(); return 1"); got = m.text(m.wait(n, 5)); a = fills(); time.sleep(0.9); ok("taking over stops an action in the middle", 2 <= a < 9 and fills() == a and "paused" in got, (a, fills(), got))
        n = m.later("snapshot"); time.sleep(0.8); held = n not in m.got; d.js("button('#agentBar', 'Give it back').click(); return 1"); got = m.text(m.wait(n, 5)); ok("and the agent waits until it gets it back", held and "f3" in got, (held, got))
        m.all("open", url=base + "/dirty"); d.js("Tabs.pick(Tabs.all.at(-1)); await sleep(300); click(60, 30); await sleep(100); type('mine'); await sleep(200); Tabs.pick(Tabs.all[0]); return 1"); got = m.all("close", tabId=m.json("tabs")[-1]["id"]); ok("an agent can't close what the user wrote", "isn't saved" in got, got); got = m.all("navigate", url=base + "/next"); ok("nor leave the page", "isn't saved" in got and "Dirty" in m.all("tabs"), got)
        token = (d.d / ".config/browser-mcp/token").read_text().strip(); kept = [str(f) for f in d.d.rglob("*") if f.is_file() and "mcp" not in str(f.relative_to(d.d)) and token.encode() in f.read_bytes()]; ok("the token stays in browser-mcp's files", not kept, kept)
        d.js("Hub.jobs.at(-1).stop(); return 1"); got = m.all("tabs"); ok("a job that was stopped stays stopped", "the user stopped this job" in got, got); d.js("Cfg.set('agent', false); return 1"); time.sleep(1); ok("switched off, it is gone", m("browsers").strip() == "[]", m("browsers")); d.js("Cfg.set('agent', true); return 1"); ok("and on again", d.wait(lambda: "Trævl" in m("browsers"), 8))
        two.end(); m.end(); two = m = None; finish(d)
    finally:
        for x in (m, two):
            if x: x.p.kill()
        if bad or "KEEP" in os.environ: print(*[l[:240] for l in (d.d / "mcp.log").read_text().splitlines()[-6:]] if (d.d / "mcp.log").exists() else "", sep="\n")
        d.close()
    sys.exit(bad)

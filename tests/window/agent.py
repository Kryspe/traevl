"""An AI agent uses the browser: the real browser-mcp server from a copy, on a port, token and folders of its own."""
import re, socket
from common import *
SOURCE = pathlib.Path(os.environ.get("BROWSER_MCP") or pathlib.Path.home() / "Projects/browser-mcp")
class Mcp:
    def __init__(self, r, port):
        code = r.dir / f"mcp-{time.time_ns()}"; shutil.copytree(SOURCE / "extension", code / "extension"); (code / "server").mkdir()
        for f in SOURCE.glob("server/*.mjs"): shutil.copy(f, code / "server")
        shutil.copy(SOURCE / "server/package.json", code / "server"); (code / "server/node_modules").symlink_to(SOURCE / "server/node_modules")
        index = code / "server/index.mjs"; text = index.read_text()
        if "builtin-agent" not in text and not os.environ.get("UNPATCHED"): index.write_text(text.replace("/^(moz|chrome)-extension:", "/^(moz-extension|chrome-extension|builtin-agent):"))
        env = {**r.env, "HOME": str(r.dir / "home"), "BROWSER_MCP_PORT": str(port)}
        self.p = subprocess.Popen(["node", str(index)], env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=open(r.dir / "mcp.log", "a"), text=True)
        self.n = 0; self.ask("initialize", {"protocolVersion": "2025-06-18", "capabilities": {}, "clientInfo": {"name": "test", "version": "0"}}); self.say({"method": "notifications/initialized"})
    def say(self, m): self.p.stdin.write(json.dumps({"jsonrpc": "2.0", **m}) + "\n"); self.p.stdin.flush()
    def ask(self, method, params):
        self.n += 1; self.say({"id": self.n, "method": method, "params": params})
        while True:
            m = json.loads(self.p.stdout.readline())
            if m.get("id") == self.n: return m.get("result") or m
    def __call__(self, tool, **args):
        c = self.ask("tools/call", {"name": tool, "arguments": args})["content"][0]
        return c.get("text") if c["type"] == "text" else c
    def json(self, tool, **args): return json.loads(self(tool, **args))
if __name__ == "__main__":
    s = Site({"/": "<title>Front</title><h1>front</h1><script>console.log('hello', 42)</script><a href=/next>Go on</a><button onclick=\"document.title=confirm('Sure?')?'yes':'pressed'\">Press me</button>"
                   "<input id=q placeholder=Word><input id=p type=password value=hush><select id=c><option value=1>One<option value=2>Two</select><input type=checkbox id=k>",
              "/door": "<title>Door</title><style>input,button{position:absolute;left:40px;width:300px;height:40px}</style><form method=post action=/next><input id=u name=user style='top:40px'><input id=p type=password name=pass style='top:120px'>"
                       "<button style='top:200px'>Sign in</button><button type=button style='top:280px' onclick=\"p.type='text'\">Show</button></form>",
              "/slow": lambda h, b: time.sleep(9), "/next": "<title>Next</title><p>arrived</p>", "/secret": "<title>Secret</title><p>private words</p>",
              "/strict": lambda h, b: (h.send_response(200), h.send_header("Content-Type", "text/html"), h.send_header("Content-Security-Policy", "script-src 'self'"), h.end_headers(), h.wfile.write(b"<title>Strict</title><p>x</p>"))})
    free = socket.socket(); free.bind(("127.0.0.1", 0)); port = free.getsockname()[1]; free.close()
    base, bank = f"http://main.localhost:{s.port}", f"http://my.bank.localhost:{s.port}"
    r = Rig(31, keyring=True, settings={"welcomed": True, "agentAsk": "never", "agentBlocked": "bank.localhost"}); mcp = None
    try:
        r.start(bank + "/secret"); addr(r, "about:blank", 0.2); threads = lambda: len(os.listdir(f"/proc/{r.browser.pid}/task"))
        r.key("ctrl+t"); addr(r, base + "/")
        mcp = Mcp(r, port); r.run([BROWSER, "--private"]); time.sleep(2.5); r.key("ctrl+q", 1)   # its first use here: found when the user comes back to the window
        there = r.wait(lambda: "Trævl" in mcp("browsers"), 14)
        ok("the browser connects by its name", there and mcp.json("browsers")[0]["name"] == "Trævl", mcp("browsers"))
        if not there: raise SystemExit
        ok("the user's tabs stay theirs", mcp.json("tabs") == []); r.click(100, 159, 3); r.shot("0-menu"); r.click(180, 178); time.sleep(0.5); r.shot("0-given")
        tabs = mcp.json("tabs"); front = next(t["id"] for t in tabs if t["active"]); ok("until they give one", len(tabs) == 1 and tabs[-1]["title"] == "Front", tabs)
        snap = mcp("snapshot"); ok("a page is read", '"Press me"' in snap and "# front" in snap, snap); ok("a password isn't", "hush" not in snap, snap)
        find = lambda text: re.search(r"\[([a-z]{4}\d+)\][^\n]*" + text, snap).group(1)
        got = mcp("click", ref=find("Press me")); ok("a click works and dialogs are answered", '"title": "pressed"' in got and "answered Cancel" in got, got)
        got = mcp("type", ref=find("Word"), text="ahoj světe"); ok("typing works", "ahoj světe" in got, got)
        got = mcp("fill_form", fields=[{"selector": "#c", "value": "Two"}, {"selector": "#k", "value": True}]); ok("a form is filled", '"filled": 2' in got, got)
        got = mcp("eval", code="new Promise(go => setTimeout(() => go([document.querySelector('#c').value, document.querySelector('#k').checked, document.querySelector('#q').value]), 100))"); ok("code runs and is waited for", json.loads(got) == ["2", True, "ahoj světe"], got)
        mcp("eval", code="window.runs = 0"); got = mcp("eval", code="window.runs++; throw new EvalError('test')"); runs = mcp("eval", code="window.runs"); ok("code runs only once, whatever it throws", "test" in got and runs == "1", (got, runs))
        got = mcp("click", text="Go on"); ok("a link is followed", '"title": "Next"' in got, got)
        ok("back works", mcp.json("go", action="back")["title"] == "Front"); got = mcp("console"); ok("the console is read", "hello 42" in got, got); got = mcp("network"); ok("requests are listed", f"{base}/" in got, got)
        new = mcp.json("open", url=base + "/strict"); ok("a tab opens", new["title"] == "Strict" and new["active"] and not new.get("watched"), new); got = mcp("eval", code="document.title + 1"); ok("code runs on strict pages", got == "Strict1", got)
        mcp.n += 1; mcp.say({"id": mcp.n, "method": "tools/call", "params": {"name": "open", "arguments": {"url": base + "/slow"}}}); time.sleep(1); a = mcp("tabs"); mcp.say({"method": "notifications/cancelled", "params": {"requestId": mcp.n - 1}}); time.sleep(0.8); left = mcp.json("tabs"); ok("a page whose opening was called off stops", "still loading" in a and "still loading" not in str(left), (a, left)); mcp("close", tabId=left[-1]["id"])
        time.sleep(1); got = mcp("page_text", tabId=front); ok("a hidden tab is read", "front" in got, got); got = mcp("wait", tabId=front, text="front"); ok("and waited for", '"found": true' in got, got)
        pic = mcp("screenshot", tabId=front); ok("a picture is taken", isinstance(pic, dict) and pic["mimeType"] == "image/jpeg" and len(pic["data"]) > 4000, str(pic)[:200]); ok("its file is gone", not list((r.dir / "run").glob("*agent*")))
        if isinstance(pic, dict): import base64; (r.dir / "agent-picture.jpg").write_bytes(base64.b64decode(pic["data"]))
        r.shot("1-toolbar"); ok("a tab closes", mcp.json("close", tabId=new["id"]) == {"closed": new["id"]} and len(mcp.json("tabs")) == len(tabs), mcp("tabs"))
        hist = mcp.json("history"); ok("history hides blocked sites", any(h["title"] == "Front" for h in hist) and "bank" not in str(hist) and "bank" in (r.dir / "data/traevl/history.json").read_text(), hist)
        got = mcp("open", url=bank + "/secret"); ok("a blocked site isn't opened", got.startswith("blocked: bank.localhost"), got)
        addr(r, bank + "/secret"); got = [mcp(t) for t in ("snapshot", "screenshot", "console")] + [mcp("eval", code="document.body.innerText")]; ok("nor read", all(str(g).startswith("blocked") for g in got), got)
        got = mcp("tabs"); ok("nor named", "[blocked site]" in got and "bank" not in got and "Secret" not in got, got)
        got = [mcp("open", url=u) for u in ("file:///etc/passwd", "javascript:alert(1)", "about:blank", "example.com")]; ok("only web addresses open", all(g.startswith("only full http") for g in got), got)
        addr(r, base + "/"); mcp("bookmarks", action="add", url=base + "/next", title="Later"); ok("bookmarks", mcp.json("bookmarks", query="later")[0]["title"] == "Later"); ok("downloads", mcp.json("downloads") == []); ok("windows", mcp.json("windows")[0]["incognito"] is False)
        for t, a in (("cookies", {}), ("trusted_text", {"text": "x"}), ("reload_extension", {}), ("windows", {"action": "create"})): got = mcp(t, **a); ok(f"{t} says it can't", "not" in got or "no extension" in got, got)
        addr(r, base + "/door"); mcp("snapshot"); r.click(430, 164); r.type("me"); r.click(430, 244); r.type("Hidden-7"); r.click(430, 404); time.sleep(0.3)
        got = mcp("snapshot"); ok("a password that the page shows isn't read either", "Show" in got and "Hidden-7" not in got, got)
        r.click(430, 324); time.sleep(0.9); r.shot("2-save"); r.click(1243, 130); time.sleep(0.8)
        got = subprocess.run(["secret-tool", "lookup", "application", "traevl", "kind", "login", "host", f"main.localhost:{s.port}", "user", "me"], env=r.env, capture_output=True, text=True).stdout
        ok("passwords can be saved where an agent has read", got == "Hidden-7", got); addr(r, base + "/")
        r.shot("2-bar"); r.click(1128, 78); box = []; threading.Thread(target=lambda: box.append(mcp("snapshot")), daemon=True).start(); time.sleep(1); r.shot("2-paused"); ok("the user can take over, and it waits", not box, box)
        r.click(1128, 78); ok("until they give it back", r.wait(lambda: box and "front" in box[0], 5), box)
        token = (r.dir / "home/.config/browser-mcp/token").read_text().strip(); kept = [str(f) for f in r.dir.rglob("*") if f.is_file() and "mcp" not in str(f.relative_to(r.dir)) and token.encode() in f.read_bytes()]; ok("the token stays in browser-mcp's files", not kept and token not in r.log(), kept)
        r.key("ctrl+comma"); r.type("agent"); r.shot("3-settings"); before = threads(); r.click(1236, 200); time.sleep(1.2); r.shot("4-off"); ok("switched off, it is gone", mcp("browsers").strip() == "[]" and threads() < before, (mcp("browsers"), before, threads()))
        r.key("ctrl+q", 1); r.browser.wait(8); r.settings({"welcomed": True, "agentAsk": "never"}); r.start(base + "/"); there = lambda m: "[]" != m("browsers").strip(); ok("after a restart it connects by itself", r.wait(lambda: there(mcp), 5))
        two = Mcp(r, port); ok("a second session uses the same browser", r.wait(lambda: there(two), 5) and "front" in two("open", url=base + "/") + two("snapshot") and "front" in mcp("open", url=base + "/") + mcp("snapshot"), two("snapshot"))
        mcp.p.stdin.close(); mcp.p.wait(5); mcp = two; ok("and keeps it when the first one ends", "front" in two("snapshot"), two("browsers"))
        r.key("ctrl+q", 1); r.browser.wait(8); r.settings({"welcomed": True, "agentAsk": "never"}); r.start("--private"); time.sleep(2.5); ok("a private window never connects", mcp("browsers").strip() == "[]", mcp("browsers"))
        done(r)
    finally:
        if mcp: mcp.p.stdin.close(); mcp.p.wait(5)
        r.stop()

"""What was stopped stays stopped, what is written stays, and what one AI was told isn't passed on to the next."""
import re, socket
from agent import Mcp
from common import *
bin = HOLD / "held-bin"; bin.mkdir(parents=True, exist_ok=True); (bin / "claude").write_text("#!/bin/sh\nexit 1\n"); (bin / "claude").chmod(0o755); (bin / "notify-send").write_text('#!/bin/sh\necho "$*" >> "$RIG/notes"\n'); (bin / "notify-send").chmod(0o755)
told = []
def models(h, b): h.send_response(200); h.end_headers(); h.wfile.write(b'{"data": [{"id": "small"}]}')
def chat(h, b): told.append((h.headers["Host"].split(".")[0], b.decode())); h.send_response(200); h.end_headers(); h.wfile.write(b'data: {"choices": [{"delta": {"content": "Sure."}}]}\n\ndata: [DONE]\n\n')
s = Site({"/v1/models": models, "/v1/chat/completions": chat, "/a": "<title>A</title>a", "/b": "<title>B</title>b", "/f": "",
          "/form": "<title>Form</title>" + "".join(f"<p><input aria-label=f{i} oninput=\"fetch('/f?{i}')\"></p>" for i in range(12)),
          "/dirty": "<title>Dirty</title><textarea id=t style='width:900px;height:500px'></textarea><script>onbeforeunload = e => { if (t.value) e.preventDefault() }</script>"})
free = socket.socket(); free.bind(("127.0.0.1", 0)); port = free.getsockname()[1]; free.close()
base = f"http://main.localhost:{s.port}"; ai = lambda n: {"url": f"http://{n}.localhost:{s.port}/v1", "model": "small", "on": True}
r = Rig(52, path=str(bin), settings={"welcomed": True, "services": {"lmstudio": ai("one"), "custom": ai("two")}, "aiService": "lmstudio"}); mcp = None
filled = lambda: len({p for p in s.paths() if p.startswith("/f?")})
def send(tool, **args): mcp.n += 1; mcp.say({"id": mcp.n, "method": "tools/call", "params": {"name": tool, "arguments": args}}); return mcp.n
def answer(n):
    while (m := json.loads(mcp.p.stdout.readline())).get("id") != n: pass
    return str(m)
def fill(tab): s.seen.clear(); return send("fill_form", tabId=tab, fields=[{"selector": "input", "index": i, "value": "x"} for i in range(12)])
try:
    Mcp(r, port).p.stdin.close(); time.sleep(0.5); r.start(base + "/a"); mcp = Mcp(r, port); r.wait(lambda: "browser" in mcp("browsers"), 14)
    # an action that takes its time, in a tab the user looks at
    got = mcp("open", url=base + "/form"); form = json.loads(got[:got.index("\n}") + 2])["id"]; mcp("activate", tabId=form); time.sleep(0.8); r.click(850, 754, pause=0.6); r.shot("1-bar")
    n = fill(form); r.wait(lambda: filled() >= 2, 4); mcp.say({"method": "notifications/cancelled", "params": {"requestId": n}}); time.sleep(0.5); a = filled(); time.sleep(1.2); ok("calling an action off ends it in the middle", 2 <= a < 8 and filled() == a, (a, filled()))
    n = fill(form); r.wait(lambda: filled() >= 2, 4); r.click(1128, 78, pause=0); got = answer(n); a = filled(); time.sleep(0.8); r.shot("1-paused"); ok("so does taking over", 2 <= a < 8 and filled() == a and "paused" in got, (a, filled(), got)); r.click(1128, 78)
    # the user writes in the agent's tab
    got = mcp("open", url=base + "/dirty"); dirty = json.loads(got[:got.index("\n}") + 2])["id"]; mcp("activate", tabId=dirty); time.sleep(0.8); r.click(850, 754, pause=0.6); r.click(600, 300); r.type("mine"); r.key("ctrl+1", 0.6)
    got = mcp("close", tabId=dirty); ok("an agent can't close what the user wrote", "isn't saved" in got and any(t["id"] == dirty for t in mcp.json("tabs")), got)
    got = mcp("navigate", tabId=dirty, url=base + "/b"); ok("nor leave the page", "isn't saved" in got and any(t["id"] == dirty and t["url"].endswith("/dirty") for t in mcp.json("tabs")), got)
    r.key("ctrl+q", 2); r.shot("2-asked"); ok("nor does it get lost when everything closes", r.browser.poll() is None)
    mcp("close", tabId=form); r.key("ctrl+1", 0.6)
    # another AI
    r.key("ctrl+j", 0.6); r.type("my secret plan", True); r.wait(lambda: told, 5); time.sleep(0.6); r.type("and more", True); r.wait(lambda: len(told) > 1, 5); time.sleep(0.6); ok("one AI remembers the conversation", len(told) == 2 and "secret plan" in told[1][1], told); r.shot("4-asked")
    r.click(1090, 124); time.sleep(0.4); r.shot("4-choose"); r.key("down"); r.key("enter"); time.sleep(0.4); r.shot("4-other"); r.click(1090, 755); r.type("hello", True); r.wait(lambda: len(told) > 2, 5); time.sleep(0.5); r.shot("4-fresh")
    ok("the next one isn't told of it", len(told) == 3 and told[2][0] == "two" and "secret plan" not in told[2][1], told[2:]); r.key("ctrl+j")
    r.key("ctrl+comma"); r.type("claude code"); time.sleep(0.5); r.shot("5-search"); r.click(800, 205); r.wait(lambda: r.saved().get("services", {}).get("claude-code", {}).get("on"), 4); r.shot("5-card"); ok("Claude Code connects", r.saved()["services"].get("claude-code", {}).get("on"), r.saved())
    # the user is in another window
    r.key("esc"); r.key("ctrl+shift+p", 4); r.shot("6-private"); n = send("ask_user", question="Which one?"); r.wait(lambda: (r.dir / "notes").exists(), 4); ok("a question reaches the user in another window", "Which one?" in ((r.dir / "notes").read_text() if (r.dir / "notes").exists() else ""), r.log()[-300:])
    mcp.say({"method": "notifications/cancelled", "params": {"requestId": n}}); r.key("ctrl+q", 1.5)
    r.key("ctrl+1", 0.4); r.key("ctrl+w", 1); r.shot("6-last"); ok("closing the last own tab doesn't lead into one of an agent", (time.sleep(2) or not any(t["open"] for t in json.loads((r.dir / "data/browser/session.json").read_text()))) and mcp.json("tabs"), (r.dir / "data/browser/session.json").read_text()[:900])
    done(r)
finally:
    if mcp: mcp.p.kill()
    r.stop()

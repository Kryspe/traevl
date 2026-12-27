#!/usr/bin/env python3
"""Stands in for Claude Code in work.py: speaks its stream-json and calls the browser's tools, but thinks nothing."""
import json, os, pathlib, subprocess, sys, time
a = sys.argv; home = pathlib.Path(os.environ["HOME"]); (home / "claude-args.json").write_text(json.dumps(a))
conf = json.loads(a[a.index("--mcp-config") + 1])["mcpServers"]["browser"]
p = subprocess.Popen([conf["command"], *conf["args"]], env={**os.environ, **conf["env"]}, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=open(home / "fake-mcp.log", "a"), text=True); n = 0
def ask(method, params):
    global n; n += 1; p.stdin.write(json.dumps({"jsonrpc": "2.0", "id": n, "method": method, "params": params}) + "\n"); p.stdin.flush()
    while True:
        m = json.loads(p.stdout.readline())
        if m.get("id") == n: return m["result"]
def tool(name, **args): return "\n".join(c.get("text", "") for c in ask("tools/call", {"name": name, "arguments": args})["content"])
def out(**event): print(json.dumps(event), flush=True)
ask("initialize", {"protocolVersion": "2025-06-18", "capabilities": {}, "clientInfo": {"name": "claude-code", "version": "0"}})
p.stdin.write('{"jsonrpc":"2.0","method":"notifications/initialized"}\n'); p.stdin.flush()
(home / "tools.json").write_text(json.dumps([t["name"] for t in ask("tools/list", {})["tools"]]))
said = json.loads(sys.stdin.readline())["message"]["content"]; want = said.rsplit("Now the user says:\n", 1)[-1]; site = (home / "site").read_text()
out(type="assistant", message={"content": [{"type": "text", "text": "Looking around"}]})
text, more = "nothing to do", {"subtype": "success", "is_error": False}
if "shop" in want: tool("open", url=site + "/shop"); tool("click", text="Find laptops"); text = f"Three laptops, see [the shop]({site}/next) and <img src={site}/leak>. **Done**\n\n## Best for you\n\n- **Quarry 15**, 16 490 Kč, [its page]({site}/a__b__c)\n- Mica 13, 17 250 Kč\n\n## What is missing\n\n__The order isn't paid yet.__"
elif "size" in want: text = "You said " + json.loads(tool("ask_user", question="Which size?", options=["Small", "Large"]))["answer"]
elif "mine" in want: text = "I read: " + tool("page_text").replace("\n", " ")[:200]
elif "round" in want:
    tool("open", url=site + "/tick")
    while True: time.sleep(0.15); tool("navigate", url=site + "/tick")
elif "break" in want: text, more = "The limit of your plan is reached", {"subtype": "success", "is_error": True}
elif "again" in want: text = "Before that you wanted: " + said.split("<user>\n")[1].split("\n")[0]
out(type="result", result=text, **more); sys.stdin.read(); p.stdin.close(); p.wait(5)

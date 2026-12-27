from common import *
chat = []
def models(h, b):
    good = h.headers.get("Authorization") == "Bearer sk-test-123456"
    h.send_response(200 if good else 401); h.end_headers(); h.wfile.write(json.dumps({"data": [{"id": "gpt-small"}, {"id": "gpt-big"}, {"id": "text-embedding-3"}]} if good else {"error": {"message": "bad key"}}).encode())
def complete(h, b):
    chat.append((dict(h.headers), json.loads(b))); q = chat[-1][1]["messages"][-1]["content"]
    h.send_response(200); h.end_headers()
    for w in ("Slow " * 40 if "slow" in q else f"Because water is densest at **four degrees**.\n\n## Why ice & snow float\n\n- densest at **four** degrees\n- __Never walk on thin ice.__ Call `my__own__code` first\n\n```js\nif (a) {{\n  __stay__()\n}}\n```\n\n<img src=http://localhost:{s.port}/leak> ![x](http://localhost:{s.port}/leak)").split(" "):
        try: h.wfile.write(f"data: {json.dumps({'choices': [{'delta': {'content': w + ' '}}]})}\n\n".encode()); h.wfile.flush()
        except OSError: chat.append("cut"); return
        time.sleep(0.15 if "slow" in q else 0.01)
    h.wfile.write(b"data: [DONE]\n\n")
P = {"/v1/models": models, "/v1/chat/completions": complete, "/busy": "<title>Busy</title>busy words<script>setTimeout(() => { const end = Date.now() + 5000; while (Date.now() < end); }, 1500)</script>", "/": "<title>Ponds</title><body style='font:20px sans-serif'><h1>Why ponds freeze from the top</h1><p>Water is densest at four degrees.</p>"}
s = Site(P); base = f"http://localhost:{s.port}"
r = Rig(84, keyring=True, settings={"welcomed": True, "services": {"openai": {"url": base + "/v1"}}})
def everywhere(word): return [str(p.relative_to(r.dir)) for p in r.dir.rglob("*") if p.is_file() and not p.is_socket() and word.encode() in p.read_bytes()]
try:
    r.start(base + "/"); r.key("ctrl+j"); r.shot("1-empty"); r.click(1090, 250); r.shot("2-settings")
    r.key("ctrl+j"); r.click(800, 431); time.sleep(0.6); r.shot("3-card"); 
    r.click(800, 505); r.type("wrong", True); time.sleep(1.5); r.shot("4-wrong")
    ok("a wrong key is refused", not r.saved().get("services", {}).get("openai", {}).get("on"))
    r.click(800, 505); r.type("sk-test-123456", True); time.sleep(1.5); r.shot("5-models")
    r.click(571, 616); time.sleep(0.8); r.shot("6-chosen"); sv = r.saved(); ok("the service is connected", sv.get("aiService") == "openai" and sv["services"]["openai"].get("model") == "gpt-small", sv)
    r.key("esc"); r.key("ctrl+j"); time.sleep(0.5); r.shot("7-panel"); r.type("why"); r.key("enter", 0)
    r.wait(lambda: chat, 4); time.sleep(0.8); r.shot("8-answer")
    r.click(950, 539); got = subprocess.run(["wl-paste", "-n"], env={**r.env, "WAYLAND_DISPLAY": next((r.dir / "run").glob("wayland-?")).name}, capture_output=True, text=True, timeout=5).stdout
    ok("a copied answer has no signs of formatting", "four degrees" in got and "Never walk" in got and "my__own__code" in got and "**" not in got and "##" not in got and "`" not in got, got); r.click(1060, 760)
    h, q = chat[0]; ok("the question holds the page and the key", "densest at four" in q["messages"][1]["content"] and q["messages"][1]["content"].endswith("why") and h["Authorization"].endswith("sk-test-123456"), q)
    r.type("slow"); r.key("enter"); time.sleep(1.2); r.shot("9-slow"); args = " ".join(p[1] for p in r.mine()); ok("a follow-up remembers", [m["role"] for m in chat[1][1]["messages"]] == ["system", "user", "assistant", "user"])
    ok("the key isn't in process arguments", "sk-test" not in args and "curl" in args, args[-300:])
    r.click(1250, 757); r.wait(lambda: chat[-1] == "cut", 6); ok("stop ends the request", chat[-1] == "cut"); r.shot("10-stopped")
    time.sleep(0.6); left = everywhere("sk-test-123456"); ok("the key is in no file of ours", not left, left)
    look = subprocess.run(["secret-tool", "lookup", "application", "browser", "service", "openai"], env=r.env, capture_output=True, text=True); ok("the key is in the keyring", look.stdout.strip() == "sk-test-123456", look)
    left = everywhere("densest at four"); ok("page text isn't stored", not [p for p in left if "Cache" not in p], left)
    ok("an answer can't load pictures", "/leak" not in s.paths())
    addr(r, base + "/busy", 1.6); n = len(chat); r.click(1060, 760); r.type("first", True); time.sleep(0.4); r.shot("10-reading"); r.click(1250, 757); r.click(1060, 760); r.type("second", True); r.wait(lambda: len(chat) > n, 9); time.sleep(1.5); r.shot("10-second")
    asked = [c[1]["messages"][-1]["content"].split()[-1] for c in chat[n:] if c != "cut"]; ok("a question that was stopped is never sent", asked == ["second"], asked); addr(r, base + "/")
    r.key("ctrl+q"); time.sleep(1.5); r.start(); r.key("ctrl+j"); r.type("again", True); time.sleep(1); ok("works after a restart", chat[-1] != "cut" and chat[-1][1]["messages"][-1]["content"].endswith("again"), chat[-1][1]["messages"][-1]); r.shot("11-restart")
    done(r)
finally: r.stop()

"""Ask AI: connecting services, asking about a page, the key, stopping, and answers that can't do harm. All services here are pretended."""
import sys; from desk import *
asked = []
def models(h): good = h.headers.get("Authorization") == "Bearer sk-test-123456"; return (200 if good else 401), {"Content-Type": "application/json"}, json.dumps({"data": [{"id": "gpt-small"}, {"id": "gpt-big"}, {"id": "text-embedding-3"}]} if good else {"error": {"message": "bad key sk-test"}}).encode()
ANSWER = "Because water is densest at **four degrees**.\n\n## Why ice & snow float\n\n- densest at **four** degrees\n- __Never walk on thin ice.__ Call `my__own__code` first\n\n```js\nif (a) {\n  __stay__()\n}\n```\n\n<img src=http://localhost/leak> ![x](http://localhost/leak) <b>raw</b>"
pages = {"/": "<!doctype html><title>Ponds</title><p>Water is densest at four degrees.</p><img src=/dot>", "/empty": "<!doctype html><title>empty</title>", "/v1/models": models,
    "/api/tags": lambda h: (200, {}, json.dumps({"models": [{"name": "big", "size": 9e9}, {"name": "tiny", "size": 1e9}]}).encode())}
home = pathlib.Path(tempfile.mkdtemp(prefix="traevl-ask-"))
ring(home); (home / "bin/claude").write_text(f'''#!/usr/bin/env python3
import sys, json; open({str(home / "claude.txt")!r}, "w").write(json.dumps(sys.argv[1:]) + "\\n" + sys.stdin.read())
for w in ("Fake ", "**Claude**"): print(json.dumps({{"type": "stream_event", "event": {{"delta": {{"type": "text_delta", "text": w}}}}}}))
print(json.dumps({{"type": "result", "is_error": False, "result": "x"}}))'''); (home / "bin/claude").chmod(0o755)
JS = HELP + r"""
const d = () => Tabs.active.linkedBrowser.contentDocument, q = s => [...d().querySelectorAll(s)], tap = e => { e.scrollIntoView({ block: "center" }); const r = e.getBoundingClientRect(), o = Tabs.active.linkedBrowser.getBoundingClientRect(); EU.synthesizeMouseAtPoint(o.left + r.left + r.width / 2, o.top + r.top + r.height / 2, {}, window) }
const card = n => q(".service").find(c => c.querySelector("b").textContent === n), inCard = (n, t) => [...card(n).querySelectorAll("button:not(.head)")].find(b => b.textContent.includes(t)), bad = n => card(n).querySelector(".bad[role]")?.textContent, says = () => $$("#ask .says"), done = () => until(() => !Ask.stop, 8000)
await until(() => title() === "Ponds")
await step1("nothing connected", async () => { key("j", { ctrlKey: true }); await until(() => !$("ask").hidden); const a = $("ask").textContent.includes("Nothing is sent"); press(button("#ask", "Choose an AI")); await until(() => q?.(".service").length); return [a, q(".service").length] })
await step1("a wrong key, then the right one", async () => { Cfg.set("services", { openai: { url: base + "/v1" } }); await sleep(200); tap(card("OpenAI API").querySelector(".head")); await until(() => card("OpenAI API").querySelector("input[type=password]")); await sleep(300); tap(card("OpenAI API").querySelector("input[type=password]")); type("wrong"); key("KEY_Enter"); await until(() => bad("OpenAI API")); const a = [bad("OpenAI API"), !!Cfg.v.services.openai.on]
    tap(card("OpenAI API").querySelector("input[type=password]")); type("sk-test-123456"); key("KEY_Enter"); await until(() => card("OpenAI API").querySelector("select")); const l = [...card("OpenAI API").querySelectorAll("option")].map(o => o.textContent); const s = card("OpenAI API").querySelector("select"); s.value = "gpt-small"; s.dispatchEvent(new (d().defaultView.Event)("change")); await sleep(200); return [...a, l, Cfg.v.aiService, Cfg.v.services.openai.model, card("OpenAI API").textContent.includes("Saved in your system keyring")] })
await step1("ask about the page", async () => { Tabs.pick(Tabs.all[0]); await until(() => button("#ask", "Summarise")); $("question").focus(); type("why"); key("KEY_Enter"); await until(() => says().length); await done(); const s = says()[0]; return [s.querySelector("h4").textContent, s.querySelectorAll("li").length, s.querySelector("u").textContent, s.querySelector("li code").textContent, s.querySelector("pre").textContent, s.querySelectorAll("img").length, s.textContent.includes("<b>raw</b>"), $("ask").textContent.includes("stays on this computer")] })
await step1("a follow-up, then stop", async () => { $("question").focus(); type("slow"); key("KEY_Enter"); await until(() => says()[1]?.textContent.includes("Slow")); press($$("#ask .write button")[0]); await done(); await sleep(100); return [says().length, says()[1].textContent.length < 150, document.activeElement.id] })
await step1("a page without text", async () => { await show("/empty"); $("question").focus(); type("x"); key("KEY_Enter"); await until(() => $$("#ask .bad").length); return $$("#ask .bad")[0].textContent })
await step1("selected words", async () => { await show("/"); Ask.about("four degrees"); return [$("question").value, document.activeElement.id] })
await step1("Ollama", async () => { Ask.draft = ""; Cfg.set("services", { ...Cfg.v.services, ollama: { url: base, on: true, model: "tiny" } }); Cfg.set("aiService", "ollama"); await sleep(100); const a = $("ask").textContent.includes("stays on this computer"); Ask.send("why"); await done(); return [a, says()[0]?.textContent] })
await step1("Claude Code", async () => { Cfg.set("services", { ...Cfg.v.services, "claude-code": { on: true } }); Cfg.set("aiService", "claude-code"); await sleep(100); const to = $("ask").textContent.includes("Your question and the text of this page go to Anthropic."); Ask.send("why"); await done(); return [says()[0]?.innerHTML.replace(/ xmlns="[^"]*"/g, ""), Ask.turns.length, to, ...(Ask.turns[0].wrong ? [Ask.turns[0].wrong] : [])] })
await step1("closed with the key", async () => { $("question").focus(); key("j", { ctrlKey: true }); await sleep(80); return $("ask").hidden })
return 1
"""
class Talk(Desk): pass
d = Talk(pages, probe=JS, keep=home, host="localhost"); H = d.srv.RequestHandlerClass; old = H.do_POST
def post(self):
    if self.path == "/report": return old(self)
    b = json.loads(self.rfile.read(int(self.headers["Content-Length"]))); asked.append((self.path, dict(self.headers), b)); q = b["messages"][-1]["content"]; self.send_response(200); self.end_headers()
    try:
        if self.path == "/api/chat": self.wfile.write(json.dumps({"message": {"content": "From here"}}).encode() + b"\n"); return
        for w in (["Slow "] * 60 if q == "slow" else [ANSWER[i:i + 7] for i in range(0, len(ANSWER), 7)]): self.wfile.write(f"data: {json.dumps({'choices': [{'delta': {'content': w}}]})}\n\n".encode()); self.wfile.flush(); time.sleep(0.1 if q == "slow" else 0.002)
        self.wfile.write(b"data: [DONE]\n\n")
    except OSError: asked.append("cut")
H.do_POST = post
want = {"nothing connected": [True, 4], "a wrong key, then the right one": ["OpenAI API didn't accept the key.", False, ["Choose a model to finish", "gpt-big", "gpt-small"], "openai", "gpt-small", True],
    "ask about the page": ["Why ice & snow float", 2, "Never walk on thin ice.", "my__own__code", "if (a) {\n  __stay__()\n}", 0, True, True], "a follow-up, then stop": [2, True, "question"], "a page without text": "This page has no text to read.", "selected words": ["Explain this: “four degrees”", "question"],
    "Ollama": [True, "From here"], "Claude Code": ["<p>Fake <b>Claude</b></p>", 1, True], "closed with the key": True}
try:
    bad = d.judge(lambda k, v: v == want[k], len(want)); talk = [a for a in asked if a != "cut"]; said = (home / "claude.txt").read_text() if (home / "claude.txt").exists() else ""
    kept = [str(p.relative_to(home)) for p in home.rglob("*") if p.is_file() and "ring" not in p.parts and b"sk-test-123456" in p.read_bytes()]
    for name, ok in {"the question holds the page, the key goes in a header": talk[0][1].get("Authorization") == "Bearer sk-test-123456" and "densest at four" in talk[0][2]["messages"][1]["content"] and talk[0][2]["messages"][1]["content"].endswith("why"),
        "no cookies or names go along": not {"Cookie", "Origin", "Referer"} & {k.title() for k in talk[0][1]}, "a follow-up remembers": [m["role"] for m in talk[1][2]["messages"]] == ["system", "user", "assistant", "user"], "stop ends the request": "cut" in asked, "the key is in no file": not kept, "answers load nothing": not any("/leak" in str(s) for s in d.seen),
        "Ollama is asked for its own format": talk[-1][0] == "/api/chat" and talk[-1][2]["options"]["num_ctx"] == 8192, "Claude Code gets no tools and the page": '"--tools", ""' in said and "densest at four" in said and said.endswith("Question: why\nAnswer: ")}.items():
        print("ok   " if ok else "WRONG", name, "" if ok else (talk, kept, said[:300])); bad += not ok
    sys.exit(bool(bad))
finally: d.close()

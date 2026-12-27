"""Jobs that the user gives to an agent in the browser, with a stand-in for Claude Code: start, answer, pause, stop, what is left."""
from jobs import *
if __name__ == "__main__":
    s = Site({"/": "<title>Mine</title><body style='margin:0;background:#a00000'><p>my own words</p>", "/shop": SHOP, "/next": "<title>Details</title><p>arrived</p>", "/tick": "<title>Tick</title><p>tick</p>", "/leak": "x"})
    free = socket.socket(); free.bind(("127.0.0.1", 0)); port = free.getsockname()[1]; free.close()
    base = f"http://main.localhost:{s.port}"; hits = lambda p: s.paths().count(p); r = Rig(34, settings={"welcomed": True, "sidebarWidth": 260}); m = None
    fake = r.dir / "home/.local/bin/claude"; fake.parent.mkdir(parents=True); shutil.copy("fake-claude.py", fake); fake.chmod(0o755); (r.dir / "home/site").write_text(base)
    def jobs():
        try: return json.loads(next(r.dir.glob("*/browser/jobs.json")).read_text())
        except (StopIteration, ValueError): return []
    def says(): return jobs()[0]["talk"][-1]["text"] if jobs() and jobs()[0].get("talk") else ""
    def give(text): r.click(1060, 715); r.type(text, True)
    ours = lambda: [c for _, c in r.mine() if "bin/claude" in c or "index.mjs" in c]
    pixel = lambda x, y: subprocess.run(["import", "-window", "root", "-crop", f"1x1+{x}+{y}", "-depth", "8", "txt:-"], env={**os.environ, "DISPLAY": r.disp}, capture_output=True, text=True).stdout.split("#")[-1][:6]
    try:
        m = Mcp(r, port); m("browsers"); m.p.stdin.close(); m.p.wait(5); m = None   # browser-mcp was used once
        r.start(base + "/"); time.sleep(1.5); r.key("ctrl+shift+j"); time.sleep(0.5); r.shot("1-empty")
        give("Look at the shop"); r.wait(lambda: hits("/shop"), 15); r.shot("2-works"); ok("a job given here starts", hits("/shop") == 1); ok("the user stays where they were", pixel(600, 500) == "A00000", pixel(600, 500))
        ok("and ends with an answer", r.wait(lambda: "Three laptops" in says(), 12), says()); time.sleep(1.2); r.shot("3-done"); ok("its processes are gone", r.wait(lambda: not ours(), 6), ours()); ok("a picture in an answer isn't loaded", not hits("/leak"))
        args = json.loads((r.dir / "home/claude-args.json").read_text()); names = json.loads((r.dir / "home/tools.json").read_text())
        ok("it gets this browser and nothing else", args[args.index("--tools") + 1] == "" and "--strict-mcp-config" in args and "--restricted" in args and "open" in names and not {"cookies", "windows", "trusted_text", "reload_extension"} & set(names), names)
        token = (r.dir / "home/.config/browser-mcp/token").read_text().strip(); ok("the token isn't in its command line", token not in " ".join(args))
        give("Ask me for the size"); time.sleep(3.5); r.shot("4-asks"); ok("it asks and waits", ours() and "You said" not in says()); r.click(955, 232); ok("and hears the answer", r.wait(lambda: says() == "You said Small", 8), says())
        r.click(1244, 662); give("Read mine"); ok("a tab can be handed over", r.wait(lambda: "my own words" in says(), 12), says()); ok("and comes back", r.wait(lambda: any(t["title"] == "Mine" and t["job"] == "" for t in json.loads((r.dir / "data/browser/session.json").read_text())), 6)); time.sleep(0.6); r.shot("5-given")
        give("This will break"); ok("a failure says why", r.wait(lambda: "limit of your plan" in says(), 12) and jobs()[0]["phase"] == "failed", jobs()[:1]); time.sleep(0.6); r.shot("6-failed")
        give("Go round and round"); r.wait(lambda: hits("/tick") > 3, 14); r.shot("7-round"); r.click(1206, 136, pause=0.8); n = hits("/tick"); time.sleep(1.2); ok("a pause holds it", n > 3 and hits("/tick") == n, (n, hits("/tick"))); r.shot("8-paused")
        r.click(1206, 136); ok("and it goes on after", r.wait(lambda: hits("/tick") > n + 1, 5), hits("/tick")); r.click(1232, 136, pause=0.8); n = hits("/tick"); time.sleep(1); ok("stop ends it", hits("/tick") == n and r.wait(lambda: not ours(), 6), ours()); r.shot("9-stopped")
        give("Go round and round"); n = hits("/tick"); r.wait(lambda: hits("/tick") > n + 2, 14); r.key("ctrl+q", 1); r.browser.wait(8); ok("closing the browser ends jobs", r.wait(lambda: not ours(), 6), ours())
        r.start(); time.sleep(2.5); r.key("ctrl+shift+j"); time.sleep(0.6); r.shot("10-after"); got = jobs(); ok("the list is still there after a restart", len(got) == 6 and got[0]["phase"] == "stopped" and got[-1]["steps"], [(j["name"], j["phase"]) for j in got])
        done(r)
    finally:
        if m: m.p.kill()
        r.stop()

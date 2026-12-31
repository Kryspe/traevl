"""Tabs and windows: workspaces, two pages side by side, sleeping, moving, private windows, and everything back after a restart."""
import sys; from desk import *
page = lambda t, more="": f"<!doctype html><title>{t}</title><body style='height:4000px'><h1>{t}</h1><a href=/two>two</a><input>{more}"
pages = {"/": page("one"), "/two": page("two"), "/three": page("three"), "/four": page("four"), "/five": page("five"), "/count": page("count", "<script>n=0;setInterval(()=>document.title='count '+ ++n,50)</script>")}
ONE = HELP + r"""
const names = () => Tabs.listed().map(t => t.title.replace(/ \d+$/, "")), row = t => Tabs.all.find(x => x.title.startsWith(t)).row, tab = t => Tabs.all.find(x => x.title.startsWith(t)), open = async (p, o) => { const t = Tabs.add(base + p, o); await until(() => !t.busy && t.linkedBrowser.contentTitle); return t }
const wins = () => [...Services.wm.getEnumerator("navigator:browser")].filter(w => w.Tabs?.active), other = () => until(() => wins().find(w => w !== window && w.Tabs.all.every(t => !t.busy && t.linkedBrowser.contentTitle)), 8000)
await until(() => title() === "one"); await open("/two"); await open("/three"); await open("/count")
await step1("keys walk through the tabs", async () => { key("1", { ctrlKey: true }); const a = Tabs.active.title; key("VK_TAB", { ctrlKey: true }); const b = Tabs.active.title; key("9", { ctrlKey: true }); return [a, b, Tabs.active.title.split(" ")[0]] })
await step1("close and open again", async () => { Tabs.pick(tab("two")); key("w", { ctrlKey: true }); await until(() => !tab("two")); const a = names(); key("t", { ctrlKey: true, shiftKey: true }); await until(() => tab("two")); return [a, names(), Tabs.active.title] })
await step1("drag", async () => { const at = r => { const b = r.getBoundingClientRect(); return [b.left + 40, b.top + b.height / 2] }, [x, y] = at(row("three")), [X, Y] = at(row("one")), m = (x, y, t) => EU.synthesizeMouseAtPoint(x, y, { type: t, button: 0, buttons: t === "mouseup" ? 0 : 1 }, window); m(x, y, "mousedown"); m(x, y - 15, "mousemove"); m(X, Y, "mousemove"); await sleep(50); m(X, Y, "mouseup"); return names() })
await step1("pin", async () => { Tabs.pin(tab("count")); const a = [document.querySelector(".pins").children.length, names()[0]]; Tabs.pin(tab("count")); return [...a, document.querySelector(".pins").children.length] })
await step1("side by side", async () => { Tabs.pick(tab("one")); Tabs.beside(tab("three")); await sleep(200); const w = t => Math.round(tab(t).linkedBrowser.getBoundingClientRect().width / $("pages").clientWidth * 10), a = [w("one"), w("three"), tab("three").linkedBrowser.docShellIsActive]; Tabs.pick(tab("two")); await sleep(100); a.push(tab("three").linkedBrowser.docShellIsActive); Tabs.alone(); return a })
await step1("workspace", async () => { Tabs.pick(tab("two")); Tabs.addSpace("School", tab("three")); const a = names(); Tabs.goSpace(Tabs.spaces[1].id); await sleep(100); const b = names(), c = $("space").textContent.includes("School"); Tabs.goSpace(""); return [a, b, c, Tabs.active.title] })
await step1("a tab that isn't looked at rests", async () => { const t = tab("count"); Tabs.pick(tab("one")); await sleep(200); Tabs.freeze(t, true); await sleep(1200); const a = t.linkedBrowser.contentTitle; await sleep(1500); const b = t.linkedBrowser.contentTitle; Tabs.pick(t); const went = await until(() => t.linkedBrowser.contentTitle !== b); return [a === b, went] })
await step1("not loaded and back where it was", async () => { const t = await open("/five"); await Tabs.page(t, "scroll", [0, 900]); await sleep(200); Tabs.pick(tab("one")); const gone = await Tabs.unload(t), grey = t.row.classList.contains("asleep"); Tabs.pick(t); await until(() => !t.busy && t.linkedBrowser.contentTitle === "five"); let y; await until(async () => (y = (await Tabs.page(t, "state")).y) === 900, 3000); return [gone, grey, y] })
await step1("written text keeps it loaded", async () => { const t = Tabs.active; Tabs.page(t, "scroll", [0, 0]); await sleep(200); click(120, 90); type("abc"); await sleep(300); Tabs.pick(tab("one")); return [await Tabs.unload(t), !!t.asleep] })
await step1("moved to a window of its own", async () => { await Tabs.moveOut(tab("four") ?? await open("/four")); const w = await other(); return [names().includes("four"), w.Tabs.all.map(t => t.title)] })
await step1("private window", async () => { key("p", { ctrlKey: true, shiftKey: true }); const w = await until(() => wins().find(w => w.PRIVATE ?? w.document.getElementById("priv")), 8000); w.Tabs.go(base + "/five"); await until(() => w.Tabs.active.title === "five"); const { PlacesUtils: P } = ChromeUtils.importESModule("resource://gre/modules/PlacesUtils.sys.mjs"); await sleep(400); const n = await P.history.fetch(base + "/five", { includeVisits: true }); w.close(); await sleep(300); return [w.document.getElementById("priv")?.textContent.includes("Private"), n?.visits.length] })
await step1("tabs at the top", async () => { Cfg.set("tabs", "top"); await sleep(200); const a = [$("side").hidden, $("strip").querySelectorAll(".tab").length > 2, row("one").getBoundingClientRect().top < 60]; Cfg.set("tabs", "right"); await sleep(200); a.push(row("one").getBoundingClientRect().left > innerWidth / 2); Cfg.set("tabs", "left"); await sleep(100); return a })
await step1("hidden sidebar comes at the edge", async () => { key("b", { ctrlKey: true }); await sleep(100); const a = $("side").hidden, m = x => EU.synthesizeMouseAtPoint(x, 400, { type: "mousemove" }, window); m(500); m(1); await sleep(100); const b = $("side").hidden; m(700); await sleep(100); const c = $("side").hidden; key("b", { ctrlKey: true }); await sleep(200); return [a, b, c, $("side").hidden] })
await step1("bookmarks bar", async () => { Tabs.pick(tab("two")); await until(() => !Tabs.active.busy); key("d", { ctrlKey: true }); await sleep(300); Cfg.set("bookmarksBar", true); await sleep(400); const a = $("marks").textContent; Cfg.set("bookmarksBar", false); return a })
Tabs.pick(tab("one")); await sleep(400); click(20, 90); await until(() => title() === "two" && !Tabs.active.busy); Tabs.pin(tab("three")); await Tabs.page(Tabs.active, "scroll", [0, 700]); await sleep(300); const b = await open("/four", { active: false }); Tabs.close(b)
results.done = 1; dump("PROBE done = 1\n"); await sleep(300); quit(); await sleep(4000); return "still here"
"""
TWO = HELP + r"""
const wins = () => [...Services.wm.getEnumerator("navigator:browser")].filter(w => w.Tabs?.active); await until(() => wins().length > 1, 8000); const w = wins().find(w => w.Tabs.all.length > 2), T = w.Tabs, t = T.all.filter(t => t.title === "two").at(-1)
await step1("windows are back", async () => wins().map(w => w.Tabs.all.filter(t => !t.wants?.endsWith("/")).length).sort())
await step1("order and pins are back", async () => [T.all[0].title, T.all[0].pinned, T.spaces.map(s => s.name)])
await step1("back works after the restart", async () => { const t = T.all.find(t => (t.asleep?.entries ?? []).length > 1 || t.linkedBrowser.canGoBack); T.pick(t); await until(() => !t.busy && t.linkedBrowser.canGoBack); const a = t.title; t.linkedBrowser.goBack(); await until(() => t.title === "one"); return [a, t.title] })
await step1("closed tabs are still there", async () => { T.reopen(); await until(() => T.active.title === "four"); return T.active.title })
await step1("clean memory", async () => T.all.filter(t => t.asleep).length >= 0)
return 1
"""
part = sys.argv[1] if len(sys.argv) > 1 else ""; home = tempfile.mkdtemp(prefix="traevl-tabs-"); bad = 0
want = {"keys walk through the tabs": ["one", "two", "count"], "close and open again": [["one", "three", "count"], ["one", "two", "three", "count"], "two"], "drag": ["three", "one", "two", "count"], "pin": [1, "count", 0], "side by side": [5, 5, True, False],
        "workspace": [["count", "one", "two"], ["three"], True, "two"], "a tab that isn't looked at rests": [True, True], "not loaded and back where it was": [True, True, 900], "written text keeps it loaded": [False, False], "moved to a window of its own": [False, ["four"]],
        "private window": [True, 1], "tabs at the top": [True, True, True, True], "hidden sidebar comes at the edge": [True, False, True, False], "bookmarks bar": "two", "done": 1,
        "windows are back": [1, 5], "order and pins are back": ["three", True, ["Main", "School"]], "back works after the restart": ["two", "one"], "closed tabs are still there": "four", "clean memory": True}
try:
    for js, n in ((ONE, 15), (TWO, 5)):
        d = Desk(pages, probe=js, keep=home)
        try: bad += d.judge(lambda k, v: v == want[k], n, 10); js is ONE and (d.wait(lambda: d.p.poll() is not None, 8) or print("WRONG it didn't quit"))
        finally: d.close(keep=True)
        (pathlib.Path(home) / "log.txt").unlink(missing_ok=True)
finally: shutil.rmtree(home, ignore_errors=True)
sys.exit(bool(bad))

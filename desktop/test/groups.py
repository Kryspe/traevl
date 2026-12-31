"""Groups of tabs: made, named, folded, dragged, taken apart, closed and brought back, also after a restart. Several tabs chosen at once."""
import sys; from desk import *
page = lambda t: f"<!doctype html><title>{t}</title><h1>{t}</h1><a href=/six target=_blank>six</a>"
pages = {"/" + (n if n != "one" else ""): page(n) for n in ("one", "two", "three", "four", "five", "six")}
START = HELP + r"""
const tab = t => Tabs.all.find(x => x.title === t), open = async (p, o) => { const t = Tabs.add(base + p, o); await until(() => !t.busy && t.linkedBrowser.contentTitle); return t }
const list = () => [...document.querySelector(".tabs").children].map(r => r.classList.contains("own") ? "#" + (r.querySelector("button")?.lastChild.textContent ?? "?") + r.lastChild.textContent : (r.classList.contains("in") ? "-" : "") + Tabs.all.find(t => t.row === r).title).join(" "), all = () => Tabs.all.map(t => t.title + (t.group ? "*" : "")).join(" ")
const mid = r => { const b = r.getBoundingClientRect(); return [b.left + Math.min(60, b.width / 2), b.top + b.height / 2] }, mouse = (x, y, t, o = {}) => EU.synthesizeMouseAtPoint(x, y, { type: t, button: 0, buttons: t === "mouseup" ? 0 : 1, ...o }, window), hit = (r, o = {}) => EU.synthesizeMouseAtPoint(...mid(r), o, window)
/** In small steps, as a hand does it. */
const drag = async (from, to, past = 0) => { const [x, y] = mid(from), [X, Y] = mid(to); mouse(x, y, "mousedown"); for (let i = 1; i <= 24; i++) { mouse(x + (X - x) * i / 24, y + (Y + past - y) * i / 24, "mousemove"); await sleep(8) } mouse(X, Y + past, "mouseup"); await sleep(40) }
/** Opens the menu of a line with the right button and chooses from it, as a person does. */
const menu = async (r, ...names) => {
    let p = r.classList.contains("own") ? $("menu") : $("tabContextMenu"); hit(r, { type: "contextmenu", button: 2 }); if (!await until(() => p.state === "open", 3000)) return "no menu"
    for (const n of names) { const m = [...p.children].find(m => m.label?.startsWith(n)); if (!m) { const had = [...p.children].map(m => m.label).join("|"); p.hidePopup(); return "no " + n + " in " + had } if (m.localName === "menu") { m.openMenu(true); p = m.menupopup; await until(() => p.state === "open", 3000) } else { p.activateItem(m); await sleep(150) } }
    if (p.state === "open") { const had = [...p.children].map(m => m.label ?? "-").join("|"); $("menu").hidePopup(); $("tabContextMenu").hidePopup(); return had }
}
const group = n => Tabs.groups.find(g => g.name === n)
"""
ONE = START + r"""
await until(() => title() === "one"); for (const p of ["/two", "/three", "/four", "/five"]) await open(p)
await step1("a new group by the menu, named on the spot", async () => { const r = await menu(tab("two").row, "Add to a new group"); const f = await until(() => document.activeElement?.localName === "input" && document.activeElement.closest(".own") && document.activeElement); type("School"); key("VK_RETURN"); await sleep(50); return [r ?? "", !!f, list()] })
await step1("another tab into it", async () => { const r = await menu(tab("four").row, "Add to a group", "School"); return [r ?? "", list()] })
await step1("a link from it opens in it", async () => { Tabs.pick(tab("two")); await sleep(200); click(20, 90, { button: 1 }); await until(() => tab("six")); return list() })
await step1("folded", async () => { Tabs.pick(tab("one")); await sleep(100); hit(group("School").row.querySelector("button")); await sleep(50); const a = list(); key("VK_TAB", { ctrlKey: true }); const b = Tabs.active.title; Tabs.pick(tab("four")); const c = list(); Tabs.pick(tab("one")); const d = list(); hit(group("School").row.querySelector("button")); await sleep(50); return [a, b, c, d === a, list()] })
await step1("dragged in, out and past", async () => {
    const out = []; await drag(tab("one").row, tab("two").row); out.push(list()); await drag(tab("one").row, tab("two").row, -4); await drag(tab("one").row, group("School").row, -6); out.push(list())
    await drag(tab("five").row, tab("four").row); out.push(list()); await drag(tab("five").row, tab("three").row); out.push(list()); Tabs.fold(group("School"), true); await drag(tab("one").row, group("School").row, 4); out.push(list()); await drag(tab("one").row, group("School").row, -4); out.push(list()); Tabs.fold(group("School"), false); return out })
await step1("the whole group dragged", async () => { const r = group("School").row, out = []; await drag(r, tab("three").row, 6); out.push(list(), group("School").shut); await drag(r, tab("one").row, -4); out.push(list()); await drag(r, tab("one").row, 6); out.push(list()); return out })
await step1("several chosen", async () => {
    hit(tab("one").row); hit(tab("three").row, { ctrlKey: true }); const a = $$(".chosen").length, open = Tabs.active.title; const r = await menu(tab("three").row, "Add 2 tabs", "New group"); await sleep(100); type("Fun"); key("VK_RETURN"); await sleep(50); const b = list(); hit(tab("one").row); hit(tab("four").row, { shiftKey: true }); const c = $$(".chosen").length; hit(tab("five").row); return [a, open, r ?? "", b, c, $$(".chosen").length] })
await step1("a group past a group", async () => { const r = group("School").row, out = []; await drag(r, group("Fun").row, -4); out.push(list()); await drag(r, tab("three").row, 4); out.push(list()); return out })
await step1("colour", async () => { const g = group("Fun"), a = g.colour, r = await menu(g.row, "Colour", "Violet"); return [a, r ?? "", g.colour, getComputedStyle(tab("three").row).getPropertyValue("--tint")] })
await step1("taken out, two at once keep their order", async () => { Tabs.choose([tab("two"), tab("four")]); const r = await menu(tab("two").row, "Take out"); const a = list(); Tabs.gather([tab("two"), tab("four")], group("School")); return [r ?? "", a, list()] })
await step1("closed and brought back", async () => { Tabs.pick(tab("five")); const a = list(), r = await menu(group("School").row, "Close its"); await until(() => !tab("two")); const b = list(), n = Tabs.groups.length; $("toast").querySelector("button").click(); await until(() => tab("two")); return [r ?? "", b, n, a, list()] })
await step1("only a whole group moves to a workspace as one", async () => { Tabs.addSpace("Later", [tab("one")]); const id = Tabs.spaces[1].id, a = [list(), !!tab("one").group]; Tabs.toSpace(Tabs.members(group("School").id), id); const b = list(); Tabs.goSpace(id); await sleep(50); const c = list(); Tabs.toSpace(Tabs.members(group("School").id), ""); Tabs.toSpace(tab("one"), ""); Tabs.goSpace(""); return [...a, b, c, list()] })
await step1("nothing tears a group", async () => { const g = group("School"), out = [], whole = () => { const l = Tabs.all.map(t => t.group); return l.every((x, i) => !x || l.indexOf(x) + l.slice(0, i).filter(y => y === x).length === i) }; Tabs.move(tab("five"), Tabs.members(g.id)[1].index); out.push(whole()); Cfg.set("newTabNext", true); Tabs.pick(Tabs.members(g.id)[0]); const t = Tabs.add(base + "/six"); out.push(whole(), t.group === g.id); Tabs.close(t); Tabs.add(base + "/six", { index: Tabs.members(g.id)[1].index, group: "" }); out.push(whole()); Tabs.close(Tabs.active); Tabs.pin(Tabs.members(g.id)[1]); out.push(whole()); const p = Tabs.all.find(t => t.pinned); out.push(p.group); Tabs.pin(p); Tabs.gather([p], g); out.push(whole()); return out })
await step1("the menus", async () => [await menu(tab("two").row, "Close more"), await menu(tab("two").row), await menu(group("School").row)])
await step1("at the top", async () => { Cfg.set("tabs", "top"); await sleep(200); const r = group("School").row.getBoundingClientRect(), a = [r.top < 60, r.width > 40 && r.width < 201, list() === before]; Cfg.set("tabs", "left"); await sleep(100); return a })
Tabs.fold(group("Fun"), true); Tabs.pick(tab("five")); results.last = list(); dump("PROBE last = " + JSON.stringify(list() + " / " + all()) + "\n"); await sleep(300); quit(); await sleep(4000); return "still here"
""".replace("list() === before", "$$('#strip .tab.in').length > 2")
TWO = START + r"""
await until(() => Tabs.all.length > 4, 8000); Tabs.all.filter(t => t.home).forEach(t => Tabs.close(t)); for (const t of Tabs.all) Tabs.wake(t); await until(() => Tabs.all.every(t => !t.busy && t.linkedBrowser.contentTitle))
await step1("again", async () => list() + " / " + all())
await step1("ungrouped", async () => { const r = await menu(group("School").row, "Ungroup"); return [r ?? "", Tabs.groups.length, Tabs.all.length] })
return 1
"""
home = tempfile.mkdtemp(prefix="traevl-groups-"); bad = 0; said = {}
want = {"a new group by the menu, named on the spot": ["", True, "one #School -two three four five"], "another tab into it": ["", "one #School -two -four three five"], "a link from it opens in it": "one #School -two -six -four three five",
    "folded": ["one #School3 three five", "three", "one #School3 -four three five", True, "one #School -two -six -four three five"],
    "dragged in, out and past": ["#School -two -one -six -four three five", "one #School -two -six -four three five", "one #School -two -six -five -four three", "one #School -two -six -four three five", "#School3 one three five", "one #School3 three five"],
    "the whole group dragged": ["one three #School -two -six -four five", False, "#School -two -six -four one three five", "one #School -two -six -four three five"],
    "several chosen": [2, "one", "", "#Fun -one -three #School -two -six -four five", 5, 0], "a group past a group": ["#School -two -six -four #Fun -one -three five", "#Fun -one -three #School -two -six -four five"], "colour": ["blue", "", "violet", "#9370d0"],
    "taken out, two at once keep their order": ["", "#Fun -one -three #School -six two four five", "#Fun -one -three #School -six -two -four five"], "closed and brought back": ["", "#Fun -one -three five", 1, "#Fun -one -three #School -six -two -four five", "#Fun -one -three #School -six -two -four five"],
    "only a whole group moves to a workspace as one": ["#Fun -three #School -six -two -four five", False, "#Fun -three five", "one #School -six -two -four", None], "nothing tears a group": [True, True, True, True, True, "", True], "the menus": None, "at the top": [True, True, True], "last": None, "again": None, "ungrouped": ["", 1, 6]}
def fits(k, v):
    said[k] = v
    if k == "again": return v == said.get("last", "").removesuffix(" New tab")
    if k == "last": print("    ", v); return "#Fun" in v and "#School" in v and v.count("*") == 4
    if k == "the menus": print("    ", *v, sep="\n     "); return "Tabs below" in v[0] and "Take out of the group" in v[1] and "Ungroup" in v[2]
    if k.startswith("only a whole"): print("    ", v[4]); return v[:4] == want[k][:4] and "-six -two -four" in v[4]
    return v == want[k]
try:
    for js, n in ((ONE, 16), (TWO, 2)):
        d = Desk(pages, probe=js, keep=home, prefs={"traevl.settings": json.dumps({"welcomed": True, "startWith": "tabs"})} if js is ONE else {})
        try:
            bad += d.judge(fits, n, 10); js is ONE and (d.wait(lambda: d.p.poll() is not None, 8) or print("WRONG it didn't quit"))
            for l in dict.fromkeys(d.errors()): print("  said:", l[:300])
        finally: d.close(keep=True)
        (pathlib.Path(home) / "log.txt").unlink(missing_ok=True)
finally: shutil.rmtree(home, ignore_errors=True)
sys.exit(bool(bad))

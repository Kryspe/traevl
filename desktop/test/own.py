"""The user's own scripts and styles, dark pages, the pace of drawing, what sites can recognise, the switch for one site, forgetting everything at the end."""
import os, re, sys; os.environ["DESK_HZ"] = "240"
from desk import *
FP = """<title>x</title><script>const c=document.createElement('canvas'),x=c.getContext('2d');x.fillStyle='#fed';x.fillRect(0,0,300,150);x.fillStyle='#069';x.font='18px Arial';x.fillText('Hello fp',2,20);x.fillRect(100,5,60,20);let h=0;for(const k of c.toDataURL())h=(h*31+k.charCodeAt(0))|0;
const g=document.createElement('canvas').getContext('webgl'),e=g&&g.getExtension('WEBGL_debug_renderer_info');document.title=JSON.stringify([h,navigator.hardwareConcurrency,g?g.getParameter(e?e.UNMASKED_RENDERER_WEBGL:g.RENDERER):'',location.host+location.search])</script>"""
pages = {"/": "<!doctype html><title>one</title><h1>one</h1>", "/raf": "<title>0</title><body style='height:4000px'><script>n=0;f=()=>{n++;requestAnimationFrame(f)};f();setInterval(()=>{document.title=n;n=0},500)</script>", "/fp": FP,
    "/script": "<!doctype html><title>page</title><p id=p>red</p><script>var secret = 7; addEventListener('load', () => document.title = [document.title, typeof mine, getComputedStyle(p).color, document.documentElement.dataset.early || ''].join('|'))</script>",
    "/light": "<!doctype html><title>light</title><p>x", "/dark": "<!doctype html><title>dark</title><body style='background:#111;color:#eee'>x", "/ua": lambda h: (200, {"Content-Type": "text/html"}, ("<title>x</title><script>document.title = JSON.stringify([navigator.userAgent, " + json.dumps(h.headers["User-Agent"]) + "])</script>").encode()), "/set": lambda h: (200, {"Content-Type": "text/html", "Set-Cookie": "who=me; Max-Age=9999"}, b"<title>set</title>"), "/get": lambda h: (200, {"Content-Type": "text/html"}, ("<title>[" + (h.headers.get("Cookie") or "") + "]</title>").encode())}
JS = HELP + r"""
const S = ChromeUtils.importESModule("chrome://traevl/content/scripts.sys.mjs"), other = p => base.replace("localhost", "news.test") + p
const shot = async () => { const c = document.createElement("canvas"); c.width = c.height = 1; const b = Tabs.active.linkedBrowser, i = await b.browsingContext.currentWindowGlobal.drawSnapshot(new DOMRect(300, 300, 1, 1), 1, "white"); const x = c.getContext("2d"); x.drawImage(i, 0, 0); return x.getImageData(0, 0, 1, 1).data[0] }
await until(() => title() === "one")
if (Services.env.get("SECOND")) { await step1("cookies after the end", async () => { await show("/get"); const { PlacesUtils: P } = ChromeUtils.importESModule("resource://gre/modules/PlacesUtils.sys.mjs"); return [title(), !!await P.history.fetch(base + "/fp")] }); return 1 }
await step1("own scripts", async () => {
    await IOUtils.makeDirectory(S.FOLDER, { ignoreExisting: true })
    await IOUtils.writeUTF8(PathUtils.join(S.FOLDER, "a.user.js"), "// ==UserScript==\n// @name A\n// @match http://localhost/*\n// ==/UserScript==\nvar mine = 1; document.title += '+' + unsafeWindow.secret + typeof secret")
    await IOUtils.writeUTF8(PathUtils.join(S.FOLDER, "b.js"), "// @match *://news.test/*\ndocument.title += '+wrong'")
    await IOUtils.writeUTF8(PathUtils.join(S.FOLDER, "c.user.js"), "// ==UserScript==\n// @include http://localhost*/script*\n// @run-at document-start\n// ==/UserScript==\ndocument.documentElement.dataset.early = document.body ? 'late' : 'early'")
    await IOUtils.writeUTF8(PathUtils.join(S.FOLDER, "d.css"), "/* @match http://localhost/* */\n#p { color: rgb(1, 2, 3) }")
    const n = await S.loadScripts(); await show("/script"); await until(() => title().includes("|")); const a = title(); Cfg.set("scripts", false); await sleep(200); await show("/script"); await until(() => title().includes("|")); return [n, a, title()] })
await step1("dark pages", async () => { await show("/light"); const a = await shot(); Cfg.set("forceDark", true); await sleep(150); await show("/light?2"); await sleep(200); const b = await shot(); await show("/dark"); await sleep(200); const c = await shot(); Cfg.set("forceDark", false); return [a > 200, b < 60, c < 60] })
// the middle one of several readings: a single one may span the change, or a moment when the computer is busy with something else
const read = async (n, move) => { const all = []; for (let i = 0; i < n; i++) { for (let k = 0; k < 5; k++) { if (move) EU.synthesizeMouseAtPoint(500 + i * 5 + k, 400, { type: "mousemove" }, window); await sleep(100) } all.push(+title() * 2) } return all.sort((a, b) => a - b)[n >> 1] }
await step1("pace: calm, then moving, then calm", async () => {
    await show("/raf"); await sleep(2500); const a = await read(3); await read(2, true); const b = await read(5, true); await sleep(2500); return [a, b, await read(3)].map(x => x > 150 ? "fast" : x > 20 && x < 75 ? "slow" : x)
})
await step1("pace: always 120", async () => { EU.synthesizeMouseAtPoint(500, 400, { type: "mousemove" }, window); Cfg.set("pace", "120"); await sleep(2000); const a = await read(5); Cfg.set("pace", "auto"); return a > 100 && a < 135 || a })
await step1("what sites recognise", async () => { const see = async u => { await show(u); const at = new URL(u, base); await until(() => JSON.parse(title())[3] === at.host + at.search); return JSON.parse(title()) }; const a = await see("/fp"), b = await see("/fp?again"), c = await see(other("/fp")); Cfg.set("disguise", false); const d = await see("/fp?plain"); Cfg.set("disguise", true); return [a[0] === b[0], a[0] !== c[0] || [a, c], d[1] > 8 || d[1], a[1], a[2]] })
await step1("who we say we are", async () => { await show("/ua"); return JSON.parse(await until(() => title().startsWith("[") && title())) })
await step1("the switch for one site", async () => { await show("/fp"); await until(() => title().startsWith("[")); const a = JSON.parse(title())[0]; press($("site")); const sw = await until(() => $$(".row").find(r => r.textContent.includes("Protection against tracking"))?.querySelector("button")); await sleep(400); press(sw); await sleep(800); await until(() => title().startsWith("[")); const b = JSON.parse(title())[0], l = Services.perms.all.filter(p => p.type === "trackingprotection").map(p => p.principal.host); key("KEY_Escape"); return [a !== b, l] })
await step1("closing many tabs asks", async () => { Cfg.set("confirmClose", true); Tabs.add(base + "/dark"); await sleep(300); const p = leaveWindow(); const b = await until(() => button(".dialog", "Stay")); press(b); const r = await p; Cfg.set("confirmClose", false); return r })
await step1("cross on hover", async () => { Cfg.set("closeButtons", "hover"); await sleep(100); const r = $$(".tab.lazy").length, x = getComputedStyle($$(".tab.lazy:not(:hover) .x")[0]).display; Cfg.set("closeButtons", "all"); return [r > 0, x] })
await step1("a cookie before the end", async () => { Cfg.set("remember", false); await show("/set"); await show("/get"); return title() })
setTimeout(quit, 300); return 1
"""
want = {"own scripts": [4, "page+7undefined|undefined|rgb(1, 2, 3)|early", None], "dark pages": [True, True, True], "pace: calm, then moving, then calm": ["slow", "fast", "slow"], "pace: always 120": True, "what sites recognise": [True, True, True, 8, None], "who we say we are": 0, "the switch for one site": [True, ["localhost"]],
    "closing many tabs asks": False, "cross on hover": [True, "none"], "a cookie before the end": "[who=me]", "cookies after the end": ["[]", False]}
def fine(k, v):
    if k == "who we say we are": return v[0] == v[1] and re.fullmatch(r"Mozilla/5\.0 \(X11; Linux x86_64; rv:(\d+\.0)\) Gecko/20100101 Firefox/\1", v[0])
    if k == "own scripts": return v[:2] == want[k][:2] and v[2].startswith("page|undefined|rgb(") and "1, 2, 3" not in v[2]
    if k == "what sites recognise": return v[:4] == want[k][:4] and "or similar" in v[4]
    return v == want[k]
keep = pathlib.Path(tempfile.mkdtemp(prefix="traevl-own-")); prefs = {"privacy.resistFingerprinting": False} # the pace and the lighter disguise; everybody's look has shield.py
d = Desk(pages, probe=JS, keep=keep, host="localhost", prefs=prefs)
try:
    bad = d.judge(fine, len(want) - 1); d.wait(lambda: d.p.poll() is not None, 12)
    if d.p.poll() is None: bad += 1; print("WRONG it didn't close by itself")
finally: d.close(keep=True)
os.environ["SECOND"] = "1"; (keep / "log.txt").unlink(); d = Desk(pages, probe=JS, keep=keep, host="localhost", prefs=prefs)
try: sys.exit(bool(bad + d.judge(fine, 1)))
finally: d.close()

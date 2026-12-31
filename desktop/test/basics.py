"""What every browser must do: drop-downs, questions, permissions, search, size, downloads, errors, PDF, full screen, reader, menus."""
import sys, json, pathlib; from desk import Desk, HELP
big = "style='position:fixed;left:20px;top:20px;width:260px;height:60px'"
html = lambda body, title="Start": f"<!doctype html><meta charset=utf-8><title>{title}</title>{body}"
article = html("<article><h1>A long story</h1>" + "<p>" + "Once upon a time there was a browser that wanted to be read in peace, and so it was. " * 12 + "</p>" * 1 + ("<p>" + "The next part of it goes on for a while with many words, commas and sentences. " * 12 + "</p>") * 5 + "</article>", "A long story")
def auth(h):
    import base64
    ok = h.headers.get("Authorization") == "Basic " + base64.b64encode(b"ann:secret").decode()
    return (200, {"Content-Type": "text/html"}, b"<title>let in</title>") if ok else (401, {"WWW-Authenticate": 'Basic realm="Lab"', "Content-Type": "text/html"}, b"<title>no</title>")
pages = {
    "/": html("start"), "/two": html("two", "Two"), "/auth": auth,
    "/select": html(f"<select {big} onchange='document.title=value'><option>one<option>two<option>three</select>"),
    "/ask": html(f"<button {big} onclick='document.title=\"got \"+prompt(\"Your name?\",\"nobody\")'>ask</button>"),
    "/leave": html(f"<textarea {big}></textarea><script>onbeforeunload=e=>{{if(document.querySelector('textarea').value)e.preventDefault()}}</script>"),
    "/where": html(f"<button {big} onclick='navigator.geolocation.getCurrentPosition(()=>document.title=\"found\",e=>document.title=\"no \"+e.code)'>x</button>"),
    "/note": html(f"<button {big} onclick='Notification.requestPermission().then(r=>document.title=r)'>x</button>"),
    "/camera": html(f"<button {big} onclick='navigator.mediaDevices.getUserMedia({{video:true,audio:true}}).then(s=>{{document.title=s.getTracks().length+\" tracks\"}},e=>document.title=e.name)'>x</button>"),
    "/form": html(f"<form><input required style='position:fixed;left:20px;top:120px'><button {big}>send</button></form>"),
    "/words": html("<p>apple pear apple</p><p>Apple plum</p>"),
    "/file": lambda h: (200, {"Content-Type": "application/octet-stream", "Content-Disposition": 'attachment; filename="thing.bin"'}, b"x" * 300000),
    "/full": html(f"<div id=d>film</div><button {big} onclick='d.requestFullscreen().then(()=>document.title=\"full\",e=>document.title=e.name)'>x</button><script>document.onfullscreenchange=()=>{{if(!document.fullscreenElement)document.title='small'}}</script>"),
    "/pop": html("<script>window.open('/two')</script>"), "/story": article,
    "/link": html(f"<a {big} href=/two>a link</a>"), "/keys": html("<script>onkeydown=e=>document.title='key '+e.key</script>", "Keys"), "/blank": html(f"<a {big} href=/two target=_blank>a link</a>"), "/spell": html(f"<textarea {big} spellcheck=true lang=en>helllo </textarea><script>document.querySelector('textarea').focus()</script>"),
}
js = HELP + """
await step1("drop-down", async () => { await show("/select"); click(100, 40); const p = await until(() => { const p = document.getElementById("ContentSelectDropdown")?.menupopup ?? $$("#ContentSelectDropdown menupopup")[0]; return p?.state === "open" && p }); p.activateItem(p.children[2]); return await until(() => title() === "three") })
await step1("prompt", async () => { await show("/ask"); click(100, 40); const i = await until(() => $$(".dialog input")[0]); const had = i.value; i.select(); type("Ann"); key("KEY_Enter"); return await until(() => title() === "got Ann") && had === "nobody" })
await step1("sign-in", async () => { Tabs.go(base + "/auth"); await until(() => $$(".dialog input").length === 2); type("ann"); key("KEY_Tab"); type("secret"); key("KEY_Enter"); return await until(() => title() === "let in") })
await step1("may lose text", async () => {
    const t = Tabs.add(base + "/leave"); await until(() => t.linkedBrowser.hasBeforeUnload); await sleep(200); click(100, 40); await sleep(100); type("abc"); await sleep(200); Tabs.askClose(t)
    const stay = await until(() => button(".dialog", "Stay")); stay.click(); await sleep(200); const kept = Tabs.all.includes(t); Tabs.askClose(t); (await until(() => button(".dialog", "Leave"))).click(); return kept && await until(() => !Tabs.all.includes(t)) })
await step1("place refused", async () => { await show("/where"); click(100, 40); const b = await until(() => button(".asks", "Block")); const text = $$(".asks p")[0].textContent; b.click(); return await until(() => title() === "no 1") && text })
await step1("notifications", async () => { await show("/note"); click(100, 40); (await until(() => button(".asks", "Allow"))).click(); return await until(() => title() === "granted") })
await step1("camera", async () => { await show("/camera"); click(100, 40); const b = await until(() => button(".asks", "Allow once")); const text = $$(".asks p")[0].textContent; b.click(); const ok = await until(() => title() === "2 tracks") || title(); return [ok, text] })
await step1("empty field", async () => { await show("/form"); click(100, 40); return await until(() => document.getElementById("note").state === "open" && document.getElementById("noteIn").textContent) })
await step1("find", async () => { await show("/words"); key("f", { ctrlKey: true }); await until(() => Find.open); type("apple"); await until(() => /of/.test(document.getElementById("findCount").textContent)); const a = document.getElementById("findCount").textContent; key("KEY_Enter"); await until(() => document.getElementById("findCount").textContent !== a); const b = document.getElementById("findCount").textContent; key("KEY_Escape"); return [a, b, Find.open] })
await step1("zoom", async () => { Tabs.active.linkedBrowser.focus(); key("+", { ctrlKey: true }); await until(() => Tabs.active.linkedBrowser.fullZoom > 1.05); const z = Tabs.active.linkedBrowser.fullZoom; await show("/two"); const same = Tabs.active.linkedBrowser.fullZoom; const label = document.getElementById("zoom").textContent; key("0", { ctrlKey: true }); return [z.toFixed(2), same.toFixed(2), label, await until(() => Tabs.active.linkedBrowser.fullZoom === 1)] })
await step1("download", async () => { Tabs.go(base + "/file"); await until(() => Loads.all[0]?.succeeded); const d = Loads.all[0]; return [Loads.name(d), d.currentBytes, (await IOUtils.stat(d.target.path)).size, document.getElementById("toast").textContent] })
let pdf; await step1("save as PDF", async () => { await show("/words"); key("p", { ctrlKey: true }); await until(() => /PDF/.test(document.getElementById("toast").textContent), 9000); const dir = (await IOUtils.getChildren(PathUtils.parent(Loads.all[0].target.path))).find(f => f.endsWith(".pdf")); pdf = dir; return new TextDecoder().decode(await IOUtils.read(dir, { maxBytes: 5 })) })
await step1("show a PDF", async () => { Tabs.go(PathUtils.toFileURI(pdf)); return await until(() => Tabs.active.linkedBrowser.contentPrincipal.spec?.startsWith("resource://pdf.js"), 9000) && await until(async () => /apple/.test((await Tabs.page(Tabs.active, "text"))?.text), 9000) })
await step1("find in a PDF", async () => { key("f", { ctrlKey: true }); await until(() => Find.open); type("apple"); const r = await until(() => /of 3/.test(document.getElementById("findCount").textContent) && document.getElementById("findCount").textContent, 4000); key("KEY_Escape"); return r })
await step1("no such site", async () => { Tabs.go("http://nothing.invalidname.test/"); const h = await until(() => $$("#fault h1")[0]); const a = [h?.textContent, document.getElementById("address").value]; await show("/two"); return [...a, !document.getElementById("fault")] })
await step1("full screen", async () => { await show("/full"); click(100, 40); const on = await until(() => title() === "full" && document.documentElement.classList.contains("bare")); await sleep(300); const h = Tabs.active.linkedBrowser.getBoundingClientRect(); key("KEY_Escape"); return [on, h.top, h.left, await until(() => title() === "small" && !document.documentElement.classList.contains("bare"))] })
await step1("pop-up blocked", async () => { await show("/pop"); const b = await until(() => button(".asks", "Open")); const n = Tabs.all.length; b.click(); const ok = await until(() => Tabs.all.length === n + 1); Tabs.close(Tabs.active); return ok })
await step1("reader", async () => { await show("/story"); const b = await until(() => !document.getElementById("reader").hidden && document.getElementById("reader")); b.click(); await until(() => Tabs.active.url.startsWith("about:reader")); const text = await until(async () => /Once upon/.test((await Tabs.page(Tabs.active, "text"))?.text)); const a = document.getElementById("address").value; read(); return [!!text, a, await until(() => Tabs.active.url.endsWith("/story"))] })
await step1("link menu", async () => { await show("/link"); click(100, 40, { type: "contextmenu", button: 2 }); const m = document.getElementById("contentAreaContextMenu"); await until(() => m.state === "open"); const all = [...m.children].map(x => x.label).filter(Boolean); m.hidePopup(); return all })
await step1("spelling", async () => { await show("/spell"); await sleep(600); click(30, 32, { type: "contextmenu", button: 2 }); const m = document.getElementById("contentAreaContextMenu"); await until(() => m.state === "open"); const all = [...m.children].map(x => x.label).filter(Boolean).slice(0, 3); m.hidePopup(); return all })
await step1("the keyboard is in a new tab", async () => { focusAddress(); const t = Tabs.add(base + "/keys"); await until(() => title() === "Keys" && !t.busy); await sleep(150); key("x"); const ok = await until(() => title() === "key x", 1500); Tabs.close(t); return ok })
await step1("new tab from a link", async () => { await show("/blank"); const n = Tabs.all.length, from = Tabs.active; click(100, 40); const ok = await until(() => Tabs.all.length === n + 1 && title() === "Two"); Tabs.close(Tabs.active); return ok && Tabs.active === from })
await step1("ctrl click", async () => { await show("/link"); const n = Tabs.all.length, from = Tabs.active; click(100, 40, { ctrlKey: true }); return await until(() => Tabs.all.length === n + 1) && Tabs.active === from })
await step1("back and forward", async () => { await show("/two"); await show("/words"); key("KEY_ArrowLeft", { altKey: true }); const a = await until(() => Tabs.active.url.endsWith("/two")); await sleep(200); key("KEY_ArrowRight", { altKey: true }); return a && await until(() => Tabs.active.url.endsWith("/words")) })
await step1("suggestions", async () => { focusAddress(); type("local"); await until(() => $$(".hint").length > 1); const a = document.getElementById("address"), r = [a.value, $$(".hint").length]; key("KEY_Escape"); key("KEY_Escape"); return r })
await step1("bookmark", async () => { await show("/two"); key("d", { ctrlKey: true }); return await until(() => Tabs.active.marked) })
return results
"""
want = {"the keyboard is in a new tab": True, "drop-down": True, "prompt": True, "sign-in": True, "may lose text": True, "notifications": True, "find": ["1 of 3", "2 of 3", False], "zoom": ["1.10", "1.10", "110 %", True], "save as PDF": "%PDF-", "show a PDF": True, "full screen": [True, 0, 0, True], "pop-up blocked": True, "new tab from a link": True, "ctrl click": True, "back and forward": True, "bookmark": True}
if __name__ == "__main__":
    d = Desk(pages, probe=js, host="localhost", prefs={"spellchecker.dictionary_path": str(pathlib.Path(__file__).parent / "words"), "media.navigator.streams.fake": True, "network.dns.disableIPv6": True, "media.navigator.permission.disabled": False})
    try:
        def fine(k, v):
            if k in want: return v == want[k]
            return {"place refused": lambda: "know your location" in str(v), "camera": lambda: v[0] is True and "camera and microphone" in v[1], "empty field": lambda: isinstance(v, str) and len(v) > 5, "download": lambda: v[:3] == ["thing.bin", 300000, 300000], "no such site": lambda: "can't be found" in str(v[0]) and "invalidname" in v[1] and v[2] is True,
                    "reader": lambda: v[0] and v[1].endswith("/story") and v[2], "link menu": lambda: "Open link in new tab" in v and "Inspect" in v, "spelling": lambda: "hello" in v, "find in a PDF": lambda: "of 3" in v, "suggestions": lambda: v[1] > 1}[k]()
        bad = d.judge(fine, 26)
        if "-p" in sys.argv: d.shot(sys.argv[-1])
        sys.exit(bool(bad))
    finally: d.close()

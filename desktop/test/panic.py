"""The kill switch: one shortcut closes the browser and leaves no trace of any site, keeps what is the user's own, and is finished by the next start when the computer died halfway."""
import json, pathlib, sys, tempfile, time, zipfile; from desk import *
keep = pathlib.Path(tempfile.mkdtemp(prefix="traevl-panic-")); prof = keep / "profile"; bad = 0; HOSTS = {"network.dns.localDomains": "news.test,secret-place.test,mine.test", "extensions.webextensions.keepStorageOnUninstall": True, "extensions.webextensions.keepUuidOnUninstall": True} # the extension is installed anew at every start
def page(r): return 200, {"Content-Type": "text/html", "Set-Cookie": "who=me; Max-Age=99999", "Cache-Control": "max-age=9999"}, b"<title>Secret title</title><link rel=icon href=/i.svg><script>localStorage.a = 'kept words'; indexedDB.open('x').onupgradeneeded = e => e.target.result.createObjectStore('y')</script>"
PAGES = {"/": page, "/ask": "<!doctype html><title>asks</title><h1>x</h1><script>addEventListener('beforeunload', e => { e.preventDefault(); e.returnValue = 1 })</script>", "/i.svg": lambda r: (200, {"Content-Type": "image/svg+xml", "Cache-Control": "max-age=9999"}, b"<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 9 9'><rect width='9' height='9' fill='teal'/></svg>")}
def ok(what, good, more=""):
    global bad; bad += not good; print("ok   " if good else "FAIL ", what, "" if good else more, flush=True)
WORDS = [b"secret-place", b"tset.ecalp-terces", b"Secret title", b"kept words", "kept words".encode("utf-16-le")]
def traces(words=WORDS): return sorted({str(f.relative_to(prof)) for f in prof.rglob("*") if f.is_file() and not f.is_symlink() and f.name != "user.js" for w in words if w in f.read_bytes().replace(b'news.test,secret-place.test,mine.test', b'')})
def run(d, code, secs=20):
    got = d.js("const { Session } = ChromeUtils.importESModule('chrome://traevl/content/session.sys.mjs'); const { PlacesUtils } = ChromeUtils.importESModule('resource://gre/modules/PlacesUtils.sys.mjs'); " + code, secs); assert not (isinstance(got, dict) and "error" in got), got; return got
def visit(d):
    run(d, "await show('http://secret-place.test:%d/'); await until(() => title() === 'Secret title'); await sleep(900); key('+', { ctrlKey: true }); const p = Tabs.active.linkedBrowser.contentPrincipal; Services.perms.addFromPrincipal(p, 'geolocation', 1); Tabs.add('http://news.test:%d/'); await sleep(700); Session.save(); await sleep(500); return 1" % (d.port, d.port), 25)
def addon(d):
    """What an extension finds of its own; the first time it stores it."""
    return run(d, "const h = await until(() => WebExtensionPolicy.getByID('keep@traevl.test')?.mozExtensionHostname); await show('moz-extension://' + h + '/x.html'); return await until(() => title()?.startsWith('[') && title())")
def leave(d): d.js("setTimeout(() => Services.startup.quit(Ci.nsIAppStartup.eForceQuit), 100); return 1"); d.wait(lambda: d.p.poll() is not None, 15); d.close(keep=True)
XPI = keep / "keep.xpi"
with zipfile.ZipFile(XPI, "w") as z:
    z.writestr("manifest.json", json.dumps({"manifest_version": 2, "name": "Keep", "version": "1", "permissions": ["storage"], "browser_specific_settings": {"gecko": {"id": "keep@traevl.test"}}})); z.writestr("x.html", "<!doctype html><script src=x.js></script>")
    z.writestr("x.js", """(async () => { const { a } = await browser.storage.local.get("a"), b = localStorage.b, c = await new Promise(r => { const q = indexedDB.open("own"); q.onupgradeneeded = () => q.result.createObjectStore("s"); q.onsuccess = () => { const t = q.result.transaction("s", "readwrite").objectStore("s"), g = t.get(1); t.put(3, 1); g.onsuccess = () => r(g.result) } })
await browser.storage.local.set({ a: 1 }); localStorage.b = 2; setTimeout(() => document.title = JSON.stringify([a ?? 0, b ?? 0, c ?? 0]), 300) })()""")
try:
    d = Desk(PAGES, [XPI], probe=STEER, keep=keep, prefs={"traevl.settings": json.dumps({"welcomed": True}), **HOSTS})
    run(d, "await PlacesUtils.bookmarks.insert({ parentGuid: PlacesUtils.bookmarks.unfiledGuid, url: 'http://mine.test/', title: 'Mine' }); Cfg.set('accent', '#336699'); return 1"); first = addon(d); visit(d); leave(d); d = Desk(PAGES, [XPI], probe=STEER, keep=keep, prefs=HOSTS); visit(d); time.sleep(1); before = traces(); ok("before it there are traces", {"session.json", "permissions.sqlite", "storage.sqlite"} <= set(before) and any("places" in x for x in before) and any("cookies" in x for x in before) and any("cache2" in x for x in before), before)
    # a page that asks before it is left, and a private window: neither may hold it up
    run(d, "await show('http://news.test:%d/ask'); await sleep(200); click(60, 60); await sleep(200); key('p', { ctrlKey: true, shiftKey: true }); await until(() => [...Services.wm.getEnumerator('navigator:browser')].length === 2); return 1" % d.port)
    t = time.time()
    try: d.js("setTimeout(() => key('K', { ctrlKey: true, altKey: true, shiftKey: true }), 50); return 1", 5)
    except Exception: pass
    d.wait(lambda: d.p.poll() is not None, 15); took = round(time.time() - t, 1); ok("the shortcut closes the browser by itself", d.p.poll() is not None, took); d.close(keep=True); left = traces(); ok(f"nothing about the site is left on the disk ({took} s)", not left, left)
    d = Desk(PAGES, [XPI], probe=STEER, keep=keep, prefs=HOSTS)
    got = run(d, "return [Tabs.all.map(t => t.url), Session.closed.length, Cfg.v.remember, Cfg.v.accent, (await PlacesUtils.bookmarks.search('Mine')).length, Services.prefs.prefHasUserValue('traevl.panic'), Object.keys(Cfg.v.zooms).length]"); ok("the next start is empty, with bookmarks and settings as they were", len(got[0]) == 1 and "secret" not in got[0][0] and got[1:] == [0, True, "#336699", 1, False, 0], got)
    again = addon(d); ok("extensions keep what they stored", first == "[0,0,0]" and again == '[1,"2",3]', (first, again))
    visit(d); run(d, "Services.prefs.setBoolPref('traevl.panic', true); Cfg.set('remember', false); Services.prefs.savePrefFile(null); await sleep(300); return 1"); os.killpg(d.p.pid, 9); time.sleep(1); d.close(keep=True); ok("a computer that died halfway still has traces", bool(traces()), "")
    d = Desk(PAGES, [XPI], probe=STEER, keep=keep, prefs=HOSTS); got = run(d, "await sleep(500); return [Tabs.all.map(t => t.url), Cfg.v.remember]")
    leave(d); left = traces(WORDS[:2]); ok("the next start finishes it before anything opens", not left and len(got[0]) == 1 and "secret" not in got[0][0] and got[1] is True, (left, got))
finally: d.close(); shutil.rmtree(keep, ignore_errors=True)
print(f"{bad} wrong" if bad else "all fine"); sys.exit(bad > 0)

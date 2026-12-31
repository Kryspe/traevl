"""Addresses on the command line: at the first start, for a browser that already runs, in private, and what isn't opened. Also being the default browser."""
from desk import *
page = lambda t: f"<!doctype html><title>{t}</title>{t}"
bad = 0
def ok(what, good, more=""):
    global bad; bad += good is not True; print("ok   " if good is True else "WRONG", what, "" if good is True else "  " + str(more or good)[:500], flush=True)
PAGES = {"/": page("Front"), "/one": page("One"), "/two": page("Two"), "/three": page("Three")}
# a pretended xdg-settings, never the real one
home = pathlib.Path(tempfile.mkdtemp(prefix="traevl-line-")); ring(home); f = home / "default"; x = home / "bin/xdg-settings"
x.write_text(f'#!/bin/sh\n[ "$1" = set ] && echo "$3" > "{f}"\ncat "{f}" 2>/dev/null || echo other.desktop\n'); x.chmod(0o755); (home / "a file.html").write_text(page("File"))
# the first item stands for -no-remote: here the browser has to listen to later starts
d = Desk(PAGES, probe=STEER, keep=home, prefs={"traevl.settings": json.dumps({"welcomed": True, "startWith": "tabs"})}, line=("--new-instance", "localhost:1/first", "javascript:alert(1)", "chrome://traevl/content/window.xhtml"))
base = f"http://news.test:{d.port}"; shown = "return [...Services.wm.getEnumerator('navigator:browser')].map(w => [w.Tabs.all.map(t => t.linkedBrowser.contentTitle || t.wants), /private/.test(w.document.documentElement.className) || !!w.docShell.QueryInterface(Ci.nsILoadContext).usePrivateBrowsing])"
def again(*args, cwd=None): # started from inside, because the hidden desktop has a message bus of its own
    return d.js("const { Subprocess } = ChromeUtils.importESModule('resource://gre/modules/Subprocess.sys.mjs'); const p = await Subprocess.call({ command: '/bin/sh', workdir: " + json.dumps(str(home)) + ", arguments: ['-c', 'unset TRAEVL_REPORT TRAEVL_PROBE TRAEVL_URL; exec \"$@\"', 'x', " + json.dumps(str(ROOT / "bin/traevl-gecko")) + ", '-profile', PathUtils.profileDir, ..." + json.dumps(args) + "], environmentAppend: true, stderr: 'ignore' }); const r = await Promise.race([p.wait().then(x => x.exitCode), sleep(9000).then(() => { p.kill(); return 'still running' })]); await sleep(900); return r", 20)
try:
    got = d.js("await until(() => Tabs.all.some(t => t.linkedBrowser.contentTitle === 'Front')); " + shown, 30); ok("an address at the first start, and nothing that could do harm", isinstance(got, list) and len(got) == 1 and len(got[0][0]) == 2 and any("first" in str(t) or "localhost" in str(t) or "Problem" in str(t) for t in got[0][0]), got)
    r = again(base + "/one", base + "/two"); got = d.js(shown); ok("a second start hands its addresses over and ends", r == 0 and len(got) == 1 and got[0][0][-2:] == ["One", "Two"] and d.js("return title()") == "One", (r, got))
    again("a file.html"); got = d.js(shown); ok("a file next to it", "File" in got[0][0], got)
    n = len(got[0][0]); again("javascript:alert(1)", "data:text/html,x", "about:config", "chrome://browser/content/browser.xhtml"); got = d.js(shown); ok("other kinds of addresses aren't opened", len(got[0][0]) == n, got)
    again("--private", base + "/three"); got = d.js(shown); ok("a private window", [w for w in got if w[1]] == [[["Three"], True]], got)
    n = len(got); again(); got = d.js(shown); ok("without an address a new window", len(got) == n + 1, got)
    ok("being the default browser", d.js("return [await Standard.is(), await Standard.make(), await Standard.is()]") == [False, True, True] and f.read_text().strip() == "traevl.desktop"); e = (home / "data/applications/traevl.desktop"); real = lambda *a: subprocess.run(["/usr/bin/xdg-settings", *a], env={"PATH": "/usr/bin", "HOME": str(home), "XDG_CONFIG_HOME": str(home / "real"), "XDG_DATA_HOME": str(home / "data"), "XDG_CURRENT_DESKTOP": "niri"}, capture_output=True, text=True)
    (home / "real").mkdir(); ok("the real xdg-settings takes the entry", (real("set", "default-web-browser", "traevl.desktop").returncode, real("get", "default-web-browser").stdout.strip()) == (0, "traevl.desktop")); ok("with an entry in the menu", e.exists() and "bin/traevl" in e.read_text() and subprocess.run(["desktop-file-validate", str(e)], capture_output=True).returncode == 0, e.exists() and subprocess.run(["desktop-file-validate", str(e)], capture_output=True).stdout.decode())
    for l in dict.fromkeys(d.errors()): print("  said:", l[:300])
finally: d.close(); shutil.rmtree(home, ignore_errors=True)
sys.exit(bad)

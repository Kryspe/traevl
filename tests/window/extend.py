from common import *
ext = HOLD / "ext"; ext.mkdir(parents=True, exist_ok=True)
(ext / "manifest.json").write_text(json.dumps({"manifest_version": 3, "name": "Hello extension", "description": "Adds a word", "version": "1.0", "content_scripts": [{"matches": ["<all_urls>"], "js": ["c.js"]}]}))
(ext / "c.js").write_text("fetch('/from-extension')")
s = Site({"/": "<title>T</title><p>x</p>", "/other": "<title>O</title><p>x</p>", "/from-js": "", "/from-extension": "", "/color": ""}); base = f"http://main.localhost:{s.port}"
r = Rig(61, settings={"welcomed": True, "extensions": [str(ext)]}); d = r.dir / "config/browser/scripts"; d.mkdir()
(d / "a.js").write_text(f"// ==UserScript==\n// @match {base}/other*\n// ==/UserScript==\nfetch('/from-js')")
(d / "b.css").write_text("/* @match http://main.localhost/* */ p { background: rgb(1, 2, 3) }"); (d / "c.js").write_text("fetch('/color?' + getComputedStyle(document.querySelector('p')).backgroundColor.replace(/ /g,''))")
try:
    r.start(base + "/"); time.sleep(1); ok("a script stays off other pages", "/from-js" not in s.paths()); addr(r, base + "/other", 1.2); ok("a script runs where it should", "/from-js" in s.paths())
    ok("a style runs", any("rgb(1,2,3)" in p for p in s.paths()), s.paths()); ok("a content script of an extension runs", "/from-extension" in s.paths(), s.paths())
    r.key("ctrl+comma"); r.click(330, 428); r.shot("ext"); r.key("ctrl+q", 1); r.browser.wait(8)
    s.seen.clear(); r.start(base + "/"); time.sleep(1); ok("and again after a restart, by itself", "/from-extension" in s.paths(), s.paths()); done(r)
finally: r.stop()

"""What the other suites leave out: links to other programs, saving pictures, security keys, extensions from a page, developer tools, private windows and agents.
Leaves its folder behind (traevl-rest-…, in TMPDIR)."""
import base64; from desk import *
bad = 0
def ok(what, good, more=""):
    global bad; bad += good is not True; print("ok   " if good is True else "WRONG", what, "" if good is True else "  " + str(more or good)[:600], flush=True)
PNG = base64.b64decode("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==")
PAGES = {"/": """<!doctype html><title>front</title><style>*{margin:0}a,img,button{position:absolute;left:20px;width:200px;height:40px;display:block}</style>
<a href='mailto:someone@site.test?subject=hey' style='top:20px'>mail</a><img src=/pic.png style='top:80px'><a href=/x.xpi style='top:140px'>extension</a><button style='top:200px'>key</button><a href='thing:abc' style='top:260px'>program</a>
<script>const id=()=>crypto.getRandomValues(new Uint8Array(32));document.querySelector('button').onclick=async()=>{try{const c=await navigator.credentials.create({publicKey:{challenge:id(),rp:{name:'t'},user:{id:id(),name:'u',displayName:'u'},pubKeyCredParams:[{type:'public-key',alg:-7}],authenticatorSelection:{userVerification:'discouraged'}}});
const g=await navigator.credentials.get({publicKey:{challenge:id(),userVerification:'discouraged',allowCredentials:[{type:'public-key',id:c.rawId}]}});document.title='key '+g.type}catch(e){document.title='key '+e.name+' '+e.message}}</script>""",
    "/pic.png": lambda h: (200, {"Content-Type": "image/png"}, PNG), "/x.xpi": lambda h: (200, {"Content-Type": "application/x-xpinstall"}, (ROOT / "ext/ublock-origin.xpi").read_bytes())}
home = pathlib.Path(tempfile.mkdtemp(prefix="traevl-rest-")); apps = home / "data/applications"; apps.mkdir(parents=True); (home / "config").mkdir(); mail = home / "mail.txt"; run = home / "mailer"
run.write_text(f'#!/bin/sh\necho "$1" > "{mail}"\n'); run.chmod(0o755)  # a pretended mail program
(apps / "mailer.desktop").write_text(f"[Desktop Entry]\nType=Application\nName=Mailer\nExec={run} %u\nMimeType=x-scheme-handler/mailto;x-scheme-handler/thing;\n")
(home / "config/mimeapps.list").write_text("[Default Applications]\nx-scheme-handler/mailto=mailer.desktop\nx-scheme-handler/thing=mailer.desktop\n")
d = Desk(PAGES, probe=STEER, keep=home, host="localhost", prefs={"traevl.settings": json.dumps({"welcomed": True}), "security.webauth.webauthn_enable_softtoken": True, "security.webauth.webauthn_enable_usbtoken": False})
try:
    d.js("await until(() => title() === 'front'); return 1", 30)
    ok("a mail link opens the mail program", d.js("click(60, 40); return 1") == 1 and bool(d.wait(mail.exists, 6)) and mail.read_text().startswith("mailto:someone@site.test"))
    r = d.js("""click(60, 280); const ask = await until(() => [...Services.wm.getEnumerator(null)].find(w => /handling/.test(w.location.href)), 4000); if (!ask) return { windows: [...Services.wm.getEnumerator(null)].map(w => w.location.href), asks: $$('.asks, .dialog').map(x => x.textContent) }
const go = await until(() => { const b = ask.document.querySelector('dialog')?.getButton('accept'); return b && !b.disabled && b }); await sleep(1500); go?.click(); await sleep(900); return ['asked', [...Services.wm.getEnumerator(null)].map(w => w.location.href)]""", 20)
    ok("a link to any other program asks first", isinstance(r, list) and r[0] == "asked" and bool(d.wait(lambda: mail.read_text().startswith("thing:"), 6)), (r, mail.read_text()))
    r = d.js("""click(60, 100, { type: 'contextmenu', button: 2 }); const m = $('contentAreaContextMenu'); await until(() => m.state === 'open'); const i = [...m.querySelectorAll('menuitem')].find(x => x.label === 'Save image'); if (!i) return [...m.querySelectorAll('menuitem')].map(x => x.label)
m.activateItem(i); await until(() => Loads.all[0]?.succeeded); return Loads.all[0] ? [Loads.name(Loads.all[0]), (await IOUtils.stat(Loads.all[0].target.path)).size] : 'nothing came'""")
    ok("a picture is saved from the menu", r == ["pic.png", len(PNG)], r)
    r = d.js("""const S = Cc["@mozilla.org/webauthn/service;1"].getService(Ci.nsIWebAuthnService); S.addVirtualAuthenticator("ctap2", "usb", false, false, true, false); click(60, 220); await until(() => /^key/.test(title()), 9000); return [title(), $$('.asks').map(x => x.textContent)]""", 20); ok("a security key makes a login and signs in", r[0] == "key public-key" if isinstance(r, list) else r, r)
    r = d.js("""click(60, 160); const out = []; for (let i = 0; i < 4; i++) { const b = await until(() => $$('.dialog footer button')[0], 7000); if (!b) break; out.push(b.textContent.trim()); b.click(); await sleep(400) }
const { AddonManager } = ChromeUtils.importESModule('resource://gre/modules/AddonManager.sys.mjs'), a = await until(() => AddonManager.getAddonByID('uBlock0@raymondhill.net'), 4000); return [out, !!a?.isActive, a?.signedState > 0]""", 45)
    ok("an extension from a page: asked about, then it is there", r == [["Add"], True, True], r)
    r = d.js("""const before = Hub.wins().length, all = () => [...Services.wm.getEnumerator('navigator:browser')]; openWindow({ private: true, urls: [base + '/'] }); await until(() => all().length > 1 && all().every(w => w.Tabs?.active)); return [before, Hub.wins().length, all().length]"""); ok("agents don't see private windows", r == [1, 1, 2], r)
    r = d.js("""const wins = () => [...Services.wm.getEnumerator(null)].filter(w => /toolbox-window/.test(w.location.href)).length; Tabs.active.linkedBrowser.focus(); click(60, 220, { type: 'contextmenu', button: 2 }); const m = $('contentAreaContextMenu'); await until(() => m.state === 'open'); m.activateItem([...m.querySelectorAll('menuitem')].find(x => x.label === 'Inspect'))
const T = await until(() => Dev.all.getToolboxForTab(Tabs.active), 9000); if (!T) return 'no toolbox'; const seen = await until(() => T.getCurrentPanel()?.selection?.nodeFront?.displayName === 'button', 9000), n = wins(); return [!!seen, n]""", 30); ok("Inspect opens the developer tools of the page, at the thing clicked", r == [True, 1], r)
    if len(sys.argv) > 1: time.sleep(1.5); d.shot(sys.argv[1])
    r = d.js("""const T = Dev.all.getToolboxForTab(Tabs.active), p = await T.selectTool('webconsole'); await p.hud.ui.wrapper.dispatchEvaluateExpression('6*7'); return !!await until(() => /42/.test(p.hud.ui.outputNode.textContent), 6000)""", 20); ok("their console answers", r is True, r)
    r = d.js("""await Dev.toggle(); await until(() => !Dev.all.getToolboxForTab(Tabs.active)); await sleep(400); return [...Services.wm.getEnumerator(null)].filter(w => /toolbox-window/.test(w.location.href)).length"""); ok("and they close again", r == 0, r)
    for l in dict.fromkeys(l for l in d.errors() if "getMIMEType" not in l): print("  said:", l[:260])
finally: d.close(keep=True)
sys.exit(bad)

import re, base64, hmac, struct
from common import *
FORM = """<body style='margin:0;font:16px sans-serif'><style>input,button{position:absolute;left:40px;width:300px;height:40px;box-sizing:border-box}#u{top:40px}#p{top:120px}#b{top:200px}</style>"""
WATCH = "<script>addEventListener('change',()=>fetch('/state',{method:'POST',body:JSON.stringify([...document.querySelectorAll('input')].map(e=>e.value))}));console.log('hello from the page')</script>"
LOGIN = FORM + "<title>Sign in</title><form method=post action=/in><input id=u name=user autocomplete=username><input id=p type=password name=pass><button id=b>Sign in</button></form>" + WATCH
# like React: its own value property on the element, and only events that bring a new value count
REACT = FORM + """<title>React</title><input id=u name=login><input id=p type=password><button id=b type=button onclick="fetch('/state',{method:'POST',body:JSON.stringify([seen.u,seen.p,'button'])})">Log in</button><script>
const seen={};for(const e of document.querySelectorAll('input')){let t='';const d=Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,'value');
Object.defineProperty(e,'value',{get(){return d.get.call(this)},set(v){t=v;d.set.call(this,v)},configurable:true});e.addEventListener('input',()=>{const v=d.get.call(e);if(v!==t){t=v;seen[e.id]=v}})}</script>"""
P = {"/login": LOGIN, "/in": "<title>In</title><h1>Welcome</h1>", "/react": REACT, "/state": "",
     "/join": FORM + "<title>Join</title><form method=post action=/in><input id=u name=email type=email><input id=p type=password autocomplete=new-password maxlength=16><button id=b>Join</button></form>" + WATCH,
     "/passkey": FORM + "<title>Passkey</title><form method=post action=/in><input id=u name=username autocomplete=webauthn><input id=p type=password autocomplete=new-password></form>" + WATCH,
     # the words in the empty field lie over it, and the page moves the focus by itself, as Facebook does
     "/over": FORM + "<title>Over</title><form method=post action=/in><input id=u name=email autocomplete=username><input id=p type=password name=pass><span style='position:absolute;left:41px;top:41px;width:298px;height:38px;background:#fff' onclick='u.focus();this.remove()'>Email</span></form>" + WATCH,
     "/code": FORM + "<title>Code</title><form method=post action=/in><input id=u autocomplete=one-time-code></form>" + WATCH,
     "/self": LOGIN + "<script>setTimeout(()=>{u.focus();u.click();u.dispatchEvent(new KeyboardEvent('keydown',{key:'ArrowDown',bubbles:true}));p.value='x';document.forms[0].requestSubmit&&0},600)</script>",
     # asks for the name first, in Czech, and for the password on the next step
     "/prihlaseni": FORM + "<title>Step</title><form onsubmit='return next()'><input id=u name=email></form>" + WATCH + "<script>function next(){fetch('/state',{method:'POST',body:JSON.stringify(['step',u.value])});document.forms[0].innerHTML='<input id=p type=password>';p.focus();return false}</script>",
     # every field is a part of its own
     "/parts": FORM + "<title>Parts</title><x-field kind=text top=40></x-field><x-field kind=password top=120></x-field><script>customElements.define('x-field',class extends HTMLElement{connectedCallback(){this.attachShadow({mode:'open'}).innerHTML=`<input name=${this.getAttribute('kind')} type=${this.getAttribute('kind')} style='position:absolute;left:40px;width:300px;height:40px;box-sizing:border-box;top:${this.getAttribute('top')}px'>`}});addEventListener('input',()=>fetch('/state',{method:'POST',body:JSON.stringify([...document.querySelectorAll('x-field')].map(e=>e.shadowRoot.firstChild.value))}))</script>",
     "/framed": f"<body style='margin:0'><iframe src=/login style='border:0;width:600px;height:400px'></iframe>"}
s = Site(P); base = f"http://localhost:{s.port}"; host = f"localhost:{s.port}"
bin = HOLD / "fakes"; shutil.rmtree(bin, ignore_errors=True); bin.mkdir(parents=True)
def script(name, text): (bin / name).write_text("#!/bin/sh\n" + text); (bin / name).chmod(0o755)
script("secret-tool", 'echo "$@" >> "$RIG/tool.log"; [ -e "$RIG/no-keyring" ] && exit 1; [ "$1" = store ] && [ -e "$RIG/slow" ] && sleep 1.5; exec /usr/bin/secret-tool "$@"\n')
script("dcli", f'''echo "$@" >> "$RIG/dcli.log"; sleep 1.2   # as slow as the real one
case "$*" in
status) cat "$RIG/dcli-status" ;;
"password -o json") cat {bin}/all.json ;;
"password -o json id={{D-1}}"|"password -o json id={{D-3}}"|"password -o json id={{D-4}}"|"password -o json id={{D-5}}") cat {bin}/all.json ;;
"password -f otp -o console id={{D-1}}") echo 246810 ;;
*) exit 1 ;;
esac
''')
(bin / "all.json").write_text(json.dumps([{"id": "{D-1}", "title": "Local", "url": base, "login": "dash", "password": 'Dash"\\pw-9', "otpSecret": "GEZD GNBV GY3T QOJQ", "subdomainOnly": "false"}, {"id": "{D-3}", "title": "Mail", "url": f"http://mail.near.localhost:{s.port}", "login": "me@x.cz", "password": "Mail-pw-9", "subdomainOnly": "false"}, {"id": "{D-4}", "title": "Wide", "url": "http://wide.localhost", "login": "wide", "password": "Wide-pw-9", "subdomainOnly": "false"}, {"id": "{D-5}", "title": "Part", "url": "http://mail.parts.localhost", "login": "part", "password": "Part-pw-9", "subdomainOnly": "false"}, {"id": "{D-2}", "title": "Else", "url": "https://example.org", "email": "a@b.c", "password": "Else-pw-9"}]) + "\n")
def new(n, **more):
    r = Rig(n, keyring=True, path=str(bin), settings={"welcomed": True, **more}); (r.dir / "dcli-status").write_text("Logged in: No\n"); return r
def signed_in(r): (r.dir / "dcli-status").write_text("Logged in: Yes\nLogin: x@example.com\nLocked: No\n")
def kept(r, user, at=None): return subprocess.run(["/usr/bin/secret-tool", "lookup", "application", "traevl", "kind", "login", "host", at or host, "user", user], env=r.env, capture_output=True, text=True).stdout
def drafts(r): return re.findall(r"attribute.user = (.*not saved yet.*)", (lambda p: p.stdout + p.stderr)(subprocess.run(["/usr/bin/secret-tool", "search", "--all", "application", "traevl", "kind", "login"], env=r.env, capture_output=True, text=True)))
def states(): return [json.loads(x[4]) for x in s.seen if x[2] == "/state"]
def posts(): return [urllib.parse.unquote_plus(x[4].decode()) for x in s.seen if x[2] == "/in" and x[0] == "POST"]
ONE = "password -o json id={D-1}"
def calls(r): log = r.dir / "dcli.log"; return log.read_text().splitlines() if log.exists() else []
def one_time(back=0): sum = hmac.digest(base64.b32decode("GEZDGNBVGY3TQOJQ"), struct.pack(">Q", int(time.time()) // 30 - back), "sha1"); at = sum[19] & 15; return f"{(int.from_bytes(sum[at:at + 4]) & 0x7fffffff) % 10**6:06}"
def tone(r, x, y): return tuple(r.x.screen().root.get_image(x, y, 1, 1, X.ZPixmap, 0xffffffff).data[:3])
def everywhere(r, word): return [str(p.relative_to(r.dir)) for p in r.dir.rglob("*") if p.is_file() and not p.is_socket() and word.encode() in p.read_bytes()]
U, PW, B, WHITE = (430, 112), (430, 192), (430, 272), (255, 255, 255)
ROW = (400, 160); SAVE = (1235, 78)    # the first login under the user name; the button in the bar
def sign_in(r, user, password): r.click(*U); r.key("ctrl+a"); r.type(user); r.click(*PW); r.key("ctrl+a"); r.type(password, True); time.sleep(0.9)
r = new(20)
try:
    r.start(base + "/login"); time.sleep(0.5); sign_in(r, "me", "Secret-1"); r.shot("1-bar"); ok("the form was sent", posts() == ["user=me&pass=Secret-1"], posts())
    ok("nothing is saved before the answer", kept(r, "me") == ""); r.click(*SAVE); time.sleep(0.8); r.shot("2-saved"); ok("saved in the keyring", kept(r, "me") == "Secret-1", kept(r, "me"))
    addr(r, base + "/login"); before = states(); r.shot("3-key"); time.sleep(0.5); ok("nothing is filled in by itself", states() == before, states())
    r.click(*U); time.sleep(0.6); r.shot("4-filled"); ok("a click on the field fills in both", len(states()) > len(before) and states()[-1] == ["me", "Secret-1"] and tone(r, *ROW) == WHITE, states())
    r.click(*U); time.sleep(0.4); r.shot("5-list"); ok("the next one shows the list", tone(r, *ROW) != WHITE); r.key("esc")
    r.click(*B); time.sleep(0.9); r.shot("6-same"); ok("the same password isn't offered again", posts()[-1] == "user=me&pass=Secret-1" and tone(r, 1000, 200) == WHITE and tone(r, 1000, 78) == WHITE, tone(r, 1000, 78))
    addr(r, base + "/react"); r.click(*U); time.sleep(0.8); r.key("ctrl+a"); r.type("x"); r.click(*U); time.sleep(0.4); r.key("down"); r.shot("7-down"); r.key("enter"); time.sleep(0.6); r.click(*B); time.sleep(0.6); r.shot("7-react"); ok("Down and Enter fill in, and frameworks notice", states()[-1] == ["me", "Secret-1", "button"], states()[-1])
    addr(r, base + "/login"); sign_in(r, "me", "Secret-2"); r.shot("8-update"); r.click(*SAVE); time.sleep(0.8); ok("a changed password is updated", kept(r, "me") == "Secret-2", kept(r, "me"))
    addr(r, base + "/login"); r.click(*U); time.sleep(0.8); r.click(*U); time.sleep(0.4); r.key("esc"); r.shot("9-escape"); ok("Escape closes the list", tone(r, *ROW) == WHITE); n = len(posts()); r.key("down"); r.key("esc"); r.key("enter"); time.sleep(0.6); ok("without a choice Enter still sends the form", len(posts()) == n + 1)
    addr(r, base + "/self"); before = states(); time.sleep(0.6); r.shot("9-self"); ok("a page can't open the list or have itself filled in", tone(r, *ROW) == WHITE and states() == before, tone(r, *ROW))
    addr(r, base + "/passkey"); r.click(*U); time.sleep(0.6); r.shot("9-passkey"); ok("a sign-in form that calls its password a new one is filled in", states()[-1] == ["me", "Secret-2"], states()[-1])
    addr(r, base + "/framed"); r.click(*U); time.sleep(0.5); r.shot("10-frame"); ok("no list in frames", tone(r, *ROW) == WHITE)
    addr(r, f"http://other.localhost:{s.port}/login"); r.click(*U); time.sleep(0.5); r.shot("11-other"); ok("no list on another host", tone(r, *ROW) == WHITE)
    sign_in(r, "me", "Secret-3"); r.shot("12-never"); r.click(1050, 78); time.sleep(0.8); ok("Never here is remembered", r.saved().get("neverSave") == f"other.localhost:{s.port}", r.saved())
    addr(r, f"http://other.localhost:{s.port}/login"); sign_in(r, "me", "Secret-4"); r.shot("13-silent"); ok("and asks no more", tone(r, 1000, 78) == WHITE)
    addr(r, base + "/join"); r.click(*U); r.type("new@x.cz"); r.click(*PW); time.sleep(0.5); r.shot("14-strong"); r.click(400, 240); time.sleep(0.7); r.shot("15-strong"); strong = states()[-1][1]; ok("a strong password is filled in", len(strong) == 16 and states()[-1][0] == "new@x.cz", states()[-1]); time.sleep(0.6); ok("and is in the keyring before anybody answers", len(drafts(r)) == 1 and kept(r, drafts(r)[0]) == strong, drafts(r))
    r.click(*SAVE); time.sleep(0.8); ok("and saved", kept(r, "new@x.cz") == strong and not drafts(r))
    # a second one for the same account, because the site didn't want the first
    addr(r, base + "/join"); r.click(*U); r.type("two@x.cz"); r.click(*PW); time.sleep(0.5); r.click(400, 240); time.sleep(0.9); first = states()[-1][1]; waits = len(drafts(r)); r.click(700, 600); r.click(430, 244); time.sleep(0.5); r.shot("15-twice"); r.click(400, 292); time.sleep(0.9); second = states()[-1][1]
    r.shot("15-second"); r.click(*SAVE); time.sleep(1); r.shot("15-saved"); ok("the last password made for an account is the one that is saved", first != second and waits == 1 and kept(r, "two@x.cz") == second, (first, second, waits, kept(r, "two@x.cz"))); ok("one answer is enough, and nothing stays behind", not drafts(r) and tone(r, 1000, 78) == WHITE, (drafts(r), tone(r, 1000, 78)))
    # the site refuses one of its signs, so it is changed by hand
    addr(r, base + "/join"); r.click(*U); r.type("three@x.cz"); r.click(*PW); time.sleep(0.5); r.click(400, 240); time.sleep(0.9); r.click(430, 244); r.shot("15-list"); r.key("esc", 0.2); r.key("end"); r.key("backspace"); r.type("Z", True); time.sleep(1); used = states()[-1][1]; r.shot("15-edited")
    r.click(*SAVE); time.sleep(0.8); ok("a password that was changed by hand is asked about first", used.endswith("Z") and kept(r, "three@x.cz") == used, (used, kept(r, "three@x.cz"))); r.shot("15-unused"); r.click(1155, 78); time.sleep(0.8); ok("and the unused one can go", not drafts(r) and kept(r, "three@x.cz") == used, drafts(r))
    # two for the same account, and the first is the one that the site has taken
    addr(r, base + "/join"); r.click(*U); r.type("four@x.cz"); r.click(*PW); time.sleep(0.5); r.click(400, 240); time.sleep(0.9); first = states()[-1][1]; r.click(700, 600); r.click(430, 244); time.sleep(0.5); r.click(400, 292); time.sleep(0.9); second = states()[-1][1]; both = len(drafts(r)); r.shot("15-two")
    r.click(1130, 78); time.sleep(0.9); r.shot("15-thrown"); left = [kept(r, d) for d in drafts(r)]; ok("throwing away the second keeps the first", first != second and both == 2 and left == [first], (first, second, both, left)); r.click(*SAVE); time.sleep(0.9); ok("which can still be saved", kept(r, "four@x.cz") == first and not drafts(r), (kept(r, "four@x.cz"), drafts(r)))
    # a question about one account outlives signing in with another
    addr(r, base + "/login"); sign_in(r, "alice", "Alice-1"); r.shot("15-alice"); addr(r, base + "/login"); sign_in(r, "new@x.cz", strong); r.shot("15-bob"); r.click(*SAVE); time.sleep(0.9); ok("a question about one account outlives another one", kept(r, "alice") == "Alice-1" and kept(r, "new@x.cz") == strong, (kept(r, "alice"), kept(r, "new@x.cz") == strong))
    addr(r, base + "/login"); sign_in(r, "carol", strong); addr(r, base + "/login"); sign_in(r, "new@x.cz", strong); r.shot("15-same"); r.click(*SAVE); time.sleep(0.9); ok("even when both have the same password", kept(r, "carol") == strong, kept(r, "carol") == strong)
    for user in ("two@x.cz", "three@x.cz", "four@x.cz", "alice", "carol"): subprocess.run(["/usr/bin/secret-tool", "clear", "application", "traevl", "kind", "login", "host", host, "user", user], env=r.env)
    r.key("ctrl+q"); r.browser.wait(8); r.start(base + "/login")
    r.key("ctrl+comma"); time.sleep(0.5); r.type("saved pass"); time.sleep(0.6); r.shot("16-settings")
    r.click(1235, 285, pause=0.7); r.click(880, 755); time.sleep(0.8); ok("a login can be removed", kept(r, "me") == "" and kept(r, "new@x.cz") == strong)
    listed = bin / "list.csv"; listed.write_text(f'name,url,username,password,note\nA,{base}/,new@x.cz,Older-1,\nB,https://b.example/x,you,"Quo""te,1",\n')
    r.click(1217, 236); time.sleep(1.5); r.type("/"); time.sleep(0.4); r.type(str(listed)[1:], True); time.sleep(1.2); r.key("enter"); time.sleep(1.5); r.shot("16-imported"); ok("a CSV file is imported, but not over newer passwords", kept(r, "you", "b.example") == 'Quo"te,1' and kept(r, "new@x.cz") == strong)
    # quitting in the middle of an import asks, and all of it arrives
    (r.dir / "slow").touch(); listed.write_text("name,url,username,password,note\n" + "".join(f"C{i},https://c{i}.example/,you,Long-{i},\n" for i in range(4)))
    r.click(1217, 236); time.sleep(1.5); r.type("/"); time.sleep(0.4); r.type(str(listed)[1:], True); time.sleep(1.2); r.key("enter"); time.sleep(0.6); r.key("esc"); r.key("ctrl+q", 1.2); r.shot("16-quits"); asked = r.browser.poll() is None; time.sleep(6); r.shot("16-all"); r.click(1100, 700); r.key("ctrl+q"); asked = asked and r.wait(lambda: r.browser.poll() is not None, 6) and r.browser.returncode == 0; ok("an import isn't cut off by quitting", asked and [kept(r, "you", f"c{i}.example") for i in range(4)] == [f"Long-{i}" for i in range(4)], (asked, r.browser.poll()))
    (r.dir / "slow").unlink(); r.start(base + "/login")
    left = [w for w in ("Secret-1", "Secret-2", "Secret-3", strong) if everywhere(r, w)]; ok("no password in files, arguments or messages", not left and "store" in (r.dir / "tool.log").read_text(), [everywhere(r, w) for w in left])
    r.key("esc"); (r.dir / "no-keyring").touch(); addr(r, f"http://third.localhost:{s.port}/login"); sign_in(r, "me", "Secret-5"); r.shot("17-refused"); r.click(*SAVE); time.sleep(0.6); r.shot("18-refused"); text = said(r); ok("a refusal of the keyring is told", "refused" in text, text)
    done(r)
finally: r.stop()

results.clear(); r = new(21); signed_in(r)   # the first desktop has ended
r.env["QTWEBENGINE_CHROMIUM_FLAGS"] = f'--host-resolver-rules="MAP *.localhost:80 127.0.0.1:{s.port}"'     # logins never spread between addresses with a port
try:
    r.start(base + "/login"); r.click(*U); time.sleep(0.3); r.shot("0-asking"); ok("while Dashlane is asked, the list says so", tone(r, *ROW) != WHITE and calls(r)[-1:] != [ONE], calls(r))
    r.wait(lambda: calls(r)[-1:] == [ONE], 8); r.type("own"); time.sleep(1.8); r.click(*PW); r.shot("1-typed"); ok("an answer that comes late leaves alone what was typed", states()[-1:] == [["own", ""]], states()[-1:])
    r.key("esc"); addr(r, base + "/login"); before = states(); r.click(*U, pause=0.3); r.shot("2-filled")
    ok("a Dashlane login is filled in at once", states()[len(before):][-1:] == [["dash", 'Dash"\\pw-9']], states())
    ok("dcli is asked once, then for one login", calls(r) == ["status", "password -o json", ONE], calls(r))
    sign_in(r, "dash", "Other-pw"); r.shot("3-silent"); ok("what Dashlane has isn't offered", posts()[-1] == "user=dash&pass=Other-pw" and tone(r, 1000, 78) == WHITE)
    addr(r, base + "/code"); r.key("ctrl+shift+l"); time.sleep(0.5); r.shot("4-key-list"); r.key("esc"); r.click(*U); time.sleep(0.5); r.shot("5-code"); r.click(*ROW, pause=0.3); r.shot("6-code"); ok("a one-time code is filled in at once", states()[-1] in ([one_time()], [one_time(1)]), states()[-1])
    addr(r, base + "/prihlaseni"); r.click(*U); time.sleep(0.4); r.shot("6-name"); r.key("enter"); time.sleep(0.5); r.shot("6-step"); ok("the password follows on the next step", states()[-2:] == [["step", "dash"], ['Dash"\\pw-9']], states()[-2:])
    addr(r, base + "/parts"); r.click(*U); time.sleep(0.4); r.shot("6-parts"); ok("fields that are parts of their own are filled in", states()[-1] == ["dash", 'Dash"\\pw-9'], states()[-1])
    ok("without asking dcli again", calls(r) == ["status", "password -o json", ONE], calls(r))
    addr(r, base + "/over"); r.click(*U); time.sleep(0.6); r.shot("6-over"); ok("a click on what lies over the field counts", states()[-1] == ["dash", 'Dash"\\pw-9'], states()[-1])
    addr(r, "http://identity.wide.localhost/login"); time.sleep(1.5); r.click(*U); time.sleep(0.6); r.shot("6-wide"); ok("a login for the whole site is filled in on its parts", states()[-1] == ["wide", "Wide-pw-9"], states()[-1])
    addr(r, "http://shop.parts.localhost/login"); time.sleep(1.5); n = len(states()); r.click(*U); time.sleep(0.6); r.shot("6-sibling"); ok("one for another part only shows in the list", len(states()) == n and tone(r, *ROW) != WHITE, states()[n:]); r.key("esc")
    addr(r, base + "/login"); r.key("ctrl+shift+l"); time.sleep(0.6); r.shot("7-keys"); r.key("enter"); time.sleep(0.8); r.shot("8-keys"); ok("the shortcut and Enter fill in", states()[-1] == ["dash", 'Dash"\\pw-9'], states()[-1])
    addr(r, f"http://shop.near.localhost:{s.port}/join"); r.click(*U); r.type("me@x.cz"); r.click(*PW); time.sleep(0.5); r.click(400, 240); time.sleep(0.7); r.shot("8-made"); made = states()[-1][1]; r.click(*SAVE); time.sleep(0.8); ok("a password made here is offered although Dashlane knows the name from a sibling", len(made) == 16 and kept(r, "me@x.cz", f"shop.near.localhost:{s.port}") == made, made)
    r.key("ctrl+comma"); time.sleep(0.5); r.type("dashlane"); time.sleep(0.6); r.shot("9-settings")
    r.key("esc"); r.click(1100, 700); left = everywhere(r, "pw-9"); ok("no Dashlane password in files or arguments", not left, left)
    r.key("ctrl+q"); ok("nothing holds up the end", r.wait(lambda: r.browser.poll() is not None, 6) and r.browser.returncode == 0, r.browser.poll()); (r.dir / "dcli-status").write_text("Logged in: Yes\nLocked: Yes\n"); r.start("--private", base + "/login"); time.sleep(0.6); sign_in(r, "me", "Secret-6"); r.shot("10-private"); ok("a private window never offers to save", posts()[-1].endswith("Secret-6") and tone(r, 1000, 78) == WHITE)
    r.wait(lambda: calls(r)[-1] == "status", 5); time.sleep(1.5); addr(r, base + "/login"); r.click(*U); time.sleep(0.4); r.shot("11-locked"); ok("a locked Dashlane says so and isn't asked for logins", tone(r, *ROW) != WHITE and calls(r)[-1] == "status", calls(r)[-1])
    done(r)
finally: r.stop()

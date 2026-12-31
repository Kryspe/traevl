"""A hidden desktop with the test window, its own empty profile and a small web server. Used by the test scripts here."""
import http.server, json, os, pathlib, shutil, signal, subprocess, sys, tempfile, threading, time
signal.signal(signal.SIGTERM, lambda *a: sys.exit(1)) # a time limit ends the script: what it started has to end too
ROOT = pathlib.Path(__file__).resolve().parents[1]
# For probes: keys and clicks as from a person, and waiting until something is so.
HELP = """const EU = { window, parent: window }; Services.scriptloader.loadSubScript("chrome://remote/content/external/EventUtils.js", EU)
const sleep = ms => new Promise(r => setTimeout(r, ms)), until = async (f, ms = 6000) => { const t = Date.now(); for (;;) { let r; try { r = await f() } catch {} if (r || Date.now() - t > ms) return r; await sleep(40) } }
const key = (k, o = {}) => EU.synthesizeKey(k, o, window), type = s => { for (const c of s) key(c) }
const click = (x, y, o = {}) => { const r = Tabs.active.linkedBrowser.getBoundingClientRect(); EU.synthesizeMouseAtPoint(r.left + x, r.top + y, o, window) }
const press = e => { e.scrollIntoView?.(); const r = e.getBoundingClientRect(); EU.synthesizeMouseAtPoint(r.left + r.width / 2, r.top + r.height / 2, {}, window) }
const $ = id => document.getElementById(id), $$ = s => [...document.querySelectorAll(s)], button = (where, text) => $$(where + " button").find(b => b.textContent.includes(text)), title = () => Tabs.active.linkedBrowser.contentTitle
const base = Services.env.get("TRAEVL_REPORT").replace("/report", ""), show = async path => { Tabs.go(path.includes(":") ? path : base + path); await sleep(150); await until(() => !Tabs.active.busy && Tabs.active.url !== "about:blank"); await sleep(120) }
const results = {}, step1 = async (name, f) => { try { results[name] = await f() } catch (e) { results[name] = String(e) + " " + (e.stack ?? "").split("\\n")[0] } dump("PROBE " + name + " = " + JSON.stringify(results[name] ?? null) + "\\n") }
"""
def ring(home):
    """A pretended keyring: every password in a file of its own, named after its attributes. Never the real one."""
    (home / "bin").mkdir(); (home / "ring").mkdir(); os.environ["PATH"] = f"{home / 'bin'}:{os.environ['PATH']}"
    (home / "bin/secret-tool").write_text(f'''#!/usr/bin/env python3
import sys, os, json, pathlib
ring = pathlib.Path({str(home / "ring")!r}); a = sys.argv[1:]; open({str(home / "calls.txt")!r}, "a").write(json.dumps(a) + "\\n")
if (ring.parent / "gone").exists(): sys.exit(1)
verb = a[0]; rest = a[a.index("--") + 1:]; d = dict(zip(rest[::2], rest[1::2])); name = ring / json.dumps(sorted(d.items())).replace("/", "_")
if verb == "store": name.write_text(sys.stdin.read())
elif verb == "lookup":
    if not name.exists(): sys.exit(1)
    sys.stdout.write(name.read_text())
elif verb == "clear": name.unlink(missing_ok=True)
elif verb == "search":
    for f in ring.iterdir():
        at = dict(json.loads(f.name))
        if all(at.get(k) == v for k, v in d.items()):
            print("secret = " + f.read_text())
            for k, v in at.items(): print(f"attribute.{{k}} = {{v}}", file=sys.stderr)
'''); (home / "bin/secret-tool").chmod(0o755)
# Lets a script steer the window: Desk.js("return Tabs.all.length") runs there and gives the answer back.
STEER = HELP + """const AF = Object.getPrototypeOf(async () => {}).constructor, box = new Cu.Sandbox(window, { sandboxPrototype: window, wantComponents: true }); Object.assign(box, { sleep, until, key, type, click, press, $, $$, button, title, base, show })
for (;;) { let r; try { r = await (await fetch(base + "/steer")).json() } catch { await sleep(50); continue } if (!r.code) { await sleep(30); continue } if (r.code === "end") return "end"
    let a; try { a = { v: await Cu.evalInSandbox("(async () => {" + r.code + "\\n})()", box) ?? null } } catch (e) { a = { error: String(e) + " " + (e.stack ?? "").split("\\n")[0] } } await fetch(base + "/said?" + r.n, { method: "POST", body: JSON.stringify(a) }) }
"""
class Desk:
    def __init__(self, pages, xpis=(), probe="", prefs=None, keep=None, firefox=False, host="news.test", line=("-no-remote",)):
        self.todo, self.told, self.n = [], {}, 0; self.seen, self.d = [], pathlib.Path(keep or tempfile.mkdtemp(prefix="traevl-gecko-")); me = self
        if not (self.d / "bin").exists(): ring(self.d)
        for x in ("run", "profile"): (self.d / x).mkdir(exist_ok=True); (self.d / x).chmod(0o700)
        class H(http.server.BaseHTTPRequestHandler):
            def do_GET(self):
                if self.path == "/steer":
                    try: b = json.dumps(me.todo.pop(0))
                    except IndexError: b = "{}"
                    self.send_response(200); self.end_headers(); self.wfile.write(b.encode()); return
                me.seen.append((self.headers.get("Host", "").split(":")[0], self.path)); body = pages.get(self.path.split("?")[0])
                if callable(body): code, head, body = body(self); self.send_response(code); [self.send_header(k, v) for k, v in head.items()]; self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body); return
                self.send_response(200 if body is not None else 204); self.send_header("Content-Type", "text/javascript" if self.path.split("?")[0].endswith(".js") else "text/html; charset=utf-8"); self.end_headers()
                if body is not None: self.wfile.write(body.encode())
            def do_POST(self):
                n = int(self.headers.get("Content-Length", 0))
                if self.path.startswith("/said?"): me.told[int(self.path[6:])] = json.loads(self.rfile.read(n)); self.send_response(204); self.end_headers(); return
                me.seen.append(("post", self.path, self.rfile.read(n).decode())); self.send_response(204); self.end_headers()
            def log_message(self, *a): pass
        self.srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H); self.port = self.srv.server_address[1]; threading.Thread(target=self.srv.serve_forever, daemon=True).start()
        # Nothing leaves the laptop: every name but localhost and *.test goes to a closed port.
        p = {"network.proxy.type": 1, "network.proxy.http": "127.0.0.1", "network.proxy.http_port": 9, "network.proxy.ssl": "127.0.0.1", "network.proxy.ssl_port": 9, "network.proxy.no_proxies_on": "localhost,.test,.taboola.com,.doubleclick.net", "network.dns.localDomains": "news.test,cdn.taboola.com,securepubads.g.doubleclick.net",
             "toolkit.telemetry.enabled": False, "datareporting.policy.dataSubmissionEnabled": False, "app.normandy.enabled": False, "network.captive-portal-service.enabled": False, "network.connectivity-service.enabled": False, "extensions.update.enabled": False, **(prefs or {})}
        # the pages of the tests are plain http and their names are known only here
        if "traevl.settings" in p or not (self.d / "profile/prefs.js").exists(): p["traevl.settings"] = json.dumps({"https": False, "secureDns": False, **json.loads(p.get("traevl.settings", "{}"))})
        if firefox: p.update({"browser.dom.window.dump.enabled": True, "devtools.console.stdout.chrome": True, "marionette.port": 0, "browser.aboutwelcome.enabled": False, "termsofuse.bypassNotification": True, "browser.shell.checkDefaultBrowser": False, "browser.startup.homepage_override.mstone": "ignore"})
        (self.d / "profile/user.js").write_text("".join(f"user_pref({json.dumps(k)}, {json.dumps(v)});\n" for k, v in p.items()))
        env = {k: v for k, v in os.environ.items() if k not in ("WAYLAND_DISPLAY", "DISPLAY", "DBUS_SESSION_BUS_ADDRESS", "NIRI_SOCKET")}
        env.update(HOME=str(self.d), XDG_RUNTIME_DIR=str(self.d / "run"), XDG_CONFIG_HOME=str(self.d / "config"), XDG_CACHE_HOME=str(self.d / "cache"), XDG_DATA_HOME=str(self.d / "data"), MOZ_ENABLE_WAYLAND="1", MOZ_CRASHREPORTER_DISABLE="1",
                   TRAEVL_XPI=":".join(map(str, xpis)), TRAEVL_PROBE=probe, TRAEVL_URL=f"http://{host}:{self.port}/", TRAEVL_REPORT=f"http://localhost:{self.port}/report")
        self.env = env; self.log = self.d / "log.txt"
        self.p = subprocess.Popen(["dbus-run-session", "--", "gamescope", "--backend", "headless", "--expose-wayland", "-W", "1400", "-H", "900", *(["-r", os.environ["DESK_HZ"], "-o", os.environ["DESK_HZ"]] if "DESK_HZ" in os.environ else []), "--", "sh", "-c", 'WAYLAND_DISPLAY="$GAMESCOPE_WAYLAND_DISPLAY" exec "$@"', "x",
            *(["/usr/lib/firefox/firefox", "--marionette"] if firefox else [str(ROOT / "bin/traevl-gecko")]), *line[:1], "-profile", str(self.d / "profile"), *line[1:], *([env["TRAEVL_URL"]] if firefox else [])], env=env, stdout=open(self.log, "a"), stderr=subprocess.STDOUT, start_new_session=True)
        if firefox: self.install(xpis)
    def install(self, xpis):
        """Real Firefox takes an unsigned test extension only through its remote control for tests (Marionette)."""
        import socket
        at = self.d / "profile/MarionetteActivePort"; self.wait(lambda: at.exists() and at.read_text().strip(), 25); s = socket.create_connection(("127.0.0.1", int(at.read_text())), 20)
        def read():
            n = b""
            while not n.endswith(b":"): n += s.recv(1)
            n, b = int(n[:-1]), b""
            while len(b) < n: b += s.recv(n - len(b))
            return json.loads(b)
        read()
        for i, (name, arg) in enumerate([("WebDriver:NewSession", {})] + [("Addon:Install", {"path": str(x), "temporary": True}) for x in xpis], 1):
            m = json.dumps([0, i, name, arg]).encode(); s.sendall(str(len(m)).encode() + b":" + m); r = read()
            if r[2]: raise RuntimeError(r[2])
        self.remote = s
    def wait(self, what, secs=20):
        end = time.time() + secs
        while time.time() < end:
            if (r := what()): return r
            time.sleep(0.1)
        return what()
    def js(self, code, secs=15):
        self.n += 1; n = self.n; self.todo.append({"n": n, "code": code}); a = self.wait(lambda: self.told.get(n), secs)
        return {"error": "no answer in time"} if a is None else a["v"] if "v" in a else a
    def judge(self, fine, count, quiet=15):
        """Reads the answers as they come, says which are wrong, and stops when nothing has come for a while."""
        got, last = {}, time.time()
        while time.time() - last < quiet and not any(s[0] == "post" for s in self.seen):
            n = len(got)
            for l in self.said():
                name, _, v = l[6:].partition(" = ")
                if _: got[name] = json.loads(v)
            if len(got) > n: last = time.time()
            time.sleep(0.2)
        for l in self.said():
            name, _, v = l[6:].partition(" = ")
            if _: got[name] = json.loads(v)
        bad = 0
        for k, v in got.items():
            try: ok = fine(k, v)
            except Exception: ok = False
            bad += not ok; print("ok   " if ok else "WRONG", k, "" if ok else v)
        if len(got) < count: bad += 1; print("WRONG only", len(got), "of", count, "answers", [s[2][:400] for s in self.seen if s[0] == "post" and "error" in s[2][:12]])
        for l in dict.fromkeys(self.errors()): print("  said:", l[:300])
        return bad
    def said(self): return [l for l in self.log.read_text(errors="replace").splitlines() if l.startswith("PROBE ")]
    def errors(self): return [l for l in self.log.read_text(errors="replace").splitlines() if "JavaScript error" in l or "console.error" in l]
    def shot(self, to):
        subprocess.run(["gamescopectl", "screenshot", str(to)], env={**self.env, "GAMESCOPE_WAYLAND_DISPLAY": "gamescope-0", "WAYLAND_DISPLAY": "gamescope-0"}, timeout=10, capture_output=True); time.sleep(1.2)
    def close(self, keep=False):
        try: os.killpg(self.p.pid, signal.SIGTERM); self.p.wait(8)
        except ProcessLookupError: pass # it has closed by itself
        except Exception: os.killpg(self.p.pid, signal.SIGKILL)
        self.srv.shutdown()
        subprocess.run(["fusermount3", "-uzq", str(self.d / "run/gvfs")], stderr=subprocess.DEVNULL) # the desktop's file service leaves its mount behind
        if not keep: shutil.rmtree(self.d, ignore_errors=True)

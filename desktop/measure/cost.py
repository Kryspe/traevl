"""What a page costs: processor, graphics chip and memory of a browser over some seconds, on a hidden 240 Hz desktop with the real graphics card.
cost.py BROWSER PAGE SECONDS ['{"pace":"60"}']    BROWSER: traevl, firefox, gecko (our tiny window on Firefox's engine), chromium. PAGE: still, moves, scroll, feed, video:vp9.webm, speed (Speedometer, its folder in SPEED), sites (six real websites, memory only). Also librewolf, and zen from the folder in ZEN."""
import http.server, json, os, pathlib, shutil, signal, subprocess, sys, tempfile, threading, time
who, page, secs, settings = sys.argv[1], sys.argv[2], float(sys.argv[3]), json.loads((sys.argv[4:] or ["{}"])[0]); name = who + "-" + page.split(":")[0] + ("-" + settings["pace"] if "pace" in settings else "")
here = pathlib.Path(__file__).resolve().parent / 'clips'
d = pathlib.Path(tempfile.gettempdir()) / f'traevl-cost-{os.getuid()}' / name; shutil.rmtree(d, ignore_errors=True)
B = os.path.expanduser("~/Projects/browser/target/release/traevl")
TEXT = "<p style='font:16px sans-serif'>" + "Voda je nejrozšířenější látka na povrchu Země. " * 40
CARD = "<article><img src=/pic/%d><h3>Příspěvek %d</h3><p>" + "Voda je nejrozšířenější látka na povrchu Země. " * 4 + "</p></article>"
FEED = "<title>f</title><style>body{margin:0;background:#111;color:#eee;font:16px sans-serif}article{width:620px;margin:16px auto;padding:12px;background:#1c1c1c;border-radius:12px;box-shadow:0 2px 12px #000}img{width:100%;height:420px;object-fit:cover;border-radius:8px}header{position:fixed;top:0;left:0;right:0;height:56px;background:#1119;backdrop-filter:blur(12px)}</style><header></header>" + "".join(CARD % (i % 12, i) for i in range(120))
GO = "<script>let n=0,s,g=0,l;const f=t=>{s??=t;if(l)g=Math.max(g,t-l);l=t;n++;scrollTo(0,HOW);if(t-s>=1000){fetch('/fps/'+Math.round(1000*(n-1)/(t-s))+','+g.toFixed(1));s=t;n=1;g=0}requestAnimationFrame(f)};requestAnimationFrame(f)</script>"
PAGES = {"scroll": "<title>c</title><body style='height:90000px;background:linear-gradient(teal,black)'>" + GO.replace("HOW", "t/2%60000"), "feed": FEED + GO.replace("HOW", "t%55000"),
 "still": f"<title>s</title><body style='background:#123;color:#eee'>{TEXT*4}",
 "moves": f"<title>m</title><style>@keyframes a{{to{{transform:rotate(360deg)}}}}i{{display:block;width:60px;height:60px;border:6px solid teal;border-top-color:#fff;border-radius:50%;animation:a 1s linear infinite}}</style><body style='background:#123;color:#eee'><i></i>{TEXT*4}",
 "video": "<title>v</title><body style='margin:0;background:#000'><video src=/clip muted autoplay loop style='width:100%'></video><script>const v=document.querySelector('video');setInterval(()=>{const q=v.getVideoPlaybackQuality();fetch('/q/'+q.totalVideoFrames+','+q.droppedVideoFrames)},1000)</script>"}
kind, _, clip = page.partition(":")
SITES = ["https://en.wikipedia.org/wiki/Water", "https://github.com/torvalds/linux", "https://www.bbc.com/news", "https://developer.mozilla.org/en-US/docs/Web/CSS", "https://www.theguardian.com/international", "https://www.seznam.cz/"]
seen, when = [], []
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.path = self.path.removeprefix("http://feed.test"); seen.append(self.path); when.append(time.time())
        if self.path.startswith("/speed/"):
            f = pathlib.Path(os.environ["SPEED"]) / self.path[7:].split("?")[0]; f = f / "index.html" if f.is_dir() else f
            if not f.is_file(): print("    missing:", self.path, flush=True); self.send_response(404); self.end_headers(); return
            b = f.read_bytes()
            if f.name == "index.html" and f.parent == pathlib.Path(os.environ["SPEED"]): b = b.replace(b"</body>", b"<script>setInterval(()=>{const r=document.getElementById('result-number').textContent;if(r)fetch('/score?'+r)},1000)</script></body>")
            self.send_response(200); self.send_header("Content-Type", __import__("mimetypes").guess_type(f.name.replace(".mjs", ".js"))[0] or "application/octet-stream"); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b); return
        if self.path == "/clip":
            data = (here / clip).read_bytes(); a, b = 0, len(data) - 1; rng = self.headers.get("Range")
            if rng: x = rng[6:].split("-"); a = int(x[0]); b = int(x[1]) if x[1] else b
            self.send_response(206 if rng else 200); self.send_header("Content-Type", "video/webm" if clip.endswith("webm") else "video/mp4"); self.send_header("Accept-Ranges", "bytes")
            if rng: self.send_header("Content-Range", f"bytes {a}-{b}/{len(data)}")
            self.send_header("Content-Length", str(b - a + 1)); self.end_headers()
            try: self.wfile.write(data[a:b + 1])
            except OSError: pass
            return
        if self.path.startswith("/pic/"):
            i = int(self.path[5:]); self.send_response(200); self.send_header("Content-Type", "image/svg+xml"); self.end_headers()
            self.wfile.write(f"<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 620 420'><rect width='620' height='420' fill='hsl({i*30},50%,40%)'/><circle cx='{i*50}' cy='200' r='150' fill='hsl({i*30+90},60%,60%)'/></svg>".encode()); return
        self.send_response(200); self.send_header("Content-Type", "text/html; charset=utf-8"); self.end_headers(); self.wfile.write(PAGES[kind].replace("<title>", "<script>setTimeout(()=>fetch('/size/'+innerWidth+'x'+innerHeight+'@'+devicePixelRatio),5000)</script><title>", 1).encode() if self.path == "/" else b"")
    def log_message(self, *a): pass
srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H); threading.Thread(target=srv.serve_forever, daemon=True).start()
for x in ("run", "home", "config/traevl", "data", "cache"): (d / x).mkdir(parents=True)
os.chmod(d / "run", 0o700); (d / "config/traevl/settings.json").write_text(json.dumps({"welcomed": True, **settings}))
env = {k: v for k, v in os.environ.items() if k not in ("WAYLAND_DISPLAY", "DISPLAY", "NIRI_SOCKET", "DBUS_SESSION_BUS_ADDRESS")}
env.update(XDG_RUNTIME_DIR=str(d / "run"), XDG_CONFIG_HOME=str(d / "config"), XDG_DATA_HOME=str(d / "data"), XDG_CACHE_HOME=str(d / "cache"), HOME=str(d / "home"), NO_AT_BRIDGE="1", QT_QPA_PLATFORM="wayland", http_proxy="http://127.0.0.1:9", https_proxy="http://127.0.0.1:9", no_proxy="localhost,127.0.0.1", MOZ_ENABLE_WAYLAND="1", MOZ_CRASHREPORTER_DISABLE="1")
base = f"http://localhost:{srv.server_address[1]}/"; url = base + ("speed/index.html?startAutomatically&iterationCount=3" if kind == "speed" else ""); more = SITES if kind == "sites" else []; root = here.parents[1]
online = who == "librewolf" and "UBLOCK" in os.environ # its uBlock fetches its own lists and blocks whatever comes from this computer, so the page gets a normal name
if online and kind != "sites": url = url.replace(base, "http://feed.test/")
prefs = "".join(f"user_pref({json.dumps(k)}, {json.dumps(v)});\n" for k, v in {"browser.shell.checkDefaultBrowser": False, "browser.aboutwelcome.enabled": False, "datareporting.policy.dataSubmissionEnabled": False, "toolkit.telemetry.enabled": False, "app.normandy.enabled": False, "browser.startup.homepage_override.mstone": "ignore", "termsofuse.bypassNotification": True,
    "network.proxy.type": 0 if kind == "sites" else 2 if online else 1, "network.proxy.autoconfig_url": "data:text/javascript," + __import__("urllib.parse").parse.quote(f"function FindProxyForURL(u,h){{return h=='feed.test'?'PROXY 127.0.0.1:{srv.server_address[1]}':'DIRECT'}}"), "network.proxy.http": "127.0.0.1", "network.proxy.http_port": 9, "network.proxy.ssl": "127.0.0.1", "network.proxy.ssl_port": 9, "network.proxy.no_proxies_on": "localhost", "network.captive-portal-service.enabled": False, "network.connectivity-service.enabled": False, "media.autoplay.default": 0, "dom.security.https_only_mode": False, "dom.security.https_first": False, "zen.developer-mode.show-callout": False, "traevl.settings": json.dumps({"welcomed": True, **settings}), **json.loads(os.environ.get("PREFS", "{}")),
    **({"zen.welcome-screen.seen": True, "browser.startup.page": 1, "browser.startup.homepage": "|".join(more or [url])} if who == "zen" else {})}.items())
(d / "profile").mkdir(); (d / "profile/user.js").write_text(prefs)
if os.environ.get("UBLOCK"): # with the ad blocker, as in daily use
    (d / "profile/extensions").mkdir(); shutil.copy(root / "ext/ublock-origin.xpi", d / "profile/extensions/uBlock0@raymondhill.net.xpi"); os.environ.get("DASHLANE") and shutil.copy(root / "ext/dashlane.xpi", d / "profile/extensions/jetpack-extension@dashlane.com.xpi"); (d / "profile/user.js").write_text(prefs + 'user_pref("extensions.autoDisableScopes", 0);\n')
CH = os.path.expanduser("~/.cache/ms-playwright/chromium-1255/chrome-linux64/chrome")
fox = lambda at: [at, "--no-remote", "--profile", str(d / "profile"), *([] if more else ["--kiosk"]), *(more or [url])]
run, first = {"traevl": (["sh", "-c", '"$0" "$1" & sleep 4; b=$0; shift; for u; do "$b" "$u"; sleep 1; done; wait', B, *more] if more else [B, url], "traevl"), "librewolf": (fox("/usr/lib/librewolf/librewolf"), "librewolf"), "zen": (fox(os.environ.get("ZEN", "") + "/zen")[:-len(more or [url])], "zen"), "firefox": (fox("/usr/lib/firefox/firefox"), "firefox"),
    "gecko": ([str(root / "bin/traevl-gecko"), "-no-remote", "-profile", str(d / "profile")], "firefox"),
    "chromium": ([CH, "--ozone-platform=wayland", f"--user-data-dir={d / 'profile'}", "--no-first-run", "--no-default-browser-check", "--password-store=basic", "--disable-background-networking", "--disable-component-update", "--disable-sync", *([f"--load-extension={os.environ['UBOL']}"] if os.environ.get("UBLOCK") else []), *([] if more else ["--kiosk"]), *(more or [url])], "chrome")}[who]
env["TRAEVL_URL"] = url; env["TRAEVL_FULL"] = "1"
if more:
    for k in ("http_proxy", "https_proxy", "no_proxy", "TRAEVL_FULL"): env.pop(k, None)
    env.update(TRAEVL_URL=more[0], TRAEVL_XPI="", TRAEVL_REPORT=base + "report", TRAEVL_PROBE=f"for (const u of {json.dumps(more[1:])}) window.Tabs.add(u, {{ active: false }}); return 1")
p = subprocess.Popen(["dbus-run-session", "--", "gamescope", "--backend", "headless", "--expose-wayland", "-W", "2560", "-H", "1600", "-r", "240", "-o", "240", "--", "sh", "-c", 'WAYLAND_DISPLAY="$GAMESCOPE_WAYLAND_DISPLAY" exec "$@"', "x", *run], env=env, stdout=open(d / "log.txt", "w"), stderr=subprocess.STDOUT, start_new_session=True)
def tree():
    up = {}
    for x in os.listdir("/proc"):
        if x.isdigit():
            try: s = open(f"/proc/{x}/stat").read(); up[int(x)] = (int(s.rsplit(")", 1)[1].split()[1]), s[s.index("(") + 1:s.rindex(")")], s.rsplit(")", 1)[1].split())
            except OSError: pass
    def under(i):
        while i in up:
            if i == p.pid: return True
            i = up[i][0]
        return False
    all = {i: v for i, v in up.items() if under(i)}
    top = next((i for i, v in all.items() if v[1] in (first, first + "-bin", "GeckoMain") and all.get(v[0], (0, ""))[1] != v[1]), None)
    def ours(i):
        while i in all:
            if i == top: return True
            i = all[i][0]
        return False
    return {i: v for i, v in all.items() if ours(i)}
def look():
    cpu, gpu = 0, {}
    for i, v in tree().items():
        cpu += int(v[2][11]) + int(v[2][12]); clients = {}
        try:
            for f in os.listdir(f"/proc/{i}/fdinfo"):
                t = open(f"/proc/{i}/fdinfo/{f}").read()
                if "drm-client-id" in t:
                    q = dict(l.split(":", 1) for l in t.splitlines() if ":" in l); clients[q["drm-client-id"].strip()] = {k[11:]: int(w.split()[0]) for k, w in q.items() if k.startswith("drm-engine-") and "capacity" not in k}
        except OSError: pass
        for c in clients.values():
            for k, w in c.items(): gpu[k] = gpu.get(k, 0) + w
    return cpu, gpu, time.time()
closed = []
def memory():
    kb = 0
    for i in tree():
        try: kb += sum(int(l.split()[1]) for l in open(f"/proc/{i}/smaps_rollup") if l.startswith(("Pss_Anon", "Pss_Shmem", "SwapPss"))) # what processes share counts once
        except PermissionError: closed.append(i); kb += sum(int(l.split()[1]) for l in open(f"/proc/{i}/status") if l.startswith("RssAnon"))
        except OSError: pass
    return kb // 1024
def full():
    """F11, through the door for remote desktops (libei)."""
    import ctypes
    ei = ctypes.CDLL("libei.so.1"); P = ctypes.c_void_p
    for n in ("new_sender", "get_event", "event_get_seat", "event_get_device", "device_ref"): getattr(ei, "ei_" + n).restype = P
    ei.ei_now.restype = ctypes.c_uint64; ei.ei_device_has_capability.restype = ctypes.c_bool
    door = next((d / "run").glob("gamescope-*-ei")); me = P(ei.ei_new_sender(P(None))); ei.ei_setup_backend_socket(me, str(door).encode()); dev = None
    for _ in range(60):
        ei.ei_dispatch(me)
        while e := ei.ei_get_event(me):
            e = P(e); k = ei.ei_event_get_type(e)
            if k == 3: ei.ei_seat_bind_capabilities(P(ei.ei_event_get_seat(e)), ctypes.c_int(4), P(None))
            if k == 8 and ei.ei_device_has_capability(P(ei.ei_event_get_device(e)), 4): dev = P(ei.ei_device_ref(P(ei.ei_event_get_device(e))))
            ei.ei_event_unref(e)
        if dev: break
        time.sleep(0.05)
    ei.ei_device_start_emulating(dev, ctypes.c_uint32(1))
    for down in (True, False): ei.ei_device_keyboard_key(dev, ctypes.c_uint32(87), ctypes.c_bool(down)); ei.ei_device_frame(dev, ctypes.c_uint64(ei.ei_now(me))); ei.ei_dispatch(me); time.sleep(0.05)
    return ei, me
try:
    if who == "traevl" and not more: time.sleep(2); held = full()
    if kind == "speed":
        end = time.time() + float(os.environ.get("WAIT", 150))
        while time.time() < end and not any(x.startswith("/score?") for x in seen): time.sleep(0.5)
        print(f"{name:22}", next((x[7:] for x in seen if x.startswith("/score?")), f"no score, asked for {len(seen)} files, slowest gaps {sorted((round(b - a, 1), x[-60:]) for a, b, x in zip(when, when[1:], seen[1:]))[-4:]}"), flush=True); secs = 0.1
    if more:
        time.sleep(75 if online else 28); print(f"{name:22}", {"MB": memory(), "processes": len(tree()), "of them unreadable": len(closed)}, flush=True); secs = 0.1
    if online and kind != "speed" and not more:
        for _ in range(140): time.sleep(0.5 if not any(x.startswith("/size/") for x in seen) else 0)
    time.sleep(5); q0 = [x for x in seen if x.startswith("/q/")]; a = look(); time.sleep(secs); b = look(); q1 = [x for x in seen if x.startswith("/q/")]; t = b[2] - a[2]
    out = {"cpu%": round((b[0] - a[0]) / os.sysconf("SC_CLK_TCK") / t * 100, 1), **{k: round((b[1][k] - a[1].get(k, 0)) / 1e9 / t * 100, 1) for k in b[1] if b[1][k] - a[1].get(k, 0) > 1e6}}
    if q1: x, y = [int(n) for n in q1[-1][3:].split(",")], [int(n) for n in (q0 or ["/q/0,0"])[-1][3:].split(",")]; out["frames/s"] = round((x[0] - y[0]) / max(1, len(q1) - len(q0)), 1); out["lost"] = x[1] - y[1]
    f = [[float(n) for n in x[5:].split(",")] for x in seen if x.startswith("/fps/")][-int(secs):]
    if f: out["fps"] = round(sum(x[0] for x in f) / len(f)); out["longest gap ms"] = max(x[1] for x in f)
    out["MB"] = memory(); out["size"] = next((x[6:] for x in seen if x.startswith("/size/")), "?")
    if "/" not in seen: out = "the page was never asked for, see " + str(d / "log.txt")
    if not more and kind != "speed": print(f"{name:22}", out, flush=True)
    if os.environ.get("LOOK"):
        print("    asked for:", sorted({x.split("?")[0] for x in seen}), len(seen))
        for i, v in tree().items(): print("   ", i, v[1], [l.split()[1] for l in open(f"/proc/{i}/status") if l.startswith(("RssAnon", "RssShmem"))], [" ".join(l.split()[:2]) for l in open(f"/proc/{i}/smaps_rollup") if l.startswith(("Pss_Anon", "Pss_Shmem", "SwapPss", "Anonymous", "LazyFree", "KSM"))])
        subprocess.run(["gamescopectl", "screenshot", str(d / "look.png")], env={**env, "GAMESCOPE_WAYLAND_DISPLAY": "gamescope-0", "WAYLAND_DISPLAY": "gamescope-0"}, timeout=10); time.sleep(1.5)
finally:
    os.killpg(p.pid, signal.SIGTERM); time.sleep(0.7)
    try: os.killpg(p.pid, signal.SIGKILL)
    except ProcessLookupError: pass

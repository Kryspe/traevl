"""Pages keep up with a fast screen: a hidden 240 Hz desktop on the real graphics card. After an update of Qt this tells whether store::full_rate still works."""
from common import *
if not shutil.which("gamescope") or not os.path.exists("/dev/dri/renderD128"): print("no gamescope or graphics card, so nothing is tested\n0/0"); raise SystemExit
PAGE = """<title>F</title><body style='height:90000px;background:linear-gradient(teal,black)'><script>setTimeout(()=>{let first,n=0;const f=t=>{first??=t;n++;scrollTo(0,(t-first)*2);
t-first<2000?requestAnimationFrame(f):fetch('/fps?'+Math.round(1000*(n-1)/(t-first)))};requestAnimationFrame(f)},1500)</script>"""
s = Site({"/": PAGE, "/fps": ""})
def fps(n, **settings):
    d = HOLD / f"d{n}"; shutil.rmtree(d, ignore_errors=True)
    for x in ("run", "home", "config/traevl", "data", "cache"): (d / x).mkdir(parents=True)
    os.chmod(d / "run", 0o700); (d / "config/traevl/settings.json").write_text(json.dumps({"welcomed": True, **settings})); before = len(s.seen)
    env = {k: v for k, v in os.environ.items() if k not in ("WAYLAND_DISPLAY", "DISPLAY", "NIRI_SOCKET", "DBUS_SESSION_BUS_ADDRESS")}
    env.update(XDG_RUNTIME_DIR=str(d / "run"), XDG_CONFIG_HOME=str(d / "config"), XDG_DATA_HOME=str(d / "data"), XDG_CACHE_HOME=str(d / "cache"), HOME=str(d / "home"), NO_AT_BRIDGE="1", QT_QPA_PLATFORM="wayland",
               http_proxy="http://127.0.0.1:9", https_proxy="http://127.0.0.1:9", no_proxy="localhost,127.0.0.1,.localhost")
    p = subprocess.Popen(["dbus-run-session", "--", "gamescope", "--backend", "headless", "--expose-wayland", "-W", "1280", "-H", "800", "-r", "240", "-o", "240", "--", "sh", "-c", 'WAYLAND_DISPLAY="$GAMESCOPE_WAYLAND_DISPLAY" exec "$@"', "x", BROWSER, f"http://localhost:{s.port}/"],
                         env=env, stdout=open(d / "log.txt", "w"), stderr=subprocess.STDOUT, start_new_session=True)
    try:
        for _ in range(200):
            time.sleep(0.1); hits = [x[2] for x in s.seen[before:] if x[2].startswith("/fps?")]
            if hits: return int(hits[0].split("?")[1])
        return 0
    finally:
        os.killpg(p.pid, signal.SIGTERM); time.sleep(1)
        try: os.killpg(p.pid, signal.SIGKILL)
        except ProcessLookupError: pass
fast, slow = fps(95), fps(96, fullRate=False)
ok("a 240 Hz screen gets 240 pictures a second", 225 <= fast <= 245, fast); ok("60 when the user wants that", 58 <= slow <= 62, slow)
print(f"{sum(map(bool, results))}/{len(results)}", flush=True)

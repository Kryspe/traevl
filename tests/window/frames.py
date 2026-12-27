"""Pages keep up with a fast screen: a hidden 240 Hz desktop on the real graphics card. After an update of Qt this tells whether store::full_rate still works."""
from common import *
if not shutil.which("gamescope") or not os.path.exists("/dev/dri/renderD128"): print("no gamescope or graphics card, so nothing is tested\n0/0"); raise SystemExit
PAGE = """<title>F</title><body style='height:90000px;background:linear-gradient(teal,black)'><script>let n=0,s;const f=t=>{s??=t;n++;scrollTo(0,t/2%60000);
if(t-s>=1000){fetch('/fps?'+Math.round(1000*(n-1)/(t-s)));s=t;n=1}requestAnimationFrame(f)};requestAnimationFrame(f)</script>"""
s = Site({"/": PAGE, "/fps": ""})
class Screen:
    def __init__(self, n, **settings):
        d = HOLD / f"d{n}"; shutil.rmtree(d, ignore_errors=True)
        for x in ("run", "home", "config/traevl", "data", "cache", "power/BAT0"): (d / x).mkdir(parents=True)
        os.chmod(d / "run", 0o700); (d / "config/traevl/settings.json").write_text(json.dumps({"welcomed": True, **settings})); self.battery = d / "power/BAT0"; (self.battery / "type").write_text("Battery"); self.power("Full")
        env = {k: v for k, v in os.environ.items() if k not in ("WAYLAND_DISPLAY", "DISPLAY", "NIRI_SOCKET", "DBUS_SESSION_BUS_ADDRESS")}
        env.update(XDG_RUNTIME_DIR=str(d / "run"), XDG_CONFIG_HOME=str(d / "config"), XDG_DATA_HOME=str(d / "data"), XDG_CACHE_HOME=str(d / "cache"), HOME=str(d / "home"), NO_AT_BRIDGE="1", QT_QPA_PLATFORM="wayland",
                   TRAEVL_POWER=str(d / "power"), http_proxy="http://127.0.0.1:9", https_proxy="http://127.0.0.1:9", no_proxy="localhost,127.0.0.1,.localhost")
        self.p = subprocess.Popen(["dbus-run-session", "--", "gamescope", "--backend", "headless", "--expose-wayland", "-W", "1280", "-H", "800", "-r", "240", "-o", "240", "--", "sh", "-c", 'WAYLAND_DISPLAY="$GAMESCOPE_WAYLAND_DISPLAY" exec "$@"', "x", BROWSER, f"http://localhost:{s.port}/"],
                                  env=env, stdout=open(d / "log.txt", "w"), stderr=subprocess.STDOUT, start_new_session=True)
    def power(self, status): (self.battery / "status").write_text(status)
    def settles(self, low, high, seconds=20):
        """Whether two seconds in a row have that many pictures, and what was seen."""
        n = len(s.seen); got = []
        for _ in range(seconds * 10):
            time.sleep(0.1); got = [int(x[2].split("?")[1]) for x in s.seen[n:] if x[2].startswith("/fps?")]
            if len(got) > 1 and all(low <= x <= high for x in got[-2:]): return True, got
        return False, got
    def stop(self):
        os.killpg(self.p.pid, signal.SIGTERM); time.sleep(1)
        try: os.killpg(self.p.pid, signal.SIGKILL)
        except ProcessLookupError: pass
a = Screen(95)
try:
    ok("a 240 Hz screen gets 240 pictures a second", *a.settles(225, 245))
    a.power("Discharging"); ok("on battery an open page slows down to about 60", *a.settles(55, 68))
    a.power("Charging"); ok("and is fast again when it is plugged in", *a.settles(225, 245))
finally: a.stop()
b = Screen(96, pace="120", batteryPace="screen")
try:
    ok("120 when the user wants that", *b.settles(110, 130))
    b.power("Discharging"); time.sleep(11); ok("also on battery when the user wants no change there", *b.settles(110, 130))
finally: b.stop()
print(f"{sum(map(bool, results))}/{len(results)}", flush=True)

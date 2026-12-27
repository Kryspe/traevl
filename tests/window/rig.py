"""A hidden desktop (Xvfb + niri) with its own settings, D-Bus and keyring, and a browser in it."""
import fcntl, http.server, json, os, pathlib, shutil, signal, subprocess, tempfile, threading, time, urllib.parse
from Xlib import X, XK, display
from Xlib.ext import xtest
BROWSER = os.environ.get("BROWSER") or str(pathlib.Path(__file__).resolve().parents[2] / "target/release/traevl")
HOLD = pathlib.Path(os.environ.get("HOLD") or tempfile.gettempdir()) / "window-tests"
# the desktops draw on the processor: leave most of it to the person at the computer
def speed(cpu):
    try: return int(open(f"/sys/devices/system/cpu/cpu{cpu}/cpufreq/cpuinfo_max_freq").read())
    except OSError: return 0
if (os.cpu_count() or 1) > 8: os.sched_setaffinity(0, sorted(os.sched_getaffinity(0), key=speed)[:8])   # the slowest, because the user's desktop runs on the fast ones
os.nice(19 - os.nice(0))
# and one suite at a time, held until this program ends
_turn = open(pathlib.Path(tempfile.gettempdir()) / "browser-window-tests.lock", "w"); fcntl.flock(_turn, fcntl.LOCK_EX)

KDL = '''hotkey-overlay {
    skip-at-startup
}
animations {
    off
}
layout {
    gaps 0
    focus-ring {
        off
    }
    border {
        off
    }
    default-column-width {
        proportion 1.0
    }
}
binds {
}
'''
class Rig:
    def __init__(self, number, size="1280x800", keyring=False, settings=None, path=None, online=False, half=False):
        self.dir = HOLD / f"d{number}"
        shutil.rmtree(self.dir, ignore_errors=True)
        for d in ("run", "home", "config/traevl", "data", "cache/traevl", "down"): (self.dir / d).mkdir(parents=True)
        os.chmod(self.dir / "run", 0o700)
        # the real lists when there are some, so each window doesn't download them again
        real = pathlib.Path(os.environ.get("FILTERS", pathlib.Path.home() / ".cache/traevl/filters"))
        if real.exists(): shutil.copytree(real, self.dir / "cache/traevl/filters")
        (self.dir / "niri.kdl").write_text(KDL.replace("proportion 1.0", "proportion 0.5") if half else KDL)
        self.disp = f":{number}"
        env = {k: v for k, v in os.environ.items() if k not in ("WAYLAND_DISPLAY", "NIRI_SOCKET", "DBUS_SESSION_BUS_ADDRESS", "GNOME_KEYRING_CONTROL")}
        env.update(QT_FORCE_STDERR_LOGGING="1", NO_AT_BRIDGE="1", LC_ALL="C.UTF-8", DISPLAY=self.disp, XDG_RUNTIME_DIR=str(self.dir / "run"), LIBGL_ALWAYS_SOFTWARE="1", XDG_CONFIG_HOME=str(self.dir / "config"),
                   XDG_DATA_HOME=str(self.dir / "data"), XDG_CACHE_HOME=str(self.dir / "cache"), XDG_CURRENT_DESKTOP="niri", RIG=str(self.dir),
                   HOME=str(self.dir / "home"))   # programs in the real ~/.local/bin, such as dcli, must not be found
        # a test that goes wrong must not tell anybody anything: all but this computer leads nowhere
        if not online: env.update(http_proxy="http://127.0.0.1:9", https_proxy="http://127.0.0.1:9", no_proxy="localhost,127.0.0.1,.localhost")
        if path: env["PATH"] = path + ":" + env["PATH"]
        self.env, self.procs = env, []
        if settings is not None: self.settings(settings)
        self.run(["Xvfb", self.disp, "-screen", "0", size + "x24", "-nolisten", "tcp"])
        self.wait(lambda: os.path.exists(f"/tmp/.X11-unix/X{number}"))
        bus = subprocess.Popen(["dbus-daemon", "--session", "--print-address", "--nofork"], env=env, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
        self.procs.append(bus)
        env["DBUS_SESSION_BUS_ADDRESS"] = bus.stdout.readline().strip()
        if keyring:
            k = subprocess.Popen(["gnome-keyring-daemon", "--foreground", "--unlock", "--components=secrets"], env=env, stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            k.stdin.write(b"test"); k.stdin.close(); self.procs.append(k)
        (self.dir / "rig-desktop").symlink_to(shutil.which("niri"))
        self.run([str(self.dir / "rig-desktop"), "-c", str(self.dir / "niri.kdl")])
        self.wait(lambda: list((self.dir / "run").glob("wayland-?")))
        time.sleep(0.6)
        env.update(WAYLAND_DISPLAY="wayland-1", QT_QPA_PLATFORM="wayland")
        self.x = display.Display(self.disp)
        self.browser = None
    def settings(self, s): (self.dir / "config/traevl/settings.json").write_text(json.dumps(s))
    def saved(self):
        try: return json.loads((self.dir / "config/traevl/settings.json").read_text())
        except FileNotFoundError: return {}
    def run(self, args, **more):
        p = subprocess.Popen(args, env=self.env, stdout=open(self.dir / "log.txt", "a"), stderr=subprocess.STDOUT, **more); self.procs.append(p); return p
    def wait(self, test, seconds=12):
        end = time.time() + seconds
        while time.time() < end:
            r = test()
            if r: return r
            time.sleep(0.05)
        return None
    def start(self, *args):
        self.browser = subprocess.Popen([BROWSER, *args], env=self.env, stdout=open(self.dir / "browser.log", "a"), stderr=subprocess.STDOUT)
        time.sleep(2.2)
        top = self.x.screen().root.query_tree().children
        if top: top[0].set_input_focus(X.RevertToParent, X.CurrentTime)
        self.x.sync()
        return self.browser
    def click(self, x, y, button=1, pause=0.35):
        xtest.fake_input(self.x, X.MotionNotify, x=x, y=y); self.x.sync(); time.sleep(0.08)
        xtest.fake_input(self.x, X.ButtonPress, button); xtest.fake_input(self.x, X.ButtonRelease, button); self.x.sync(); time.sleep(pause)
    def move(self, x, y, pause=0.2): xtest.fake_input(self.x, X.MotionNotify, x=x, y=y); self.x.sync(); time.sleep(pause)
    def back(self):
        """Nobody manages the windows here: when a dialog of another program closes, the keys go nowhere."""
        now = self.x.get_input_focus().focus; root = self.x.screen().root
        if isinstance(now, int) or now.id == root.id: root.query_tree().children[0].set_input_focus(X.RevertToParent, X.CurrentTime); self.x.sync()
    def key(self, combo, pause=0.35):
        self.back()
        names = {"ctrl": "Control_L", "shift": "Shift_L", "alt": "Alt_L", "enter": "Return", "esc": "Escape", "tab": "Tab", "down": "Down", "up": "Up", "left": "Left", "right": "Right",
                 "home": "Home", "end": "End", "pageup": "Prior", "pagedown": "Next", "backspace": "BackSpace", "delete": "Delete"}
        syms = [XK.string_to_keysym(names.get(k.lower()) or (k.upper() if k[0] in "fF" and k[1:].isdigit() else k)) for k in combo.split("+")]
        if 0 in syms: raise ValueError(f"unknown key in {combo}")   # looking it up would never end
        codes = [self.x.keysym_to_keycode(s) for s in syms]
        for c in codes: xtest.fake_input(self.x, X.KeyPress, c)
        for c in reversed(codes): xtest.fake_input(self.x, X.KeyRelease, c)
        self.x.sync(); time.sleep(pause)
    def type(self, text, enter=False):
        if not (text.isascii() and text.isprintable()):     # not on this keyboard, so it is pasted
            subprocess.run(["wl-copy", text], env={**self.env, "WAYLAND_DISPLAY": "wayland-1"}, timeout=5, check=True); self.key("ctrl+v")
            return self.key("enter") if enter else None
        shift = self.x.keysym_to_keycode(XK.XK_Shift_L)
        for ch in text:
            sym = ord(ch); code = self.x.keysym_to_keycode(sym)
            if not code: raise ValueError(f"no key for {ch}")   # sending it would end the connection
            up = self.x.keycode_to_keysym(code, 0) != sym
            if up: xtest.fake_input(self.x, X.KeyPress, shift)
            xtest.fake_input(self.x, X.KeyPress, code); xtest.fake_input(self.x, X.KeyRelease, code)
            if up: xtest.fake_input(self.x, X.KeyRelease, shift)
            self.x.sync(); time.sleep(0.012)
        time.sleep(0.15)
        if enter: self.key("enter")
    def shot(self, name):
        subprocess.run(["import", "-window", "root", str(self.dir / f"{name}.png")], env={**os.environ, "DISPLAY": self.disp}, timeout=20, check=True)
    def mine(self):
        """Every process of this desktop. The sandbox hides the surroundings of page processes, so they are found by their parents."""
        all, found = {}, {self.browser.pid} if getattr(self, "browser", None) else set()
        for p in os.listdir("/proc"):
            if not p.isdigit(): continue
            try: all[int(p)] = (int(open(f"/proc/{p}/stat").read().rsplit(")", 1)[1].split()[1]), open(f"/proc/{p}/cmdline").read().replace("\0", " "))
            except (OSError, IndexError): continue
            try:
                if str(self.dir).encode() + b"/" in open(f"/proc/{p}/environ", "rb").read(): found.add(int(p))
            except OSError: pass
        while more := {p for p, (parent, _) in all.items() if parent in found and p not in found and p != os.getpid()}: found |= more
        return [(p, all[p][1]) for p in found if p in all]
    def orphans(self):
        """Page processes whose browser is gone. Never killed here: they could belong to another program."""
        rows = [l.split(None, 2) for l in subprocess.run(["ps", "-eo", "pid,ppid,args"], capture_output=True, text=True).stdout.splitlines()[1:]]
        homes = {r[0] for r in rows if r[0] == "1" or r[2].endswith("systemd --user")}
        return [r[2][:120] for r in rows if "QtWebEngineProcess" in r[2] and r[1] in homes]
    def log(self): return (self.dir / "browser.log").read_text() if (self.dir / "browser.log").exists() else ""
    def stop(self):
        for pid, _ in self.mine():
            try: os.kill(pid, signal.SIGTERM)
            except OSError: pass
        time.sleep(0.8)
        for pid, _ in self.mine():
            try: os.kill(pid, signal.SIGKILL)
            except OSError: pass
        for p in self.procs: p.poll()
class Site:
    """A web server that remembers what was asked of it."""
    def __init__(self, pages):
        self.seen, site = [], self
        class H(http.server.BaseHTTPRequestHandler):
            def reply(self):
                body = self.rfile.read(int(self.headers.get("Content-Length") or 0))
                site.seen.append((self.command, self.headers.get("Host", ""), self.path, dict(self.headers), body))
                page = pages.get(urllib.parse.urlparse(self.path).path)
                if callable(page): return page(self, body)
                self.send_response(200 if page is not None else 404)
                kind, data = page if isinstance(page, tuple) else ("text/html; charset=utf-8", page or "")
                self.send_header("Content-Type", kind); self.send_header("Cache-Control", "no-store"); self.end_headers(); self.wfile.write(data.encode() if isinstance(data, str) else data)
            do_GET = do_POST = reply
            def log_message(self, *a): pass
        self.server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H)
        self.port = self.server.server_address[1]
        threading.Thread(target=self.server.serve_forever, daemon=True).start()
    def paths(self): return [s[2] for s in self.seen]

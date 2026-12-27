"""Two fingers on a touchpad: the page follows them closely and glides on when they lift."""
import socket, struct
from common import *
shim = HOLD / "finger.so"
subprocess.run(["cc", "-shared", "-fPIC", "-o", shim, "finger.c", "-lwayland-client"], check=True)
class Touchpad:
    """Speaks to the hidden niri as zwlr_virtual_pointer_v1. The numbers are places in that protocol."""
    def __init__(self, path):
        self.s = socket.socket(socket.AF_UNIX); self.s.connect(str(path)); self.t0 = time.time(); kind = b"zwlr_virtual_pointer_manager_v1\0"
        self.send(1, 1, struct.pack("<I", 2)); self.send(1, 0, struct.pack("<I", 3)); found, data, asked = None, b"", True   # the list of what niri can do
        while asked:
            data += self.s.recv(65536)
            while len(data) >= 8 and len(data) >= (size := struct.unpack("<I", data[4:8])[0] >> 16):
                who = struct.unpack("<I", data[:4])[0]; body, data = data[8:size], data[size:]
                if who == 2 and body[8:8 + len(kind)] == kind: found = struct.unpack("<I", body[:4])[0]
                if who == 3: asked = False
        self.send(2, 0, struct.pack("<II", found, len(kind)) + kind.ljust(-(-len(kind) // 4) * 4, b"\0") + struct.pack("<II", 1, 4)); self.send(4, 0, struct.pack("<II", 0, 5))
    def send(self, who, what, body=b""): self.s.sendall(struct.pack("<II", who, (len(body) + 8) << 16 | what) + body)
    def now(self): return int((time.time() - self.t0) * 1000)
    def move(self, x, y): self.send(5, 1, struct.pack("<IIIII", self.now(), x, y, 1280, 800)); self.send(5, 4)
    def scroll(self, by): self.send(5, 5, struct.pack("<I", 1)); self.send(5, 3, struct.pack("<IIi", self.now(), 0, by)); self.send(5, 4)
    def swipe(self, steps, rest=0.008):
        for dy in steps: self.scroll(dy * 256); time.sleep(0.008)
        time.sleep(max(0, rest - 0.008)); self.scroll(1)
PAGE = """<title>S</title><body style='margin:0;height:200000px;background:repeating-linear-gradient(teal 0 100px,black 100px 200px)'><script>
let log=[],last=0,y=scrollY;const f=()=>{if(scrollY!==y){y=scrollY;last=performance.now();log.push([Date.now(),Math.round(y)])}
if(log.length&&performance.now()-last>700){fetch('/log',{method:'POST',body:JSON.stringify(log)});log=[]}requestAnimationFrame(f)};f();fetch('/ready')</script>"""
s = Site({"/": PAGE, "/log": "", "/ready": ""})
def begin(n, **settings):
    r = Rig(n, settings={"welcomed": True, **settings}); r.env["LD_PRELOAD"] = str(shim); r.start(f"http://localhost:{s.port}/")
    r.wait(lambda: "/ready" in s.paths(), 25); time.sleep(1.5); t = Touchpad(r.dir / "run/wayland-1"); t.move(800, 400); time.sleep(0.3); return r, t
def swipe(r, t, *how, then=None, **more):
    """How far the page was when the fingers lifted, how far it came, and for how many ms it went on."""
    n = len(s.seen); start = time.time() * 1000; t.swipe(*how, **more); lifted = time.time() * 1000
    if then: then()
    r.wait(lambda: "/log" in [x[2] for x in s.seen[n:]], 9); log = next((json.loads(x[4]) for x in s.seen[n:] if x[2] == "/log"), None)
    if not log: return 0, 0, 0
    zero = log[0][1]; return max([y - zero for at, y in log if at <= lifted + 20], default=0), log[-1][1] - zero, log[-1][0] - lifted
FLICK = [4, 8, 12, 16, 18, 20, 20, 20, 20, 20]
r, t = begin(97, touchpad=False)
try:
    at, end, ms = swipe(r, t, FLICK); ok("a flick glides on", ms > 900 and end > 2 * at, (at, end, ms))
    mouse = lambda: r.saved().get("touchpad") is False   # nothing is saved where a touchpad is what the browser expects
    r.wait(lambda: not mouse(), 5); ok("the browser remembers that a touchpad is used", not mouse())
    s.seen.clear(); addr(r, f"127.0.0.1:{s.port}/"); r.wait(lambda: "/ready" in s.paths(), 10); time.sleep(0.8); t.move(800, 402); time.sleep(0.3)
    at, end, ms = swipe(r, t, [6] * 25, rest=0.15); ok("fingers that rest leave the page where it is", end and ms < 0, (at, end, ms))
    at, end, ms = swipe(r, t, FLICK, then=lambda: (time.sleep(0.3), t.move(700, 300))); ok("touching it again stops the page", 200 < ms < 450, (at, end, ms))
    done(r)
finally: r.stop()
r, t = begin(98, smoothScroll=False)
try: at, end, ms = swipe(r, t, FLICK); ok("no gliding without smooth scrolling", end and ms < 60, (at, end, ms))
finally: r.stop()
print(f"{sum(map(bool, results))}/{len(results)}", flush=True)

"""Two fingers on a touchpad: the page follows them closely and glides on when they lift."""
import socket, struct
from common import *
HOLD.mkdir(parents=True, exist_ok=True); shim = HOLD / "finger.so"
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
    def scroll(self, by, aside): self.send(5, 5, struct.pack("<I", 1)); self.send(5, 3, struct.pack("<IIi", self.now(), aside, by)); self.send(5, 4)
    def swipe(self, steps, rest=0.008, aside=0, gap=0.008, lift=True):
        for by in steps: self.scroll(by * 256, aside); time.sleep(gap)
        time.sleep(max(0, rest - gap))
        if lift: self.scroll(1, aside)
PAGE = """<title>S</title><body style='margin:0;height:200000px;background:repeating-linear-gradient(teal 0 100px,black 100px 200px)'><script>
let log=[],last=0,y=scrollY;const f=()=>{if(scrollY!==y){y=scrollY;last=performance.now();log.push([Date.now(),Math.round(y)])}
if(log.length&&performance.now()-last>700){fetch('/log',{method:'POST',body:JSON.stringify(log)});log=[]}requestAnimationFrame(f)};f();fetch('/ready')</script>"""
REELS = """<title>R</title><style>body{margin:0}#b{height:100vh;overflow-y:scroll;scroll-snap-type:y mandatory;scroll-padding-top:20px}#b div{height:92vh;scroll-snap-align:start;scroll-snap-stop:always;background:teal;border-bottom:4px solid #000;box-sizing:border-box}
</style><div id=b></div><script>b.innerHTML='<div></div>'.repeat(40);b.scrollTop=b.children[20].offsetTop-20;
setInterval(()=>fetch('/reel?'+((b.scrollTop+20)/b.children[1].offsetTop).toFixed(2)),150);fetch('/ready')</script>"""
# pages one after the other, to go back and forward between
SIDE = "<title>%s</title><body style='margin:0;background:#235'>%s<script>onpageshow=()=>fetch('/show?%s')</script>"
WIDE = "<div id=w style='height:100vh;overflow-x:auto'><div style='width:9000px;height:90vh;background:linear-gradient(90deg,teal,black)'></div></div><script>w.onscroll=()=>fetch('/moved')</script>"
OWN = "<script>addEventListener('wheel',e=>e.preventDefault(),{passive:false})</script>"
KEPT = "<style>html{overscroll-behavior-x:none}</style>"
s = Site({**{f"/{n}": SIDE % (n, body, n) for n, body in (("one", ""), ("two", ""), ("three", ""), ("wide", WIDE), ("own", OWN), ("kept", KEPT))}, "/show": "", "/moved": "", "/": PAGE, "/log": "", "/ready": "", "/reels": REELS, "/reel": ""})
def begin(n, page="", **settings):
    r = Rig(n, settings={"welcomed": True, **settings}); r.env["LD_PRELOAD"] = str(shim); r.start(f"http://localhost:{s.port}/{page}")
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
    s.seen.clear(); addr(r, f"127.0.0.1:{s.port}/reels"); r.wait(lambda: "/ready" in s.paths(), 10); time.sleep(0.8); t.move(800, 404); time.sleep(0.3)
    def reel(): return next((float(p[6:]) for p in reversed(s.paths()) if p.startswith("/reel?")), None)
    came = [reel()]
    for how in (FLICK, [60] * 14, [-y for y in FLICK], [2, 4, 6, 8, 8, 8]): t.swipe(how); time.sleep(1.9); came.append(reel())
    ok("a flick goes to the next video, never further", [round(x, 1) for x in came] == [20, 21, 22, 21, 22], came)
    t.swipe([2] * 20, rest=0.12); time.sleep(1.2); ok("a slow one that stops before half way goes back", round(reel(), 1) == 22, reel())
    for _ in range(3): t.swipe(FLICK); time.sleep(0.45)
    time.sleep(1.5); ok("three quick flicks are three videos", round(reel(), 1) == 25, reel())
    done(r)
finally: r.stop()
r, t = begin(98, smoothScroll=False)
try: at, end, ms = swipe(r, t, FLICK); ok("no gliding without smooth scrolling", end and ms < 60, (at, end, ms))
finally: r.stop()
LEFT = [-3, -6, -10, -14, -16, -16, -16, -16]; RIGHT = [-x for x in LEFT]   # with natural scrolling the fingers go the other way
def shown(): return [p[6:] for p in s.paths() if p.startswith("/show?")]
def aside(t, steps, **how):
    """The pages that came."""
    n = len(shown()); t.swipe(steps, aside=1, **how); time.sleep(1.6); return shown()[n:]
def visit(r, t, *pages):
    for p in pages: addr(r, f"localhost:{s.port}/{p}"); r.wait(lambda: shown()[-1:] == [p], 10); time.sleep(0.7)
    t.move(800, 390); t.move(800, 400); time.sleep(0.3)
r, t = begin(97, "one")
try:
    visit(r, t, "two", "three")
    a = [aside(t, LEFT), aside(t, LEFT), aside(t, RIGHT)]; ok("two fingers to the side go back and forward", a == [["two"], ["one"], ["two"]], a)
    a = [aside(t, [-2, -4, -5, -5, -4]), aside(t, LEFT + [16] * 6, gap=0.012)]; ok("not for a little, nor when the fingers come back", a == [[], []], a)
    t.swipe([-4] * 10, aside=1, lift=False, gap=0.02); time.sleep(0.3); r.shot("little"); t.swipe([-6] * 10, aside=1, lift=False, gap=0.02); time.sleep(0.3); r.shot("enough"); t.swipe([20] * 5, aside=1); time.sleep(0.5)
    visit(r, t, "wide"); a = [aside(t, RIGHT), "/moved" in s.paths(), aside(t, LEFT)]; ok("what can move to the side moves", a == [[], True, []], a)
    for _ in range(3): aside(t, LEFT)
    a = shown()[-1:] ; ok("at its end the next swipe goes back", a != ["wide"], a)
    visit(r, t, "own"); a = [aside(t, LEFT)]; visit(r, t, "kept"); a.append(aside(t, LEFT)); ok("sites that use or refuse swipes keep them", a == [[], []], a)
    done(r)
finally: r.stop()
r, t = begin(98, "one", swipe="flipped")
try: visit(r, t, "two"); a = [aside(t, LEFT), aside(t, RIGHT), aside(t, LEFT)]; ok("the other way round when the user wants that", a == [[], ["one"], ["two"]], a)
finally: r.stop()
print(f"{sum(map(bool, results))}/{len(results)}", flush=True)

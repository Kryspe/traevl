"""Pages stop drawing while nobody can see the window, and go on as soon as somebody can."""
from common import *
if not shutil.which("foot"): print("no foot for a second window, so nothing is tested\n0/0"); raise SystemExit
PAGE = "<title>U</title><p id=x></p><script>let n=0;const f=()=>{x.textContent=n++;requestAnimationFrame(f)};f();setInterval(()=>{fetch('/n?'+n);n=0},1000)</script>"
s = Site({"/": PAGE, "/n": ""}); r = Rig(94, settings={"welcomed": True}, half=True)
def drawn(seconds):
    """Pictures in each of the next seconds, the first one left out."""
    n = len(s.seen); time.sleep(seconds + 1.3); return [int(p[3:]) for p in s.paths()[n:] if p.startswith("/n?")][1:]
try:
    r.start(f"http://localhost:{s.port}/"); r.wait(lambda: "/n?0" not in s.paths()[-1:] and len(s.paths()) > 4, 25)
    env = {**r.env, "NIRI_SOCKET": str(next((r.dir / "run").glob("niri.*.sock")))}
    def niri(*a): subprocess.run(["niri", "msg", "action", *a], env=env, capture_output=True, timeout=5); time.sleep(0.4)
    a = drawn(2); ok("a page that can be seen draws", min(a, default=0) > 20, a)
    niri("focus-workspace-down"); time.sleep(1.5); a = drawn(4); ok("nothing is drawn while the window can't be seen", len(a) >= 3 and sum(a) <= 1, a)
    niri("focus-workspace-up"); a = drawn(2); ok("it goes on when the window is back", min(a, default=0) > 20, a)
    niri("focus-workspace-down"); r.run(["foot"]); time.sleep(2.5); niri("move-window-to-workspace-up"); time.sleep(1)
    a = drawn(2); ok("also when another window has the focus", min(a, default=0) > 20, a); r.shot("beside")
    done(r)
finally: r.stop()

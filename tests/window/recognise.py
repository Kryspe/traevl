"""Can sites recognise this computer? The same page measures it as three sites, in a private window and in a worker."""
from common import *
import pathlib
P, got = {}, {}
s = Site(P); at = lambda host: f"http://{host}.localhost:{s.port}/"
fonts = sorted({f.strip() for l in subprocess.run(["fc-list", ":", "family"], capture_output=True, text=True).stdout.splitlines() for f in l.split(",")})
probe = (pathlib.Path(__file__).parent / "recognise.js").read_text()
P["/"] = (f"<title>Pond</title><body><img id=far src='{at('far')}far.svg'><script>const FONTS={json.dumps(fonts + ['Source Sans 3'])};{probe};"
          "onload=async()=>{const r=await probe();r.head=0;await fetch('/r',{method:'POST',body:JSON.stringify(r)});document.title='Measured'}</script>")
P["/far.svg"] = ("image/svg+xml", "<svg xmlns='http://www.w3.org/2000/svg' width='40' height='40'><rect width='40' height='40' fill='red'/></svg>"); P["/r"] = ""
# a page that only takes sealed addresses for its scripts and spoils plain ones, as Cloudflare's check whether you are human does
P["/sealed"] = ("<meta http-equiv=Content-Security-Policy content=\"require-trusted-types-for 'script'\"><script>trustedTypes.createPolicy('default',{createScriptURL:()=>'/nothing'});"
                "SEAL=u=>own.createScriptURL(u);own=trustedTypes.createPolicy('own',{createScriptURL:u=>u})</script>" + P["/"])
def measured(r, name, how):
    n = len(s.paths()); how(); r.wait(lambda: "/r" in s.paths()[n:], 20)
    got[name] = next((json.loads(x[4]) for x in s.seen[n:] if x[2] == "/r"), {}); print("      ", name, "said", len(got[name]), "things")
# the hidden desktop has no graphics card, so the engine draws WebGL itself
r = Rig(94, settings={"welcomed": True, "startWith": "home", "allowed": "open.localhost", "flags": "--ignore-gpu-blocklist --enable-unsafe-swiftshader --use-angle=swiftshader"})
try:
    measured(r, "one", lambda: r.start(at("one"))); measured(r, "two", lambda: addr(r, at("two"))); measured(r, "again", lambda: addr(r, at("one") + "?again")); measured(r, "open", lambda: addr(r, at("open")))
    measured(r, "sealed", lambda: addr(r, at("one") + "sealed"))
    r.shot("1-page"); r.key("ctrl+q"); r.browser.wait(8)
    measured(r, "private", lambda: r.start("--private", at("one"))); r.key("ctrl+q")
    one, two, again, open_, private = (got[k] for k in ("one", "two", "again", "open", "private")); worker = lambda g: g["worker"].split(" | ")
    ok("a worker with a sealed address starts, and gets the same change", got["sealed"].get("worker") == one["worker"], (got["sealed"].get("worker"), one["worker"]))
    for k in ("canvas", "pixels", "webglPicture", "audio"):
        ok(f"{k}: other on every site and in a private window", len({str(g.get(k)) for g in (one, two, open_, private)}) == 4 and "!" not in str(one.get(k)), [g.get(k) for g in (one, two, open_, private)])
        ok(f"{k}: the same when a page asks again", one.get(k) == again.get(k), (one.get(k), again.get(k)))
    ok("a drawing in a new frame gets the same change", one["frame"] == f"{one['canvas']} {one['canvas']}", (one["frame"], one["canvas"]))
    ok("and one in a worker too", len({worker(g)[2] for g in (one, two, open_, private)}) == 4, [worker(g) for g in (one, two, open_)])
    ok("nobody hears which graphics card it is", "LLVM" not in one["webgl"] + one["worker"] and "LLVM" in open_["webgl"] + open_["worker"], (one["webgl"], one["worker"], open_["webgl"]))
    ok("one colour stays exact", one["flat"] == 0, one["flat"]); ok("and small pieces", one["small"] == open_["small"])
    ok("pictures of other sites stay secret", one["tainted"] == "SecurityError", one["tainted"]); ok("functions look like the engine's own", one["native"] == "", one["native"])
    ok("8 processors", one["cores"] == 8 and worker(one)[0] == "8"); ok("the kernel is not named", '"platformVersion":""' in one["brands"], one["brands"])
    ok("the battery is always full", one["battery"] in ("1,true,0,Infinity", "! TypeError"), one["battery"]); ok("the screen is as large as the window", one["screen"].split(",")[:2] == one["screen"].split(",")[6:8] == one["screen"].split(",")[8:], one["screen"])
    ok("free space doesn't give a private window away", one["quota"] == private["quota"], (one["quota"], private["quota"]))
    seen = one["fonts"].split("; "); rare = [f for f in seen if not f.startswith(("Noto", "Liberation", "DejaVu", "Droid", "Source Han"))]
    ok(f"only common fonts are there ({len(seen)} of {len(fonts)})", not rare and len(seen) > 3, rare[:8])
    ok("also those in a folder with others", ("DejaVu Sans" in seen) == ("DejaVu Sans" in fonts))
    log = r.log(); r.log = lambda: "\n".join(l for l in log.splitlines() if "/gl/" not in l)     # drawing WebGL without a card complains a lot
    done(r)
finally: r.stop()

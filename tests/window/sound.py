"""Pages stay silent until they are clicked once. After that every next video plays by itself, as in Firefox and Chrome."""
import io, wave
from common import *
b = io.BytesIO(); w = wave.open(b, "wb"); w.setnchannels(1); w.setsampwidth(2); w.setframerate(8000); w.writeframes(bytes(i // 9 % 40 for i in range(48000))); w.close()
def tone_file(h, _): h.send_response(200); h.send_header("Content-Type", "audio/wav"); h.send_header("Content-Length", str(len(b.getvalue()))); h.end_headers(); h.wfile.write(b.getvalue())
# `early` is there before the click, as the next videos of a feed are. A click counts for five seconds by itself, so it tries later
PAGE = """<title>Feed</title><body style='background:#ace'><script>
const make = () => { const a = new Audio('/a.wav'); a.preload = 'auto'; return a }, early = [make(), make()]
const go = (a, name) => a.play().then(() => { fetch('/end?' + name + ':plays'); a.pause() }, e => fetch('/end?' + name + ':' + e.name))
setTimeout(() => go(make(), 'before'), 500)
let n = 0; onclick = () => { const k = n++; setTimeout(() => { go(early[k], 'early' + k); go(make(), 'new' + k) }, 5500) }</script>"""
s = Site({"/": PAGE, "/a.wav": tone_file, "/end": ""}); told = lambda: {p.split("?")[1] for p in s.paths() if p.startswith("/end?")}
r = Rig(80, settings={"welcomed": True, "touchpad": True})
try:
    for n, host in enumerate(("localhost", "127.0.0.1")):
        s.seen.clear(); addr(r, f"http://{host}:{s.port}/", 1.5) if n else (r.start(f"http://{host}:{s.port}/"), time.sleep(1.2))
        ok("silent until it is clicked", told() == {"before:NotAllowedError"}, told()); r.click(700, 400)
        ok("then the next ones play by themselves", r.wait(lambda: len(told()) == 3, 8) and {"early0:plays", "new0:plays"} < told(), told())
    # the engine hears about every changed setting, and with a touchpad about every key
    r.key("ctrl+comma"); r.type("load images"); time.sleep(0.5); r.shot("1-setting"); r.click(1236, 192); time.sleep(0.6); r.shot("2-changed"); ok("a setting was changed", "images" in r.saved(), r.saved()); r.key("esc"); r.key("esc"); r.key("down"); time.sleep(0.4)
    r.click(700, 400); ok("also after a setting was changed", r.wait(lambda: len(told()) == 5, 8) and {"early1:plays", "new1:plays"} < told(), told())
    addr(r, f"http://localhost:{s.port}/", 1.5); ok("and the next page is silent again", sorted(told())[-1:] and "before:plays" not in told(), told()); done(r)
finally: r.stop()

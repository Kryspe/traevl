"""The icons of sites: every kind of file, the plain /favicon.ico, one in several sizes, none after one, in private, in the history, and after a restart."""
import struct, zlib; from desk import *
bad = 0
def ok(what, good, more=""):
    global bad; bad += good is not True; print("ok   " if good is True else "WRONG", what, "" if good is True else "  " + str(more or good)[:500], flush=True)
def png(size, rgb):
    part = lambda k, b: struct.pack(">I", len(b)) + k + b + struct.pack(">I", zlib.crc32(k + b)); row = b"\0" + bytes(rgb) * size
    return b"\x89PNG\r\n\x1a\n" + part(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 2, 0, 0, 0)) + part(b"IDAT", zlib.compress(row * size)) + part(b"IEND", b"")
def ico(*pics):
    at, head, body = 6 + 16 * len(pics), struct.pack("<HHH", 0, 1, len(pics)), b""
    for s, b in pics: head += struct.pack("<BBBBHHII", s, s, 0, 0, 1, 32, len(b), at + len(body)); body += b
    return head + body
RED, BLUE, GREEN = (200, 0, 0), (0, 0, 200), (0, 200, 0)
give = lambda kind, b, code=200: lambda h: (code, {"Content-Type": kind}, b)
page = lambda t, icon="": f"<!doctype html><title>{t}</title>{icon}<h1>{t}</h1>"
PAGES = {"/": page("png", "<link rel=icon href=/i.png>"), "/svg": page("svg", "<link rel=icon type=image/svg+xml href=/i.svg>"), "/ico": page("ico"), "/none": page("none", "<link rel=icon href=/missing.png>"), "/late": page("late", "<script>setTimeout(()=>{const l=document.createElement('link');l.rel='icon';l.href='/slow.png';document.head.append(l)},1500)</script><link rel=icon href=/missing.png>"),
    "/i.png": give("image/png", png(32, RED)), "/i.svg": give("image/svg+xml", b"<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 9 9'><rect width='9' height='9' fill='#00c800'/></svg>"),
    "/favicon.ico": give("image/x-icon", ico((16, png(16, BLUE)), (32, png(32, BLUE)))), "/slow.png": give("image/png", png(32, GREEN)), "/missing.png": give("text/plain", b"no", 404)}
COLOUR = """const colour = async img => { if (!img || img.hidden) return 'none'; await until(() => img.complete, 3000); if (!img.naturalWidth) return 'broken'; const c = document.createElementNS('http://www.w3.org/1999/xhtml', 'canvas'); c.width = c.height = 8; const g = c.getContext('2d'); g.drawImage(img, 0, 0, 8, 8); const [r, gr, b] = g.getImageData(4, 4, 1, 1).data; return r > 150 && gr < 60 ? 'red' : b > 150 && r < 60 ? 'blue' : gr > 150 && r < 60 ? 'green' : [r, gr, b].join() }
const of = t => colour(t.row.querySelector('img')); """
d = Desk(PAGES, probe=STEER, prefs={"traevl.settings": json.dumps({"welcomed": True, "startWith": "tabs"})})
try:
    d.js("await until(() => title() === 'png'); return 1", 30)
    def see(path, wait=1800): return d.js(COLOUR + f"await show('{path}'); await sleep({wait}); return of(Tabs.active)")
    r = d.js(COLOUR + "await until(() => Tabs.active.icon); return of(Tabs.active)"); ok("PNG", r == "red", r)
    r = see("/svg"); ok("SVG", r == "green", r)
    r = see("/ico"); ok("the plain /favicon.ico, in two sizes", r == "blue", r)
    r = see("/none", 2500); ok("a site without one doesn't keep the one before", r == "none", r)
    r = see("/late", 3500); ok("one that comes later", r == "green", r)
    r = d.js(COLOUR + """await show('/ico'); await sleep(1500); const i = document.createElementNS('http://www.w3.org/1999/xhtml', 'img'); i.src = 'page-icon:' + base + '/ico'; document.documentElement.append(i); await until(() => i.complete); const c = await colour(i); i.remove(); return c"""); ok("kept for the history and bookmarks", r == "blue", r)
    r = d.js(COLOUR + """openWindow({ private: true, urls: [base + '/'] }); const w = await until(() => [...Services.wm.getEnumerator('navigator:browser')].find(w => w !== window && w.Tabs?.active?.icon), 8000); if (!w) return 'no icon'; const c = await colour(w.Tabs.active.row.querySelector('img')); w.close(); return c"""); ok("in a private window", r == "red", r)
    r = d.js(COLOUR + """Tabs.go(base + '/', Tabs.active); await sleep(1500); const t = Tabs.add(base + '/ico'); await sleep(2000); Tabs.sleep?.(Tabs.all[0]); const s = Tabs.state().tabs.map(t => t.icon.slice(0, 14)); return s"""); ok("remembered with the tab", isinstance(r, list) and len(r) == 2 and all(x.startswith("data:image/") for x in r), r)
    for l in dict.fromkeys(d.errors()): print("  said:", l[:260])
finally: d.close()
sys.exit(bad)

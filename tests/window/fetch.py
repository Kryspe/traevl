"""What the toolbar says about downloads: how much, how fast and how long, for one, for several, paused, and of unknown size."""
import re
from common import *
MB = 1_000_000
def slowly(size, known, name):
    def send(h, b):
        h.send_response(200); h.send_header("Content-Type", "application/zip"); h.send_header("Content-Disposition", f"attachment; filename={name}")
        if known: h.send_header("Content-Length", str(size))
        h.end_headers()
        try:
            for _ in range(size // (MB // 5)): h.wfile.write(b"x" * (MB // 5)); time.sleep(0.1)     # 2 MB a second
        except OSError: pass     # cancelled
    return send
s = Site({"/": "<title>Files</title><body style='background:#ace'>", "/one": slowly(16 * MB, True, "one.zip"), "/two": slowly(40 * MB, True, "two.zip"), "/some": slowly(16 * MB, False, "some.zip")})
base = f"http://localhost:{s.port}"; r = Rig(82, settings={"welcomed": True, "downloadFolder": str(HOLD / "d82/down")})
def bar(name):
    """The words at the right end of the toolbar."""
    r.shot(name); return " ".join(subprocess.run(f"magick '{r.dir}/{name}.png' -crop 520x44+760+4 +repage -colorspace gray -negate -resize 400% png:- | tesseract - - --psm 7", shell=True, capture_output=True, text=True).stdout.split())
share = lambda text: int((re.search(r"(\d+) ?%", text) or [0, -1])[1])
speed = lambda text: int(re.sub(r"\D", "", (re.search(r"(\d+[^\d\sMB]?\d) ?MB/s", text) or [0, "0"])[1])) / 10     # one decimal, whose point is easily missed
try:
    r.start(base + "/"); quiet = bar("0-quiet"); ok("nothing is said without a download", "%" not in quiet and "MB" not in quiet, quiet)
    addr(r, base + "/one", 3.2); first = bar("1-one"); time.sleep(2); later = bar("2-later")
    ok("the share grows", 10 < share(first) < share(later) < 95, (first, later)); ok("the speed is right", 1.3 < speed(first) < 2.4 and 1.3 < speed(later) < 2.4, (first, later)); ok("the time left is told", "left" in first and "left" in later, (first, later))
    ok("it ends by itself", r.wait(lambda: (r.dir / "down/one.zip").exists() and (r.dir / "down/one.zip").stat().st_size == 16 * MB, 8)); time.sleep(1.2); after = bar("3-after"); ok("and then nothing is said any more", "%" not in after and "MB" not in after, after)
    addr(r, base + "/some", 3); unknown = bar("4-unknown"); ok("without a size there is the amount and the speed, and no guess", "%" not in unknown and "left" not in unknown and speed(unknown) > 1.3 and unknown.count("MB") == 2, unknown)
    addr(r, base + "/two", 2.5); both = bar("5-both"); ok("several are counted together", "2" in both and speed(both) > 2.4, both)
    r.key("ctrl+shift+y", 0.8); r.shot("6-page"); done(r)
finally: r.stop()

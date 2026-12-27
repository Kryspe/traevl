import sys
from rig import *
results = []
def ok(name, good, note=""): results.append(good); print(("ok    " if good else "FAIL  ") + name + (f"   [{str(note)[:300]}]" if note and not good else ""), flush=True)
def done(r):
    bad = [l for l in r.log().splitlines() if ("qrc:" in l and "is deprecated" not in l) or "qml: agent:" in l or "Error" in l and "portal" not in l and "geoclue" not in l]
    ok("no interface errors", not bad, bad[:4])
    print(f"{sum(map(bool, results))}/{len(results)}", flush=True)
def said(r):
    """What the message at the bottom says, read in two ways: over a dark page and over a white one."""
    r.shot("said"); read = lambda how: subprocess.run(f"magick '{r.dir}/said.png' -crop 1040x66+240+722 +repage -colorspace gray {how} -resize 300% png:- | tesseract - - --psm 6", shell=True, capture_output=True, text=True, timeout=20).stdout
    return " ".join((read("-auto-level -negate -level 0,60%") + " | " + read("-negate")).split())
def addr(r, text, wait=0.9): r.key("ctrl+l"); r.type(text, True); time.sleep(wait)

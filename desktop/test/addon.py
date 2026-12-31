"""The same extension in our window and in real Firefox: every answer must be the same.   addon.py [gecko|firefox] runs just one."""
import sys, zipfile; import desk; from desk import *
PAGES = {"/": "<title>first</title>first", "/form": "<title>sign in</title><h1>Sign in</h1><input id=u><iframe src=/inner></iframe>", "/inner": "<title>inner</title>inner", "/second": "<title>second</title>second"}
def run(real):
    x = pathlib.Path(tempfile.mkdtemp(prefix="traevl-addon-")) / "check.xpi"
    with zipfile.ZipFile(x, "w") as z: [z.write(f, f.name) for f in (ROOT / "test/addon").iterdir()]
    D = Desk(PAGES, [x], firefox=real)
    try:
        r = D.wait(lambda: next((json.loads(s[2]) for s in D.seen if s[0] == "post" and s[1] == "/addon"), None), 60)
        if not r: print("no answer", *D.said(), *D.errors()[-12:], sep="\n")
        return r or {}
    finally: D.close(); shutil.rmtree(x.parent)
which = sys.argv[1:] or ["firefox", "gecko"]; got = {w: run(w == "firefox") for w in which}
if len(got) == 1: print(json.dumps(got[which[0]], indent=1)); sys.exit()
F, G = got["firefox"], got["gecko"]; bad = 0
for k in [k for k in F if k != "events"]:
    same = F[k] == G.get(k); bad += not same; print("ok   " if same else "FAIL ", k, "" if same else f"\n      Firefox: {json.dumps(F[k])}\n      ours:    {json.dumps(G.get(k))}")
own = lambda x: sorted(e for e in set(x.get("events", [])) if ".test:" not in e)  # Firefox shows the address as the title for a moment
fe, ge = own(F), own(G); bad += fe != ge or not fe
print("ok   " if fe == ge and fe else "FAIL ", "events", "" if fe == ge else f"\n      only Firefox: {sorted(set(fe) - set(ge))}\n      only ours:    {sorted(set(ge) - set(fe))}"); print("everything the same" if not bad else f"{bad} differ"); sys.exit(bad)

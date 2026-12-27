from common import *
which, n = "new", 74
s = Site({f"/{i}": f"<title>Page {i}</title>" + "<p>Some text of a page.</p>" * 400 for i in range(6)})
r = Rig(n, settings={"welcomed": True})
def used():
    a, main = 0, 0
    for pid, cmd in r.mine():
        if "rowser" in cmd or "WebEngine" in cmd or "zygote" in cmd:
            st = dict(l.split(":", 1) for l in open(f"/proc/{pid}/status").read().splitlines()); kb = sum(int(st[k].split()[0]) for k in ("RssAnon", "RssShmem") if k in st); a += kb
            if pid == r.browser.pid: main = sum(int(l.split()[1]) for l in open(f"/proc/{pid}/smaps_rollup") if l.startswith("Pss:"))
    return f"{a // 1024} MB together, main process {main // 1024} MB PSS"
def cpu(): return sum(sum(map(int, open(f"/proc/{p}/stat").read().rsplit(")", 1)[1].split()[11:13])) for p, c in r.mine() if "rowser" in c or "WebEngine" in c)
try:
    r.start(f"http://a.localhost:{s.port}/0"); time.sleep(5); one = used()
    for i in range(1, 6): r.key("ctrl+t"); r.key("ctrl+l"); r.type(f"http://{'abcdef'[i]}.localhost:{s.port}/{i}", True); time.sleep(0.8)
    time.sleep(5); six = used(); a = cpu(); time.sleep(10); print(which, "| one tab:", one, "| six tabs:", six, "| cpu in 10 s idle:", (cpu() - a) * 10, "ms")
    if which == "new": r.key("ctrl+comma"); time.sleep(2); print("  with settings open:", used()); r.key("esc"); time.sleep(3); print("  closed again:", used())
finally: r.stop()

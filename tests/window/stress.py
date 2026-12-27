from common import *
n = int(sys.argv[1]) if len(sys.argv) > 1 else 86
s = Site({f"/{i}": f"<title>Page {i}</title><input value=x>" + "<p>text</p>" * 3000 for i in range(8)}); base = f"http://main.localhost:{s.port}"
r = Rig(n, settings={"welcomed": True, "services": {"openai": {"url": base + "/v1", "on": True, "model": "m"}}})
try:
    r.start(base + "/0"); r.key("ctrl+j")
    for i in range(24):
        addr(r, f"{base}/{i % 8}", 0.25 + (i % 3) * 0.1)
        if i % 4 == 0: r.key("ctrl+j", 0.02); r.key("ctrl+j", 0.1); r.type("hi"); r.key("enter", 0)
        r.key("ctrl+w", 0.03); 
        if i % 2: r.key("ctrl+shift+t", 0.03)
        r.key("ctrl+t", 0.02)
        if r.browser.poll() is not None: break
    ok(f"survives opening and closing tabs quickly ({i + 1} rounds)", r.browser.poll() is None, r.browser.poll())
    done(r)
finally: r.stop()

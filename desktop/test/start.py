"""Does the window come up without complaints, and what does it look like? Usage: start.py [picture.png] [js to run]"""
import sys, json; from desk import Desk
page = "<!doctype html><title>First page</title><link rel=icon href='data:image/svg+xml,<svg xmlns=%22http://www.w3.org/2000/svg%22 viewBox=%220 0 8 8%22><circle cx=%224%22 cy=%224%22 r=%224%22 fill=%22teal%22/></svg>'><h1>Hello</h1><p>Some words to read. <a href=/two>Two</a></p>"
js = sys.argv[2] if len(sys.argv) > 2 else "await new Promise(r => setTimeout(r, 1500)); return { tabs: Tabs.all.map(t => [t.id, t.title, t.url, t.icon.slice(0, 20)]), address: document.getElementById('address').value }"
d = Desk({"/": page, "/two": "<title>Two</title>two"}, probe=js)
try:
    d.wait(lambda: any(s[0] == "post" for s in d.seen), 25)
    print("\n".join(s[2] for s in d.seen if s[0] == "post") or "NO ANSWER")
    if len(sys.argv) > 1 and sys.argv[1]: d.shot(sys.argv[1])
    print("\n".join(l[:400] for l in d.log.read_text(errors="replace").splitlines() if "rror" in l and "GLib" not in l)[:6000])
finally: d.close()

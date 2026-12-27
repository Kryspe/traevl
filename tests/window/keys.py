"""A key for an AI server belongs to that server: it never goes to another one, and a private window doesn't touch it."""
from common import *
asked = []
def models(h, b): asked.append((h.headers["Host"].split(".")[0], h.headers.get("Authorization"))); h.send_response(200); h.end_headers(); h.wfile.write(b'{"data": [{"id": "small"}, {"id": "big"}]}')
s = Site({"/v1/models": models}); one, two = (f"http://{n}.localhost:{s.port}/v1" for n in ("one", "two"))
r = Rig(50, keyring=True, settings={"welcomed": True})
look = lambda url: subprocess.run(["secret-tool", "lookup", "application", "browser", "service", "custom " + url[:-3]], env=r.env, capture_output=True, text=True).stdout.strip()
low = 0   # a private window has one more line at the top
def address(url): r.click(800, 281 + low); r.key("ctrl+a"); r.type(url); r.key("tab", 0.5)
def card(): r.key("ctrl+comma"); r.type("another server"); time.sleep(0.5); r.click(800, 205 + low); time.sleep(0.8)
try:
    r.start(); card(); address(one); r.type("sk-one"); address(two); r.shot("1-moved"); r.click(573, 400, pause=1)
    ok("a key that was typed for one server doesn't go to the next", asked == [("two", None)], asked)
    r.key("esc"); card(); r.shot("2-again"); address(two + "/"); address(two); r.click(800, 352); r.type("sk-two", True); time.sleep(1); r.shot("2-saved"); ok("it is used and kept for its own", asked[-1] == ("two", "Bearer sk-two") and look(two) == "sk-two", (asked, look(two)))
    address(one); r.shot("3-one"); r.click(573, 400, pause=1); ok("another address starts without a key", asked[-1] == ("one", None), asked); address(two); time.sleep(0.5); r.shot("3-back"); r.click(573, 400, pause=1); ok("and the way back finds it again", asked[-1] == ("two", "Bearer sk-two"), asked)
    r.key("esc"); time.sleep(0.6); r.key("ctrl+shift+p", 3); low = 28; card(); r.shot("4-private"); r.click(1180, 380, pause=0.8); r.shot("4-changed"); address(one); r.click(800, 380); r.type("sk-private", True); time.sleep(0.8); r.shot("4-own")
    ok("a private window uses its own key", asked[-1] == ("one", "Bearer sk-private"), asked); ok("and leaves the keyring alone", (look(two), look(one)) == ("sk-two", ""), (look(two), look(one))); r.key("ctrl+q", 1.5); r.key("ctrl+q", 1); done(r)
finally: r.stop()

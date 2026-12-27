"""Things that must not go wrong on a normal day: an old ref, a called-off order, a half-written page, two windows."""
import re, socket
from agent import Mcp
from common import *
def slow(h, b): time.sleep(1); h.send_response(200); h.end_headers()
s = Site({"/shop": "<title>Shop</title><button>Add to cart</button><a href=/pay target=_blank>Pay now</a>", "/write": "<title>0</title><textarea id=t autofocus style='width:900px;height:500px' oninput=\"document.title=this.value\"></textarea><script>let gone=0;onblur=t.onblur=()=>document.title='left '+ ++gone</script>", "/a": "<title>A</title>a", "/b": "<title>B</title>b", "/c": "<title>C</title>c",
          "/pay": "<title>Pay</title><button onclick=\"document.title='ORDERED'\">Place order</button>",
          "/form": "<title>Form</title><form action=/sent><textarea id=t aria-label=Message></textarea><button>Send</button></form><div contenteditable id=e aria-label=Editor></div>", "/sent": "<title>Sent</title>",
          "/frames": lambda h, b: (h.send_response(200), h.send_header("Content-Type", "text/html"), h.end_headers(), h.wfile.write(f"<title>Frames</title><h1>outer</h1><iframe src='http://card.localhost:{s.port}/card' width=400 height=60></iframe><iframe srcdoc='<div contenteditable aria-label=Editor>old</div>'></iframe><script>onmessage = e => document.title = e.data</script>".encode())),
          "/card": "<input placeholder='Card number' oninput=\"parent.postMessage(this.value, '*')\">",
          "/menu": "<title>Menu</title><style>#m div{display:none}#m:hover div{display:block}</style><div id=m style='width:200px;height:60px'>Menu<div>Hidden choice</div></div><br><br><br><button id=b onclick=\"document.title=event.isTrusted?'real':'fake'\">Only real</button>",
          "/tick": "<title>0</title><script>setInterval(() => document.title++, 500)</script>",
          "/dirty": "<title>Dirty</title><textarea id=t style='width:900px;height:500px'></textarea><script>onbeforeunload = e => { if (t.value) e.preventDefault() }</script>"})
free = socket.socket(); free.bind(("127.0.0.1", 0)); port = free.getsockname()[1]; free.close()
base = f"http://main.localhost:{s.port}"
r = Rig(47, settings={"welcomed": True, "agentAsk": "never"}); mcp = None
session = lambda: (r.dir / "data/traevl/session.json").read_text()
def ref(text, name):
    m = re.search(r"\[([a-z]{4}\d+)\][^\n]*" + name, text)
    if not m: print("no", name, "in:", text[:900], flush=True)
    return m.group(1)
def send(tool, **args): mcp.n += 1; mcp.say({"id": mcp.n, "method": "tools/call", "params": {"name": tool, "arguments": args}}); return mcp.n
def answers(n, seconds=6):
    got = {}
    def read():
        while len(got) < n: m = json.loads(mcp.p.stdout.readline()); got.update({m["id"]: m} if "id" in m else {})
    t = threading.Thread(target=read, daemon=True); t.start(); t.join(seconds); return got
try:
    Mcp(r, port).p.stdin.close(); time.sleep(0.5)   # prepares the folder
    r.start(base + "/a"); mcp = Mcp(r, port); r.wait(lambda: "Trævl" in mcp("browsers"), 14)
    old = ref(mcp("open", url=base + "/shop") + mcp("snapshot"), "Add to cart"); mcp("navigate", url=base + "/pay", tabId=mcp.json("tabs")[0]["id"])
    got = mcp("click", ref=old); ok("a ref from the page before hits nothing", "stale" in got and mcp.json("tabs")[0]["title"] == "Pay", got)
    mcp("navigate", url=base + "/form", tabId=mcp.json("tabs")[0]["id"]); snap = mcp("snapshot"); mcp("type", ref=ref(snap, "Message"), text="one"); mcp("press", ref=ref(snap, "Message"), key="Enter"); mcp("press", key="Shift+Enter")
    got = mcp("eval", code="t.value"); ok("Enter begins a new line in a message", got == "one\n\n", got); mcp("type", ref=ref(snap, "Editor"), text="x"); mcp("press", ref=ref(snap, "Editor"), key="Enter"); got = mcp("eval", code="e.innerHTML"); ok("and in an editor", "<br>" in got, got)
    got = mcp("type", ref=ref(snap, "Message"), text="all", submit=True); ok("submit still sends it", '"title": "Sent"' in got, got)
    mcp("navigate", url=base + "/frames", tabId=mcp.json("tabs")[0]["id"]); time.sleep(0.5); snap = mcp("snapshot"); ok("parts from other sites are read", "Card number" in snap and "from card.localhost" in snap, snap)
    got = mcp("type", ref=ref(snap, "Card number"), text="4242"); ok("and filled in", mcp.json("tabs")[0]["title"] == "4242", got); got = mcp("type", ref=ref(snap, "Editor"), text="new words"); ok("an editor in a frame too", "new words" in mcp("snapshot"), got)
    got = mcp("snapshot", find="card number"); ok("they are searched", "Card number" in got, got)
    mcp("navigate", url=base + "/menu", tabId=mcp.json("tabs")[0]["id"]); got = mcp("hover", selector="#m"); ok("a menu opens under a real pointer", "Hidden choice" in got + mcp("snapshot"), got)
    r.key("ctrl+t"); addr(r, base + "/write"); r.click(600, 400); r.type("I type "); mcp("click", selector="#b"); fake = mcp.json("tabs")[0]["title"]; got = mcp("trusted_click", selector="#b"); ok("a real click", (fake, mcp.json("tabs")[0]["title"]) == ("fake", "real"), (fake, got)); mcp("trusted_click", selector="#b"); r.type("on"); time.sleep(2.8); r.shot("1-typing"); ok("and the user goes on writing", "I type on" in session() and "left" not in session(), session())
    got = mcp("open", url="http://main.localhost:1/"); ok("a page that doesn't load is no success", "couldn't be loaded" in got, got)
    got = mcp("open", url=base + "/shop"); here = json.loads(got[:got.index("\n}") + 2])["id"]; got = mcp("steps", tabId=here, steps=[{"do": "click", "text": "Pay now"}, {"do": "click", "text": "Add to cart"}]); ok("a batch stops where a new tab opens", "opened tab" in got and "Pay" in got and "FAILED" in got, got)
    # the user holds the agent, the agent calls its order off, the user lets go
    pay = next(t["id"] for t in mcp.json("tabs") if t["title"] == "Pay"); got = mcp("activate", tabId=pay); time.sleep(0.8); r.shot("2-bar"); ok("an agent can only ask to be looked at", "was asked to look" in got and "I type on" in session(), got); r.click(848, 754, pause=0.8); r.click(1128, 78); r.shot("2-held"); n = send("click", tabId=pay, text="Place order"); time.sleep(0.8)
    mcp.say({"method": "notifications/cancelled", "params": {"requestId": n}}); time.sleep(0.5); r.click(1128, 78); time.sleep(0.8); got = mcp("tabs"); ok("what was called off doesn't happen later", "ORDERED" not in got and '"title": "Pay"' in got, got)
    ids = [send("ask_user", question=q) for q in ("First?", "Second?")]; time.sleep(1); r.shot("3-question"); r.click(500, 143); r.type("one", True); time.sleep(0.5); r.shot("3-next"); r.click(500, 143); r.type("two", True)
    got = answers(2); ok("two questions both get their answer", len(got) == 2 and "one" in str(got[ids[0]]) and "two" in str(got[ids[1]]), got)
    r.key("ctrl+t"); [addr(r, base + p) for p in ("/a", "/b", "/c")]; got = mcp("history", action="delete"); ok("deleting needs an address", "needs the url" in got, got); mcp("history", action="delete", url=base + "/b")
    r.key("alt+Left", 1); got = [p for p in s.paths() if p in ("/a", "/b", "/c")]; ok("Back skips the deleted page and keeps the rest", got[-1] == "/a", got)
    r.key("ctrl+t"); addr(r, base + "/tick"); r.key("ctrl+t"); addr(r, base + "/c"); r.key("ctrl+shift+Tab", 0.2); time.sleep(3.5); ok("a page that never rests doesn't keep the tabs from being saved", session().count("/tick") and session().count('/c"'), session())
    # something is written on a page
    r.key("ctrl+t"); addr(r, base + "/dirty"); r.click(600, 300); r.type("my essay"); r.key("ctrl+w", 0.8); r.shot("4-stays"); time.sleep(2); ok("a page with something unsaved doesn't just close", "/dirty" in session()); r.key("ctrl+t"); addr(r, base + "/b"); r.key("ctrl+q", 1.5); r.shot("5-stays"); ok("nor does the browser", r.browser.poll() is None)
    r.key("ctrl+t"); addr(r, base + "/a"); time.sleep(1.8); more = session().count('"url"'); r.key("ctrl+w", 0.25); time.sleep(1.8); ok("a page with nothing to lose closes at once", session().count('"url"') == more - 1, (more, session()))
    r.key("ctrl+shift+p", 3); r.shot("6-private"); (r.dir / "config/traevl/settings.json").write_text('{"welcomed": true, "zoom": 125}'); before = (r.dir / "data/traevl/history.json").read_text(); kept = lambda: {p.name: p.read_bytes() for p in (r.dir / "data/traevl").glob("*.json") if p.name not in ("session.json", "history.json")}; files = kept(); r.key("ctrl+comma"); r.type("sign out"); time.sleep(0.6); r.shot("6-delete"); say = lambda: tuple(r.x.screen().root.get_image(560, 754, 1, 1, X.ZPixmap, 0xffffffff).data[:3]) != (0, 0, 0)
    r.click(990, 255, pause=0.8); r.shot("6-asked"); asked = say(); r.click(900, 754, pause=1); did = not say()
    r.shot("6-after"); r.key("ctrl+q", 2); after = (r.dir / "data/traevl/history.json").read_text(); ok("deleting everything in a private window changes nothing of the normal one", asked and did and r.saved().get("zoom") == 125 and all(h["url"] in after for h in json.loads(before)) and not (r.dir / "data/traevl/forget-sites").exists() and kept() == files, (asked, did, r.saved(), [n for n in files if kept().get(n) != files[n]]))
    # two pages object: the user hears of both and decides once. A tab that closes at the same moment holds nothing up
    r.key("ctrl+t"); addr(r, base + "/dirty"); r.click(600, 300); r.type("my letter"); r.key("ctrl+t"); addr(r, base + "/a"); r.key("ctrl+w", 0); r.key("ctrl+q", 4.5); r.shot("7-asked"); alive = r.browser.poll() is None
    r.click(882, 755, pause=4); ok("closing everything waits for one yes to all of them", alive and r.browser.poll() is not None); done(r)
finally:
    if mcp: mcp.p.kill()
    r.stop()

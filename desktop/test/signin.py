"""Signing in to a site with an account from elsewhere: a window of the other site opens, answers the page that opened it, and closes. In every way sites do it."""
from desk import *
bad = 0
def ok(what, good, more=""):
    global bad; bad += good is not True; print("ok   " if good is True else "WRONG", what, "" if good is True else "  " + str(more or good)[:500], flush=True)
B = "<style>*{margin:0}button,iframe{position:absolute;left:20px;width:200px;height:40px;border:0}</style>"
def site(h):
    a = f"http://accounts.test:{h.server.server_address[1]}"
    return 200, {"Content-Type": "text/html", **({"Cross-Origin-Opener-Policy": "same-origin-allow-popups"} if "coop" in h.path else {})}, f"""<!doctype html><title>front</title>{B}
<button style='top:20px' onclick="w=window.open('{a}/auth','g','width=500,height=600,popup');watch()">window</button>
<button style='top:80px' onclick="w=window.open('','g2','width=500,height=600');w.location='{a}/auth';watch()">empty first</button>
<button style='top:140px' onclick="fetch('/wait').then(()=>{{w=window.open('{a}/auth','_blank','width=500,height=600');watch()}})">after asking</button>
<button style='top:200px' onclick="w=window.open('{a}/auth?back='+encodeURIComponent(location.origin+'/back'),'g3','width=500,height=600');watch()">comes back</button>
<iframe src='{a}/button' style='top:260px' allow='identity-credentials-get'></iframe>
<button style='top:320px' onclick="w=window.open('{a}/auth','_blank');watch()">tab</button>
<script>let w;got=[];const show=()=>document.title='front '+got.join('|');addEventListener('message',e=>{{got.push('said '+e.data);show()}});done=x=>{{got.push('called '+x);show()}}
function watch(){{const t=setInterval(()=>{{if(w.closed){{clearInterval(t);got.push('closed');show()}}}},100)}}</script>""".encode()
PAGES = {"/": site, "/coop": site, "/wait": "<p>",
    "/auth": f"<!doctype html><title>choose</title>{B}<button style='top:20px' onclick=\"location='/pass'+location.search\">me</button>",
    "/pass": lambda h: (200, {"Content-Type": "text/html", "Set-Cookie": "who=me; Path=/"}, b"<!doctype html><title>pass</title><script>const b=new URLSearchParams(location.search).get('back');setTimeout(()=>{if(b)location=b;else{opener?opener.postMessage('token','*'):document.title='nobody opened me';close()}},300)</script>"),
    "/back": "<!doctype html><title>back</title><script>opener?opener.done('token'):document.title='nobody opened me';close()</script>",
    "/button": f"<!doctype html>{B}<button style='top:0;left:0' onclick=\"window.open('/auth','_blank','width=500,height=600')\">in a frame</button><script>addEventListener('message',e=>parent.postMessage('frame '+e.data,'*'))</script>"}
d = Desk(PAGES, probe=STEER, prefs={"traevl.settings": json.dumps({"welcomed": True}), "network.dns.localDomains": "news.test,accounts.test"})
RUN = """await show('%s'); await until(() => title() === 'front'); await sleep(400); %s; const p = await until(() => Tabs.all.length > 1 && title() === 'choose' && Tabs.active, 5000); if (!p) return ['no window', Tabs.all.map(t => t.title), $$('.asks').map(x => x.textContent)]
await sleep(300); click(60, 40); await until(() => Tabs.all.length === 1 && /said|called/.test(title()), 6000); await sleep(300); const r = [Tabs.all.map(t => t.title)]; for (const t of Tabs.all.slice(1)) Tabs.close(t); return r"""
try:
    d.js("await until(() => title() === 'front'); return 1", 30)
    for path in ("/", "/coop"):
        for y, name, want in ((40, "a window", "said token"), (100, "an empty window first", "said token"), (160, "a window after a moment", "said token"), (220, "the window comes back to the site", "called token"), (0, "the button is in a frame", "said frame token"), (340, "a tab", "said token")):
            r = d.js(RUN % (path, f'click(60, {y})' if y else 'Tabs.active.linkedBrowser.focus(); for (let i = 0; i < 5; i++) { key("VK_TAB"); await sleep(120) } key("VK_RETURN")'), 25); ok(f"{name}{' (guarded page)' if path != '/' else ''}", isinstance(r, list) and len(r) == 1 and len(r[0]) == 1 and want in r[0][0], r)
    for l in dict.fromkeys(l for l in d.errors() if "getMIMEType" not in l): print("  said:", l[:300])
finally: d.close()
sys.exit(bad)

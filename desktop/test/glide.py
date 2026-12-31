"""Scrolling on a 240 Hz screen: a strong swipe on the touchpad is drawn at the full pace until the page stands still, and then the pace goes down."""
import os; os.environ["DESK_HZ"] = "240"
from desk import *
page = "<title>h</title><style>body{margin:0;background:#111}article{height:560px;margin:16px;background:linear-gradient(teal,#222)}</style>" + "<article>x</article>" * 400 + """<script>const l=[];let y=0;const f=()=>{const n=scrollY;l.push([performance.now(),n]);y=n;requestAnimationFrame(f)};requestAnimationFrame(f)
onkeydown=()=>{let m=l.length-1;while(m&&l[m][1]===l[m-1][1])m--;let a=0;while(a<m&&l[a][1]===l[a+1][1])a++;const r=[];for(let t=l[a][0];t<l[m][0];t+=250){const n=l.filter(x=>x[0]>=t&&x[0]<t+250);r.push([n.length*4,Math.abs(n.at(-1)[1]-n[0][1])])}fetch('/glide',{method:'POST',body:JSON.stringify(r)})}</script>"""
d = Desk({"/": page}, probe=STEER, prefs={"traevl.settings": json.dumps({"welcomed": True, "shield": False})}); bad = 0
def ok(name, good, got=""):
    global bad; bad += not good; print("ok   " if good else "WRONG", name, "" if good else got)
try:
    pace = "Services.prefs.getIntPref('layout.frame_rate')"
    before, during = d.js("""await until(() => title() === "h"); await sleep(3000); const r = [%s], u = window.windowUtils, U = Ci.nsIDOMWindowUtils, x = (window.mozInnerScreenX + 700) * devicePixelRatio, y = (window.mozInnerScreenY + 500) * devicePixelRatio, pan = p => new Promise(done => u.sendNativeTouchpadPan(p, x, y, 0, p === U.PHASE_END ? 0 : 25, 0, done))
        await pan(U.PHASE_BEGIN); for (let i = 0; i < 25; i++) { pan(U.PHASE_UPDATE); await sleep(8) } await pan(U.PHASE_END); await sleep(3000); r.push(%s); await sleep(1500); Tabs.active.linkedBrowser.focus(); key("x"); return r""" % (pace, pace), 25)
    ran = json.loads(d.wait(lambda: next((s[2] for s in d.seen if s[0] == "post" and s[1] == "/glide"), None)) or "[]")
    ok("a page that isn't touched is drawn 60 times a second", before == 60, before); ok("still at the full pace 3 s after a swipe", during == 240, during)
    seen = [n for n, px in ran[:-1] if px > 60]; ok("the whole glide is smooth", len(seen) > 6 and min(seen) >= 200, ran)
    ok("and the pace goes down when it is over", d.js("await until(() => %s === 60, 7000); return %s" % (pace, pace)) == 60)
finally: d.close()
sys.exit(bool(bad))

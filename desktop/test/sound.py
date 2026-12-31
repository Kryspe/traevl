"""The speaker sign and muting, with a sound server of its own that has no hardware, so nothing is heard."""
from desk import *
def silent(d):
    """PipeWire in the test's own runtime folder with one pretended speaker. The manager may not look for real devices."""
    c = d.d / "config"; (c / "pipewire/pipewire.conf.d").mkdir(parents=True); (c / "wireplumber/wireplumber.conf.d").mkdir(parents=True)
    (c / "pipewire/pipewire.conf.d/a.conf").write_text('context.objects = [ { factory = adapter args = { factory.name = support.null-audio-sink node.name = quiet media.class = Audio/Sink object.linger = true audio.position = [ FL FR ] monitor.channel-volumes = true } } ]')
    (c / "wireplumber/wireplumber.conf.d/a.conf").write_text("wireplumber.profiles = { main = { hardware.audio = disabled hardware.bluetooth = disabled hardware.video-capture = disabled monitor.alsa = disabled monitor.bluez = disabled monitor.v4l2 = disabled monitor.libcamera = disabled } }")
    return [subprocess.Popen([x], env=d.env, stdout=open(d.d / "sound.log", "a"), stderr=subprocess.STDOUT) for x in ("pipewire", "wireplumber", "pipewire-pulse") if not time.sleep(0.4)]
SONG = "<title>Song</title><button style='position:fixed;inset:0' onclick=\"const a = new AudioContext(), o = a.createOscillator(), g = a.createGain(); g.gain.value = .05; o.connect(g).connect(a.destination); o.start(); window.a = a; document.title = 'plays'\">Play</button>"
bad = 0
def ok(what, good, more=""):
    global bad; bad += good is not True; print("ok   " if good is True else "WRONG", what, "" if good is True else "  " + str(more or good)[:400], flush=True)
d = Desk({"/": SONG, "/other": SONG}, probe=STEER, prefs={"traevl.settings": json.dumps({"welcomed": True})})
sound = silent(d); SIGN = "const s = Tabs.active.row.children[3]; "
try:
    ok("a silent page has no sign", d.js(SIGN + "await until(() => title() === 'Song'); return s.hidden", 30))
    ok("a page that plays has one", d.js(SIGN + "click(300, 300); await until(() => !s.hidden); return !s.hidden && Tabs.active.sound && Tabs.works(Tabs.active)"), d.js("const c = Tabs.active.linkedBrowser.browsingContext.mediaController; return [title(), c.isAudible, c.isActive, c.isPlaying]"))
    ok("the sign mutes it", d.js(SIGN + "s.click(); await sleep(200); return Tabs.active.muted && Tabs.active.linkedBrowser.browsingContext.mediaController.isMuted && !s.hidden"))
    ok("it stays muted on another site", d.js(f"await show('http://localhost:{d.port}/other'); await sleep(300); return Tabs.active.muted && Tabs.active.linkedBrowser.browsingContext.mediaController.isMuted"))
    ok("and can be heard again", d.js(SIGN + "s.click(); await sleep(200); return !Tabs.active.muted && !Tabs.active.linkedBrowser.browsingContext.mediaController.isMuted"))
    ok("the sign goes when the page falls silent", d.js(SIGN + "click(300, 300); await until(() => !s.hidden); const on = !s.hidden; await show('/'); await until(() => s.hidden); return on && s.hidden"))
    for l in dict.fromkeys(d.errors()): print("  said:", l[:300])
finally: [p.kill() for p in sound]; [p.wait() for p in sound]; d.close()
sys.exit(bad)

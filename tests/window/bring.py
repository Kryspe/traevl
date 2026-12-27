"""Bookmarks and history from another browser that is running at the moment."""
from common import *
import sqlite3
r = Rig(93, settings={"welcomed": True}); wolf = r.dir / "home/.config/librewolf/librewolf/ab12.default-default"; wolf.mkdir(parents=True)
db = sqlite3.connect(wolf / "places.sqlite", isolation_level=None); db.executescript("""PRAGMA journal_mode=WAL; PRAGMA wal_autocheckpoint=0;
CREATE TABLE moz_places(id INTEGER PRIMARY KEY, url, title, hidden DEFAULT 0, last_visit_date);
CREATE TABLE moz_bookmarks(id INTEGER PRIMARY KEY, type, fk, parent, position, title, guid);
INSERT INTO moz_places VALUES(1,'https://a.example/','First',0,1766700000000000),(2,'https://b.example/','Second',0,1766700001000000);
INSERT INTO moz_bookmarks VALUES(1,2,NULL,0,0,'','root________'),(3,2,NULL,1,1,'toolbar','toolbar_____'),(4,2,NULL,3,0,'School','x2'),(5,1,1,4,0,'A page','x3');
BEGIN EXCLUSIVE;""")
data = r.dir / "data/browser"; read = lambda name: json.loads((data / name).read_text()) if (data / name).exists() else []
state = lambda: {f.name: f.read_bytes() for f in wolf.iterdir() if f.name != "places.sqlite-shm"}
try:
    before = state(); r.start(); time.sleep(0.6); r.key("ctrl+comma"); r.type("another browser"); time.sleep(0.6); r.shot("1-settings")
    r.click(*map(int, os.environ.get("AT", "620,240").split(","))); time.sleep(1.2); r.shot("2-brought")
    ok("bookmarks come with folders", [(m["url"], m["title"], m["folder"]) for m in read("bookmarks.json")] == [("https://a.example/", "A page", "School")], read("bookmarks.json"))
    ok("history comes too", r.wait(lambda: [h["title"] for h in read("history.json")] == ["Second", "First"], 5), read("history.json"))
    ok("the other browser's files are as before", state() == before); ok("no copy is left", not list((r.dir / "cache/browser").glob("bring*")))
    r.click(870, 755); time.sleep(0.3); ok("Undo takes both away", r.wait(lambda: not read("bookmarks.json") and not read("history.json"), 5), (read("bookmarks.json"), read("history.json")))
    r.click(1124, 148); time.sleep(0.4); r.shot("2-menu"); r.click(1040, 192); time.sleep(0.6); r.shot("2-again")
    ok("the Import button brings them too", r.wait(lambda: len(read("bookmarks.json")) == 1 and len(read("history.json")) == 2, 5), read("bookmarks.json"))
    r.click(1124, 148); time.sleep(0.4); r.click(1040, 192); time.sleep(0.6); r.shot("2-twice"); ok("a second time adds nothing", len(read("bookmarks.json")) == 1)
    r.key("ctrl+q", 1); r.browser.wait(8)
    r.settings({}); r.start(); time.sleep(0.8); r.shot("3-welcome"); r.key("ctrl+q", 1)
    done(r)
finally: r.stop(); db.close()

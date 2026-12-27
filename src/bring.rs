//! Bookmarks and history straight from the profiles of other browsers. Their files are only copied, never changed.

use crate::ai::{find_program, helper};
use crate::store::cache_dir;
use serde_json::{json, Value};
use std::os::unix::fs::DirBuilderExt;
use std::path::Path;
use std::process::Stdio;
use std::time::SystemTime;
use std::fs;

/// Where each browser keeps its profiles, from the home folder.
const PLACES: &[(&str, &str)] = &[
    ("Firefox", ".mozilla/firefox"), ("Firefox", ".config/mozilla/firefox"),
    ("Firefox", ".var/app/org.mozilla.firefox/.mozilla/firefox"), ("Firefox", "snap/firefox/common/.mozilla/firefox"),
    ("LibreWolf", ".librewolf"), ("LibreWolf", ".config/librewolf/librewolf"), ("LibreWolf", ".var/app/io.gitlab.librewolf-community/.librewolf"),
    ("Zen", ".zen"), ("Zen", ".config/zen"), ("Zen", ".var/app/app.zen_browser.zen/.zen"),
    ("Floorp", ".floorp"), ("Waterfox", ".waterfox"),
    ("Chrome", ".config/google-chrome"), ("Chrome", ".var/app/com.google.Chrome/config/google-chrome"),
    ("Chromium", ".config/chromium"), ("Chromium", ".var/app/org.chromium.Chromium/config/chromium"),
    ("Brave", ".config/BraveSoftware/Brave-Browser"), ("Brave", ".var/app/com.brave.Browser/config/BraveSoftware/Brave-Browser"),
    ("Edge", ".config/microsoft-edge"), ("Vivaldi", ".config/vivaldi"), ("Opera", ".config/opera"),
];

const FIREFOX_MARKS: &str = "WITH RECURSIVE f(id, path) AS (
    SELECT id, '' FROM moz_bookmarks WHERE guid IN ('menu________', 'toolbar_____', 'unfiled_____', 'mobile______')
    UNION ALL SELECT b.id, f.path || iif(f.path = '', '', ' / ') || ifnull(b.title, '') FROM moz_bookmarks b JOIN f ON b.parent = f.id WHERE b.type = 2)
    SELECT p.url, coalesce(nullif(b.title, ''), nullif(p.title, ''), p.url) AS title, f.path AS folder
    FROM moz_bookmarks b JOIN f ON b.parent = f.id JOIN moz_places p ON p.id = b.fk
    WHERE b.type = 1 AND (p.url LIKE 'http://%' OR p.url LIKE 'https://%') ORDER BY f.path, b.position";
// as many pages as our own history keeps
const FIREFOX_VISITS: &str = "SELECT url, coalesce(nullif(title, ''), url) AS title, last_visit_date / 1000 AS at FROM moz_places
    WHERE hidden = 0 AND last_visit_date > 0 AND (url LIKE 'http://%' OR url LIKE 'https://%') ORDER BY last_visit_date DESC LIMIT 5000";
// Chromium counts microseconds from the year 1601
const CHROMIUM_VISITS: &str = "SELECT url, coalesce(nullif(title, ''), url) AS title, last_visit_time / 1000 - 11644473600000 AS at FROM urls
    WHERE hidden = 0 AND last_visit_time > 0 AND (url LIKE 'http://%' OR url LIKE 'https://%') ORDER BY last_visit_time DESC LIMIT 5000";

/// Profiles with something in them, the last used first: [{name, path}].
pub fn browsers(home: &Path) -> Vec<Value> {
    let used = |profile: &Path| ["places.sqlite", "History", "Bookmarks"].iter()
        .filter_map(|file| fs::metadata(profile.join(file)).ok()?.modified().ok()).max();
    let mut found: Vec<(SystemTime, &str, String)> = Vec::new();
    for (name, root) in PLACES {
        let root = home.join(root);
        // Opera has its only profile right there
        let inside = fs::read_dir(&root).into_iter().flatten().flatten().map(|e| e.path()).filter(|p| !p.ends_with("Guest Profile") && !p.ends_with("System Profile"));
        found.extend(inside.chain([root.clone()]).filter_map(|p| Some((used(&p)?, *name, p.to_str()?.to_string()))));
    }
    found.sort_by(|a, b| b.0.cmp(&a.0));
    let label = |name: &str, path: &str| {
        let own = path.rsplit('/').next().unwrap_or_default();
        let own = own.split_once('.').map_or(own, |(_, after)| after);   // Firefox puts random letters before the name
        if found.iter().filter(|f| f.1 == name).count() > 1 { format!("{name} ({own})") } else { name.to_string() }
    };
    found.iter().map(|(_, name, path)| json!({"name": label(name, path), "path": path})).collect()
}

/// What a profile holds: {marks: [{url, title, folder}], visits: [{url, title, at}], error}.
// shortcut: the window waits for it, well under a second for usual profiles, a thread when someone has a huge one
pub fn bring(profile: &Path) -> Value {
    let firefox = profile.join("places.sqlite");
    let (marks, visits) = if firefox.exists() {
        let mut both = ask(&firefox, &[FIREFOX_MARKS, FIREFOX_VISITS]).unwrap_or_default().into_iter();
        (both.next(), both.next())
    } else {
        let mut marks = Vec::new();
        let file: Value = fs::read(profile.join("Bookmarks")).ok().and_then(|text| serde_json::from_slice(&text).ok()).unwrap_or_default();
        for root in ["bookmark_bar", "other", "synced"] {
            chromium_marks(&file["roots"][root], "", &mut marks);
        }
        let history = profile.join("History");
        (Some(marks), if history.exists() { ask(&history, &[CHROMIUM_VISITS]).and_then(|mut one| one.pop()) } else { Some(Vec::new()) })
    };
    let error = if marks.is_some() && visits.is_some() { "" } else if find_program("sqlite3").is_none() { "To read that browser, install sqlite3 first" }
        else { "Not everything could be read. Close that browser and try again" };
    json!({"marks": marks.unwrap_or_default(), "visits": visits.unwrap_or_default(), "error": error})
}

fn chromium_marks(folder: &Value, path: &str, found: &mut Vec<Value>) {
    for item in folder["children"].as_array().into_iter().flatten() {
        let (name, url) = (item["name"].as_str().unwrap_or_default(), item["url"].as_str().unwrap_or_default());
        if item["type"] == "folder" {
            chromium_marks(item, &if path.is_empty() { name.to_string() } else { format!("{path} / {name}") }, found);
        } else if url.starts_with("http://") || url.starts_with("https://") {
            found.push(json!({"url": url, "title": if name.is_empty() { url } else { name }, "folder": path}));
        }
    }
}

/// Asks a private copy, because a running browser keeps its own file locked.
fn ask(file: &Path, questions: &[&str]) -> Option<Vec<Vec<Value>>> {
    let folder = cache_dir().join(format!("bring-{}", std::process::id()));
    let _ = fs::remove_dir_all(&folder);
    fs::DirBuilder::new().recursive(true).mode(0o700).create(&folder).ok()?;
    let copy = folder.join("copy");
    let answers = fs::copy(file, &copy).ok().and_then(|_| {
        // the latest changes wait in a file next to it
        let _ = fs::copy(format!("{}-wal", file.display()), folder.join("copy-wal"));
        questions.iter().map(|question| {
            let out = helper("sqlite3").args(["-init", "/dev/null", "-json"]).arg(&copy).arg(question).stdin(Stdio::null()).stderr(Stdio::null()).output().ok()?;
            let text = String::from_utf8_lossy(&out.stdout);
            if !out.status.success() { None } else if text.trim().is_empty() { Some(Vec::new()) } else { serde_json::from_str(&text).ok() }
        }).collect()
    });
    let _ = fs::remove_dir_all(&folder);
    answers
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::process::Command;

    #[test]
    fn other_browsers() {
        let home = std::env::temp_dir().join(format!("bring-test-{}", std::process::id()));
        let (wolf, chrome) = (home.join(".config/librewolf/librewolf/ab12.default-default"), home.join(".config/google-chrome/Default"));
        fs::create_dir_all(&wolf).unwrap();
        fs::create_dir_all(&chrome).unwrap();
        let make = |file: &Path, sql: &str| assert!(Command::new("sqlite3").arg(file).arg(sql).status().unwrap().success());
        make(&wolf.join("places.sqlite"), "CREATE TABLE moz_places(id INTEGER PRIMARY KEY, url, title, hidden DEFAULT 0, last_visit_date);
            CREATE TABLE moz_bookmarks(id INTEGER PRIMARY KEY, type, fk, parent, position, title, guid);
            INSERT INTO moz_places VALUES(1,'https://a.cz/','Žába \"1\"',0,1766700000000000),(2,'https://b.cz/',NULL,0,NULL),(3,'place:x','q',0,5),(4,'https://ad.cz/','x',1,1766700000000001);
            INSERT INTO moz_bookmarks VALUES(1,2,NULL,0,0,'','root________'),(2,2,NULL,1,0,'menu','menu________'),(3,2,NULL,1,1,'toolbar','toolbar_____'),(4,2,NULL,1,2,'tags','tags________'),
            (5,1,1,3,0,'','x1'),(6,2,NULL,3,1,'School','x2'),(7,2,NULL,6,0,'Maths','x3'),(8,1,2,7,0,'Bé','x4'),(9,1,3,2,0,'query','x5'),(10,2,NULL,4,0,'tag','x6'),(11,1,2,10,0,NULL,'x7')");
        make(&chrome.join("History"), "CREATE TABLE urls(id, url, title, last_visit_time, hidden); INSERT INTO urls VALUES(1,'https://c.cz/','',13411173600000000,0)");
        fs::write(chrome.join("Bookmarks"), r#"{"roots":{"bookmark_bar":{"type":"folder","name":"Bar","children":[{"type":"url","name":"C","url":"https://c.cz/"},
            {"type":"folder","name":"F","children":[{"type":"folder","name":"G","children":[{"type":"url","name":"","url":"https://d.cz/"},{"type":"url","name":"no","url":"javascript:1"}]}]}]}}}"#).unwrap();
        let before = fs::read(wolf.join("places.sqlite")).unwrap();

        let list = browsers(&home);
        let path = |name: &str| list.iter().find(|b| b["name"] == name).unwrap()["path"].as_str().unwrap().to_string();
        assert_eq!(list.len(), 2);
        let got = bring(Path::new(&path("LibreWolf")));
        assert_eq!(got, json!({"error": "", "visits": [{"url": "https://a.cz/", "title": "Žába \"1\"", "at": 1766700000000_i64}],
            "marks": [{"url": "https://a.cz/", "title": "Žába \"1\"", "folder": ""}, {"url": "https://b.cz/", "title": "Bé", "folder": "School / Maths"}]}));
        assert_eq!(fs::read(wolf.join("places.sqlite")).unwrap(), before);
        let got = bring(Path::new(&path("Chrome")));
        assert_eq!(got["marks"], json!([{"url": "https://c.cz/", "title": "C", "folder": ""}, {"url": "https://d.cz/", "title": "https://d.cz/", "folder": "F / G"}]));
        assert_eq!(got["visits"], json!([{"url": "https://c.cz/", "title": "https://c.cz/", "at": 1766700000000_i64}]));

        // a second profile gets its name, a broken file an explanation
        let other = home.join(".config/librewolf/librewolf/cd34.work");
        fs::create_dir_all(&other).unwrap();
        fs::write(other.join("places.sqlite"), "this is not a database, only words that are long enough to be one, or so it seems to be").unwrap();
        assert!(browsers(&home).iter().any(|b| b["name"] == "LibreWolf (work)"));
        assert_ne!(bring(&other)["error"], "");
        assert!(!cache_dir().join(format!("bring-{}", std::process::id())).exists());
        fs::remove_dir_all(home).unwrap();
    }
}

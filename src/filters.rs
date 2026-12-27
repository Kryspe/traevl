//! uBlock Origin's filter lists on Brave's engine: what to block, what to hide and what to put in its place.

use crate::ai::helper;
use adblock::{Engine, lists::{FilterSet, ParseOptions}, request::Request, resources::{PermissionMask, Resource}};
use base64::{Engine as _, prelude::BASE64_STANDARD};
use serde_json::{Value, json};
use std::collections::HashSet;
use std::hash::{DefaultHasher, Hash, Hasher};
use std::path::PathBuf;
use std::time::Duration;
use std::{fs, thread};

const HOME: &str = "https://ublockorigin.github.io/uAssetsCDN/";
/// What uBlock Origin has on by default, without its 34 MB list of malware addresses.
const ALWAYS: [&str; 7] = ["filters/filters.min.txt", "filters/badware.min.txt", "filters/privacy.min.txt", "filters/unbreak.min.txt",
    "filters/quick-fixes.min.txt", "thirdparties/easylist.txt", "thirdparties/easyprivacy.txt"];
const LOWE: &str = "https://pgl.yoyo.org/adservers/serverlist.php?hostformat=adblockplus&showintro=0&mimetype=plaintext";
const COOKIE_BARS: [&str; 2] = ["thirdparties/easylist-cookies.txt", "filters/annoyances-cookies.txt"];
/// Lists for single languages, as uBlock Origin picks them.
const REGIONS: &[(&str, &str)] = &[
    ("sq", "https://raw.githubusercontent.com/AnXh3L0/blocklist/master/albanian-easylist-addition/Albania.txt"),
    ("ar kab", "https://easylist-downloads.adblockplus.org/Liste_AR.txt"),
    ("bg mk", "https://stanev.org/abp/adblock_bg.txt"),
    ("ug zh", "https://filters.adtidy.org/extension/ublock/filters/224.txt"),
    ("cs sk", "https://raw.githubusercontent.com/tomasko126/easylistczechandslovak/master/filters.txt"),
    ("de dsb hsb lb rm", "https://easylist.to/easylistgermany/easylistgermany.txt"),
    ("et", "https://ubo-et.lepik.io/list.txt"),
    ("fi", "https://raw.githubusercontent.com/finnish-easylist-addition/finnish-easylist-addition/gh-pages/Finland_adb.txt"),
    ("ar br ff fr kab lb oc son", "https://filters.adtidy.org/extension/ublock/filters/16.txt"),
    ("el", "https://www.void.gr/kargig/void-gr-filters.txt"),
    ("bs hr sr", "https://raw.githubusercontent.com/DandelionSprout/adfilt/master/SerboCroatianList.txt"),
    ("hu", "https://cdn.jsdelivr.net/gh/hufilter/hufilter@gh-pages/hufilter-ublock.txt"),
    ("id ms", "https://raw.githubusercontent.com/ABPindo/indonesianadblockrules/master/subscriptions/abpindo.txt"),
    ("as bn gu hi kn ml mr ne pa sat si ta te", "https://easylist-downloads.adblockplus.org/indianlist.txt"),
    ("fa ps tg", "https://cdn.jsdelivr.net/gh/PersianBlocker/PersianBlocker@main/PersianBlocker.txt"),
    ("is", "https://raw.githubusercontent.com/brave/adblock-lists/master/custom/is.txt"),
    ("he", "https://raw.githubusercontent.com/easylist/EasyListHebrew/master/EasyListHebrew.txt"),
    ("fur it lij sc", "https://easylist-downloads.adblockplus.org/easylistitaly.txt"),
    ("ja", "https://filters.adtidy.org/extension/ublock/filters/7.txt"),
    ("ko", "https://cdn.jsdelivr.net/npm/@filteringdev/filterslists-ko@latest/dist/filterslist-uBlockOrigin-classic.txt"),
    ("lt", "https://cdn.jsdelivr.net/gh/EasyList-Lithuania/easylist_lithuania@master/easylistlithuania.txt"),
    ("lv", "https://raw.githubusercontent.com/Latvian-List/adblock-latvian/master/lists/latvian-list.txt"),
    ("mk", "https://raw.githubusercontent.com/DeepSpaceHarbor/Macedonian-adBlock-Filters/master/Filters"),
    ("af fy nl", "https://filters.adtidy.org/extension/ublock/filters/8.txt"),
    ("nb nn no da is", "https://raw.githubusercontent.com/DandelionSprout/adfilt/master/NorwegianList.txt"),
    ("szl pl", "https://raw.githubusercontent.com/MajkiIT/polish-ads-filter/master/polish-adblock-filters/adblock.txt"),
    ("ro", "https://raw.githubusercontent.com/tcptomato/ROad-Block/master/road-block-filters-light.txt"),
    ("be kk tt ru uz", "https://cdn.jsdelivr.net/gh/dimisa-RUAdList/RUAdListCDN@main/lists/ruadlist.ubo.min.txt"),
    ("an ast ca cak es eu gl gn trs quz", "https://easylist-downloads.adblockplus.org/easylistspanish.txt"),
    ("sl", "https://raw.githubusercontent.com/betterwebleon/slovenian-list/master/filters.txt"),
    ("sv", "https://raw.githubusercontent.com/lassekongo83/Frellwits-filter-lists/swefilter/swefilter.min.txt"),
    ("th", "https://raw.githubusercontent.com/easylist-thailand/easylist-thailand/master/subscription/easylist-thailand.txt"),
    ("tr", "https://filters.adtidy.org/extension/ublock/filters/13.txt"),
    ("uk", "https://filters.adtidy.org/extension/ublock/filters/23.txt"),
    ("vi", "https://raw.githubusercontent.com/abpvn/abpvn/master/filter/abpvn_ublock.txt"),
];
/// Empty places left by ads that the lists don't know about.
const OURS: &str = "bbc.com,bbc.co.uk##[data-testid=\"ad-unit\"]\nbbc.com,bbc.co.uk##[class*=\"AdSlot\"]\ntheguardian.com##.top-banner-ad-container\n\
    theguardian.com##.top-fronts-banner-ad-container\ntheguardian.com##.ad-slot-container\ncnn.com##.ad-slot-header__wrapper\ncnn.com##.zone__ads\ncnn.com##.container__ads";
const DAY: Duration = Duration::from_secs(86400);

#[derive(Clone, Default, PartialEq, Hash)]
pub struct Choice {
    pub cookie_bars: bool,
    pub languages: String,
    pub urls: String,
    pub own: String,
}

impl Choice {
    fn lists(&self) -> Vec<String> {
        let mut all: Vec<String> = ALWAYS.iter().map(|l| format!("{HOME}{l}")).collect();
        all.push(LOWE.into());
        if self.cookie_bars {
            all.extend(COOKIE_BARS.iter().map(|l| format!("{HOME}{l}")));
        }
        let wanted: Vec<&str> = self.languages.split([' ', ',']).filter(|l| !l.is_empty()).collect();
        all.extend(REGIONS.iter().filter(|(langs, _)| langs.split(' ').any(|l| wanted.contains(&l))).map(|(_, url)| url.to_string()));
        all.extend(self.urls.split_whitespace().filter(|u| u.starts_with("https://")).map(String::from));
        all
    }

    /// All its lists have been downloaded.
    pub fn on_disk(&self) -> bool {
        self.lists().iter().all(|url| file_of(url).exists())
    }

    fn prepared(&self) -> PathBuf {
        let mut hash = DefaultHasher::new();
        (env!("CARGO_PKG_VERSION"), OURS, self).hash(&mut hash);
        folder().join(format!("engine-{:016x}.dat", hash.finish()))
    }
}

fn folder() -> PathBuf { crate::store::cache_dir().join("filters") }

fn file_of(url: &str) -> PathBuf {
    let name: String = url.chars().map(|c| if c.is_ascii_alphanumeric() || c == '.' { c } else { '-' }).collect();
    folder().join(&name[name.len().saturating_sub(150)..])
}

/// The lists are looked at once a day.
pub fn due() -> bool {
    !fs::metadata(folder().join("checked")).and_then(|m| m.modified()).is_ok_and(|t| t.elapsed().is_ok_and(|age| age < DAY))
}

/// Downloads what is missing, and with `all` also what is newer than ours. True when something changed.
pub fn fetch(choice: &Choice, all: bool) -> bool {
    if fs::create_dir_all(folder()).is_err() {
        return false;
    }
    let lists: Vec<String> = choice.lists().into_iter().filter(|url| all || !file_of(url).exists()).collect();
    let results: Vec<Option<bool>> = thread::scope(|scope| {
        let running: Vec<_> = lists.iter().map(|url| scope.spawn(|| fetch_one(url))).collect();
        running.into_iter().map(|r| r.join().unwrap_or_default()).collect()
    });
    if all && results.iter().any(|r| r.is_some()) {
        let _ = fs::write(folder().join("checked"), "");
    }
    results.contains(&Some(true))
}

fn fetch_one(url: &str) -> Option<bool> {
    let (file, part) = (file_of(url), file_of(url).with_extension("part"));
    let mut curl = helper("curl");
    curl.args(["-sSfL", "--compressed", "--proto", "=https", "--proto-redir", "=https", "--max-time", "60", "--max-filesize", "50000000", "-R", "-o"]).arg(&part);
    if file.exists() {
        curl.arg("-z").arg(&file);  // only when it is newer than ours
    }
    if !curl.arg(url).status().ok()?.success() {
        return None;
    }
    let Ok(text) = fs::read(&part) else { return Some(false) };
    // a sign-in page of some Wi-Fi is not a list
    if text.is_empty() || text.trim_ascii_start().starts_with(b"<") {
        let _ = fs::remove_file(&part);
        return None;
    }
    fs::rename(&part, &file).ok().map(|_| true)
}

/// `Instead` holds the script to run in place of a refused one.
pub enum Verdict { Pass, Block, Instead(Option<String>), Rewrite(String) }

pub struct Filters {
    engine: Engine,
    pub count: u32,
}

impl Filters {
    fn new(mut engine: Engine, count: u32) -> Option<Self> {
        // made by tools/ublock.mjs from uBlock Origin
        engine.use_resources(serde_json::from_slice::<Vec<Resource>>(include_bytes!("../assets/ublock.json")).ok()?);
        Some(Self { engine, count })
    }

    /// The same choice from last time. Takes a few milliseconds.
    /// What was prepared last time, unless the choice or this program has changed since.
    pub fn ready(choice: &Choice) -> Option<Self> {
        let data = fs::read(choice.prepared()).ok()?;
        let (count, data) = data.split_first_chunk::<4>()?;
        let mut engine = Engine::default();
        engine.deserialize(data).ok()?;
        Self::new(engine, u32::from_le_bytes(*count))
    }

    pub fn build(choice: &Choice) -> Option<Self> {
        let texts = choice.lists().into_iter().filter_map(|url| {
            Some((fs::read_to_string(file_of(&url)).ok()?, url.starts_with(&format!("{HOME}filters/"))))
        });
        let filters = Self::from_texts(texts.chain([(OURS.into(), false), (choice.own.clone(), true)]))?;
        if filters.count > 0 {
            let (file, part) = (choice.prepared(), folder().join("engine.part"));
            for old in fs::read_dir(folder()).into_iter().flatten().flatten() {
                if old.file_name().to_string_lossy().starts_with("engine-") {
                    let _ = fs::remove_file(old.path());
                }
            }
            let _ = fs::write(&part, [&filters.count.to_le_bytes()[..], &filters.engine.serialize()].concat()).and_then(|_| fs::rename(&part, &file));
        }
        Some(filters)
    }

    /// Only trusted lists may use the scriptlets that can change what a site sends and stores.
    fn from_texts(texts: impl Iterator<Item = (String, bool)>) -> Option<Self> {
        let (mut set, mut count) = (FilterSet::new(false), 0);
        for (text, trusted) in texts {
            count += text.lines().filter(|l| !l.trim().is_empty() && !l.starts_with(['!', '['])).count() as u32;
            set.add_filter_list(text, ParseOptions { permissions: PermissionMask::from_bits(trusted as u8), ..Default::default() });
        }
        Self::new(Engine::new_with_filter_set(set), count)
    }

    pub fn check(&self, url: &str, from: &str, kind: &str, method: &str) -> Verdict {
        let Ok(request) = Request::new(url, from, kind, method) else { return Verdict::Pass };
        let result = self.engine.check_network_request(&request);
        match (result.should_block(), result.redirect, result.rewritten_url) {
            (true, Some(data), _) => Verdict::Instead(script_in(&data)),
            (true, None, _) => Verdict::Block,
            (false, _, Some(clean)) => Verdict::Rewrite(clean),
            _ => Verdict::Pass,
        }
    }

    /// Two scripts for a page: one that runs among its own scripts and one it can't see. Frames only get what is made for them.
    /// Frames stay alone in pages of the `frame` hosts.
    pub fn scripts(&self, url: &str, secret: &str, frame: Option<&HashSet<String>>) -> Option<[String; 2]> {
        let host = host_of(url)?;
        let rules = self.engine.url_cosmetic_resources(url);
        if frame.is_some() && rules.injected_script.is_empty() && rules.procedural_actions.is_empty() {
            return None;
        }
        // the engine reads the header, so other pages don't even look at the script
        let wrap = |code: &str| {
            let alone = json!(frame.into_iter().flatten().collect::<Vec<_>>());
            format!("// ==UserScript==\n// @match *://{host}/*\n// ==/UserScript==\n(() => {{ if ((window === window.top) !== {}) return;\n\
                const above = [...location.ancestorOrigins].map(o => o.replace(/^.*:\\/\\/|:\\d+$/g, ''));\n\
                if (location.hostname !== {} || {alone}.some(h => above.some(t => t === h || t.endsWith('.' + h)))) return;\n{code}\n}})()", frame.is_none(), json!(host))
        };
        let page = if frame.is_some() { wrap(&format!("const scriptletGlobals = {{}};\n{}", rules.injected_script)) } else {
            wrap(&format!("{{ {} }}\nconst scriptletGlobals = {{}};\n{}", include_str!("standin.js").replace("NAME", &json!(secret).to_string()), rules.injected_script))
        };
        let procedural: Vec<Value> = rules.procedural_actions.iter().filter_map(|p| serde_json::from_str(p).ok()).collect();
        let hidden = json!({ "css": rules.hide_selectors, "procedural": procedural, "secret": secret,
            "ask": frame.is_none() && !rules.generichide });
        Some([page, wrap(&include_str!("shield.js").replace("DATA", &hidden.to_string()))])
    }

    /// Which rules hide elements with these classes and ids (".ad", "#banner").
    pub fn hide(&self, url: &str, names: &[String]) -> Vec<String> {
        let pick = |mark: char| names.iter().filter_map(move |n| n.strip_prefix(mark));
        let except: HashSet<String> = self.engine.url_cosmetic_resources(url).exceptions;
        self.engine.hidden_class_id_selectors(pick('.'), pick('#'), &except)
    }
}

/// The code in a data: address of a script.
fn script_in(data: &str) -> Option<String> {
    String::from_utf8(BASE64_STANDARD.decode(data.strip_prefix("data:application/javascript;base64,")?).ok()?).ok()
}

pub fn host_of(url: &str) -> Option<&str> {
    let rest = url.strip_prefix("https://").or_else(|| url.strip_prefix("http://"))?;
    let place = rest.split(['/', '?', '#']).next()?;
    let place = place.rsplit('@').next()?;
    Some(if place.starts_with('[') { place.split_inclusive(']').next()? } else { place.split(':').next()? })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn filters() {
        let lists = [("||ads.com^\n@@||ads.com/ok$script,domain=good.com\n||gpt.com/tag.js$script,redirect=noop.js\n##.banner\nshop.cz##.promo\nshop.cz##div:has-text(Sponsored)\n", false),
            ("shop.cz##+js(set-constant, ads, false)\nshop.cz##+js(trusted-set-cookie, a, b)\n*$removeparam=utm_source\n||evil.com^$all\n", true),
            ("other.cz##+js(trusted-set-cookie, a, b)\n", false)];
        let f = Filters::from_texts(lists.iter().map(|(t, ok)| (t.to_string(), *ok))).unwrap();
        assert_eq!(f.count, 11);
        let check = |url, from, kind| f.check(url, from, kind, "GET");
        assert!(matches!(check("https://x.ads.com/a.js", "https://news.cz/", "script"), Verdict::Block));
        assert!(matches!(check("https://ads.com/ok", "https://good.com/", "script"), Verdict::Pass));
        assert!(matches!(check("https://badads.com/a.js", "https://news.cz/", "script"), Verdict::Pass));
        assert!(matches!(check("https://gpt.com/tag.js", "https://news.cz/", "script"), Verdict::Instead(Some(code)) if code.contains("function")));
        // a listed site doesn't open by itself either, and tracking is cut from the address
        assert!(matches!(check("https://news.cz/", "https://news.cz/", "document"), Verdict::Pass));
        assert!(matches!(check("https://ads.com/", "https://ads.com/", "document"), Verdict::Block));
        assert!(matches!(check("https://evil.com/", "https://evil.com/", "document"), Verdict::Block));
        assert!(matches!(check("https://news.cz/?utm_source=x&id=1", "https://news.cz/", "document"), Verdict::Rewrite(u) if u == "https://news.cz/?id=1"));

        let [page, hidden] = f.scripts("https://shop.cz/", "s", None).unwrap();
        assert!(page.contains("setConstant(\"ads\"") && page.contains("trustedSetCookie(\"a\""));
        assert!(hidden.contains(".promo") && hidden.contains("Sponsored"));
        assert!(!f.scripts("https://other.cz/", "s", None).unwrap()[0].contains("trustedSetCookie"));    // not from a trusted list
        assert!(f.scripts("https://news.cz/", "s", Some(&HashSet::new())).is_none());
        assert_eq!(f.hide("https://news.cz/", &[".banner".into(), "#x".into()]), [".banner"]);
    }

    #[test]
    fn hosts() {
        assert_eq!(host_of("https://a@www.x.cz:80/y?z@w"), Some("www.x.cz"));
        assert_eq!(host_of("http://[::1]:8080/"), Some("[::1]"));
        assert_eq!(host_of("file:///etc"), None);
    }

    #[test]
    fn languages() {
        let count = |l: &str| Choice { languages: l.into(), urls: "https://x.cz/l.txt file:///etc/passwd -o".into(), ..Default::default() }.lists().len();
        assert_eq!((count(""), count("cs, en"), count("cs sk"), count("s")), (9, 10, 10, 9));
    }
}

//! Logins: saved in the system keyring, or read from Dashlane with its own program, dcli.
//!
//! Passwords travel through pipes only, never in arguments, files or messages. The interface knows the names,
//! and gets the password of one login after the user has chosen it.

use crate::ai::{find_program, helper};
use crate::{store::private, NAME, TITLE};
use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::{QString, QUrl};
use serde_json::{json, Value};
use std::collections::HashSet;
use std::io::{Read, Write};
use std::pin::Pin;
use std::process::{Command, Stdio};
use std::sync::atomic::{AtomicI32, Ordering};
use std::sync::mpsc::{channel, Sender};
use std::sync::{Mutex, OnceLock};
use std::time::{Duration, Instant};
use std::{fs, thread};

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
    }

    unsafe extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[qml_singleton]
        #[qproperty(i32, version)] // grows when a list changes
        #[qproperty(QString, keyring)] // "" (not asked yet), "ready" or "missing"
        #[qproperty(QString, dashlane)] // "", "asking", "ready", "missing", "signed out", "locked" or "failed"
        type Vault = super::VaultRust;

        /// The answer to `secret`, empty when there is none.
        #[qsignal]
        fn given(self: Pin<&mut Vault>, ticket: i32, secret: QString);
        /// The answer to `offer`, with its number. If the password is new or different, it `waits` now.
        #[qsignal]
        fn offered(self: Pin<&mut Vault>, host: QString, user: QString, update: bool, ticket: i32, made: bool);
        #[qsignal]
        fn kept(self: Pin<&mut Vault>, ticket: i32, ok: bool);
        /// `added` is -1 when the file isn't a list of passwords.
        #[qsignal]
        fn imported(self: Pin<&mut Vault>, ticket: i32, added: i32, had: i32, failed: i32);

        /// Reads the names from the keyring, once.
        #[qinvokable]
        fn load(self: Pin<&mut Vault>);
        #[qinvokable]
        fn refresh(self: Pin<&mut Vault>);
        /// Reads the names from Dashlane when they aren't fresh, or in any case `again`.
        #[qinvokable]
        #[cxx_name = "askDashlane"]
        fn ask_dashlane(self: Pin<&mut Vault>, again: bool);
        /// Logins for a page as JSON: [{id, host, user, title, dashlane, code}].
        #[qinvokable]
        fn find(self: &Vault, address: &QString) -> QString;
        /// Everything in the keyring, in the same form.
        #[qinvokable]
        fn saved(self: &Vault) -> QString;
        /// What a page's logins are saved under, or nothing where they must not be used.
        #[qinvokable]
        fn host(self: &Vault, address: &QString) -> QString;
        /// Scheme, host and port the way the page itself sees them.
        #[qinvokable]
        fn origin(self: &Vault, address: &QString) -> QString;
        /// Gets the passwords of a page's Dashlane logins ready, because its program takes a second or more.
        #[qinvokable]
        fn prepare(self: &Vault, address: &QString);
        /// Those that are ready are wiped.
        #[qinvokable]
        fn forget(self: &Vault);
        /// Asks for the password or, with `code`, the one-time code of a login. `given` brings it with this number.
        #[qinvokable]
        fn secret(self: &Vault, id: &QString, code: bool) -> i32;
        /// `offered` answers with the same number, unless nothing has changed. 0: it isn't even looked at.
        #[qinvokable]
        fn offer(self: &Vault, address: &QString, user: &QString, password: &QString, made: bool) -> i32;
        /// Saves what was offered last.
        #[qinvokable]
        fn keep(self: &Vault, ticket: i32, user: &QString) -> i32;
        #[qinvokable]
        fn discard(self: &Vault, ticket: i32);
        /// Is there still something to save?
        #[qinvokable]
        fn waits(self: &Vault, ticket: i32) -> bool;
        #[qinvokable]
        fn remove(self: &Vault, id: &QString);
        #[qinvokable]
        #[cxx_name = "importFile"]
        fn import_file(self: &Vault, path: &QString) -> i32;
        /// A password nobody can guess, at most `longest` characters.
        #[qinvokable]
        fn strong(self: &Vault, longest: i32) -> QString;
        /// The part that runs in pages. With `keep` it also notices what people sign in with.
        #[qinvokable]
        fn script(self: &Vault, keep: bool) -> QString;
        /// What its messages start with, different at every start, so no page can make one up.
        #[qinvokable]
        fn nonce(self: &Vault) -> QString;
    }

    impl cxx_qt::Threading for Vault {}
}

#[derive(Default)]
pub struct VaultRust {
    version: i32,
    keyring: QString,
    dashlane: QString,
    loaded: bool,
    asked: Option<Instant>,
    saved: Vec<Login>,
    theirs: Vec<Login>,
}

#[derive(Clone, Debug, PartialEq)]
struct Login {
    id: String,
    host: String,
    user: String,
    title: String,
    dashlane: bool,
    exact: bool, // for this host only, not for its neighbours
    code: bool,
}

impl Login {
    fn saved(host: &str, user: &str) -> Login {
        Login { id: format!("{host} {user}"), host: host.into(), user: user.into(), title: String::new(), dashlane: false, exact: false, code: false }
    }

    fn json(&self) -> Value {
        json!({"id": self.id, "host": self.host, "user": self.user, "title": self.title, "dashlane": self.dashlane, "code": self.code})
    }
}

/// Text that is overwritten when it is no longer needed. Copies made by Qt and the page live on until they reuse the memory.
struct Secret(String);

impl Drop for Secret {
    fn drop(&mut self) {
        let mut bytes = std::mem::take(&mut self.0).into_bytes();
        bytes.fill(0);
        std::hint::black_box(&bytes);
    }
}

/// Passwords from Dashlane for the sign-in pages that are open, for a few minutes. See `prepare`.
struct Ready {
    id: String,
    password: Secret,
    otp: Secret, // what its one-time codes are made of
}
static READY: Mutex<Vec<Ready>> = Mutex::new(Vec::new());

fn ready(id: &str, code: bool) -> Option<Secret> {
    let all = READY.lock().unwrap();
    let one = all.iter().find(|r| r.id == id)?;
    if code { one_time(&one.otp.0, std::time::UNIX_EPOCH.elapsed().ok()?.as_secs()) } else { Some(Secret(one.password.0.clone())) }
}

struct Pending {
    ticket: i32,
    host: String,
    user: String,
    password: Secret,
    made: bool,          // here, so nobody else knows it
    drafts: Vec<String>, // until the answer it is in the keyring under these names
}

fn is_draft(name: &str) -> bool { name.contains("(not saved yet ") }

static PENDING: Mutex<Vec<Pending>> = Mutex::new(Vec::new()); // one per question that the user may still answer
static TICKET: AtomicI32 = AtomicI32::new(1);

fn clear(host: &str, names: &[String]) {
    for name in names { let _ = keyring(&["clear"], Some((host, name))).status(); }
}

fn take(ticket: i32) -> Option<Pending> {
    let mut pending = PENDING.lock().unwrap();
    let at = pending.iter().position(|p| p.ticket == ticket)?;
    Some(pending.remove(at))
}

type Job = Box<dyn FnOnce() + Send>;
type Line = OnceLock<Sender<Job>>;
static KEYRING: Line = OnceLock::new();
static DASHLANE: Line = OnceLock::new(); // apart, because it takes seconds

/// Does the work in order, on a thread that stays: a helper is told to end when the thread that started it does.
fn run(line: &'static Line, job: impl FnOnce() + Send + 'static) {
    let line = line.get_or_init(|| {
        let (sender, jobs) = channel::<Job>();
        thread::spawn(move || jobs.into_iter().for_each(|job| job()));
        sender
    });
    let _ = line.send(Box::new(job));
}

/// Gives the keyring a moment to finish, for somebody who quits right after "Remove". It can also wait for its own password.
pub fn settled() {
    let Some(line) = KEYRING.get() else { return };
    let (done, wait) = channel::<()>();
    let _ = line.send(Box::new(move || drop(done)));
    let _ = wait.recv_timeout(Duration::from_secs(3));
}

// --- whose login it is ---

struct Site {
    origin: String,
    host: String,  // on this computer with the port, because every port is another program
    trusted: bool, // nobody on the way can read or change the page
}

fn site(address: &str) -> Option<Site> {
    let encoded = QUrl::from(&QString::from(address)).to_encoded(); // names with accents become xn--
    let encoded = String::from_utf8_lossy(encoded.as_slice()).into_owned();
    let (scheme, rest) = encoded.split_once("://")?;
    let place = rest.split(['/', '?', '#']).next()?.rsplit('@').next()?.to_ascii_lowercase();
    let name = if place.starts_with('[') { place.split_inclusive(']').next()? } else { place.split(':').next()? };
    if name.is_empty() || !matches!(scheme, "http" | "https") {
        return None;
    }
    let here = name == "localhost" || name.ends_with(".localhost") || name == "127.0.0.1" || name == "[::1]";
    let host = if here { &place } else { name.trim_end_matches('.') };
    Some(Site { host: host.into(), trusted: here || scheme == "https", origin: format!("{scheme}://{place}") })
}

/// The host a stored address belongs to. Many are written without https://.
fn host_of(address: &str) -> Option<String> {
    let address = address.trim();
    Some(site(&if address.contains("://") { address.into() } else { format!("https://{address}") })?.host)
}

/// The part somebody registered: example.co.uk for a.example.co.uk. Numbers and this computer have none.
fn registered(host: &str) -> Option<&str> {
    if host.contains(':') || host.parse::<std::net::IpAddr>().is_ok() {
        return None;
    }
    addr::parse_domain_name(host).ok()?.root()
}

/// Domains of one company with the same accounts.
const SAME: [&[&str]; 8] = [
    &["google.com", "youtube.com", "gmail.com"], &["microsoft.com", "microsoftonline.com", "live.com", "office.com", "outlook.com"], &["apple.com", "icloud.com"],
    &["x.com", "twitter.com"], &["steampowered.com", "steamcommunity.com"], &["discord.com", "discordapp.com"], &["sony.com", "playstation.com"], &["seznam.cz", "szn.cz"],
];

fn fits(login: &Login, host: &str) -> bool {
    let near = |own: &str, theirs: &str| own == theirs || SAME.iter().any(|group| group.contains(&own) && group.contains(&theirs));
    login.host == host || !login.exact && registered(host).zip(registered(&login.host)).is_some_and(|(own, theirs)| near(own, theirs))
}

// --- the system keyring ---

fn keyring(verb: &[&str], login: Option<(&str, &str)>) -> Command {
    let mut tool = helper("timeout"); // a question to unlock that nobody answers would hold up all others
    tool.args(["90", "secret-tool"]).args(verb).args(["--", "application", NAME, "kind", "login"]).stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null());
    if let Some((host, user)) = login {
        tool.args(["host", host, "user", user]);
    }
    tool
}

/// Names only: the tool writes them apart from the passwords, which go nowhere. Nothing when there is no keyring.
fn search() -> Option<Vec<Login>> {
    let out = keyring(&["search", "--all"], None).stderr(Stdio::piped()).output().ok()?;
    out.status.success().then(|| parse_names(&String::from_utf8_lossy(&out.stderr)))
}

fn parse_names(text: &str) -> Vec<Login> {
    let (mut found, mut host, mut user) = (Vec::new(), None, None);
    for line in text.lines() {
        // the order differs, but every login has both
        if let Some(name) = line.strip_prefix("attribute.host = ") {
            host = Some(name);
        } else if let Some(name) = line.strip_prefix("attribute.user = ") {
            user = Some(name);
        }
        if let (Some(h), Some(u)) = (host, user) {
            found.push(Login::saved(h, u));
            (host, user) = (None, None);
        }
    }
    found.sort_by(|a, b| a.id.cmp(&b.id));
    found
}

fn lookup(host: &str, user: &str) -> Option<Secret> {
    let out = keyring(&["lookup"], Some((host, user))).stdout(Stdio::piped()).output().ok()?;
    Some(Secret(String::from_utf8(out.stdout).ok()?)).filter(|s| out.status.success() && !s.0.is_empty())
}

fn store(host: &str, user: &str, password: &Secret) -> bool {
    let label = format!("{TITLE}: password for {host}");
    let Ok(mut tool) = keyring(&["store", "--label", &label], Some((host, user))).stdin(Stdio::piped()).spawn() else { return false };
    let given = tool.stdin.take().is_some_and(|mut input| input.write_all(password.0.as_bytes()).is_ok());
    tool.wait().is_ok_and(|status| status.success()) && given
}

/// A user name fit for the keyring.
fn clean(user: &str) -> String {
    user.chars().filter(|c| !c.is_control()).take(300).collect::<String>().trim().into()
}

// --- Dashlane ---

fn dcli(arguments: &[&str]) -> Option<Secret> {
    let mut tool = helper("timeout"); // it may ask for something that nobody can answer
    let out = tool.arg("45").arg(find_program("dcli")?).args(arguments).stdin(Stdio::null()).stderr(Stdio::null()).output().ok()?;
    Some(Secret(String::from_utf8(out.stdout).ok()?)).filter(|_| out.status.success())
}

fn dashlane() -> (&'static str, Vec<Login>) {
    if find_program("dcli").is_none() {
        return ("missing", Vec::new());
    }
    let Some(status) = dcli(&["status"]) else { return ("failed", Vec::new()) };
    let says = |line: &str| status.0.lines().any(|l| l.trim() == line);
    if !says("Logged in: Yes") {
        return ("signed out", Vec::new());
    }
    if !says("Locked: No") {
        return ("locked", Vec::new()); // it would ask for the master password in a terminal
    }
    match dcli(&["password", "-o", "json"]).and_then(|text| parse_dashlane(&text.0)) {
        Some(logins) => ("ready", logins),
        None => ("failed", Vec::new()),
    }
}

/// The list may come after messages such as a warning. Every value in it is a text, see VaultCredential in its source.
fn dashlane_list(text: &str) -> Option<Value> {
    serde_json::from_str(text.lines().find(|line| line.starts_with('['))?).ok()
}

fn parse_dashlane(text: &str) -> Option<Vec<Login>> {
    let mut list = dashlane_list(text)?;
    let logins = list.as_array()?.iter().filter_map(|one| {
        let field = |key: &str| one[key].as_str().unwrap_or("").trim();
        let user = ["login", "email", "secondaryLogin"].into_iter().map(field).find(|name| !name.is_empty()).unwrap_or("");
        Some(Login {
            id: field("id").into(), host: host_of(field("url"))?, user: clean(user), title: clean(field("title")), dashlane: true,
            exact: field("subdomainOnly") == "true", code: !field("otpSecret").is_empty() || !field("otpUrl").is_empty(),
        })
    }).filter(|login| !login.id.is_empty()).collect();
    wipe(&mut list);
    Some(logins)
}

/// Puts these logins into `READY`.
fn fetch(ids: &[String]) -> Option<()> {
    let filters: Vec<String> = ids.iter().map(|id| format!("id={id}")).collect();
    let mut arguments = vec!["password", "-o", "json"];
    arguments.extend(filters.iter().map(String::as_str));
    let mut list = dashlane_list(&dcli(&arguments)?.0)?;
    let text = |one: &Value, key: &str| one[key].as_str().map(str::trim).filter(|t| !t.is_empty()).map(String::from);
    let found: Vec<Ready> = list.as_array()?.iter().filter(|one| ids.iter().any(|id| one["id"] == *id)).filter_map(|one| Some(Ready {
        id: text(one, "id")?,
        password: Secret(one["password"].as_str()?.into()),
        otp: Secret(text(one, "otpUrl").or_else(|| text(one, "otpSecret")).unwrap_or_default()),
    })).collect();
    wipe(&mut list);
    let mut all = READY.lock().unwrap();
    all.retain(|r| !ids.contains(&r.id));
    all.extend(found);
    Some(())
}

fn dashlane_secret(id: &str, code: bool) -> Option<Secret> {
    if let Some(secret) = ready(id, code) {
        return Some(secret); // it has come while this waited in line
    }
    if code {
        let text = dcli(&["password", "-f", "otp", "-o", "console", &format!("id={id}")])?;
        return Some(Secret(text.0.lines().rfind(|l| !l.is_empty() && l.bytes().all(|b| b.is_ascii_digit()))?.into()));
    }
    fetch(&[id.into()])?;
    ready(id, false)
}

/// The code for this second (RFC 6238), from a secret or an otpauth:// address. None for the rare kinds, which are left to Dashlane.
fn one_time(source: &str, now: u64) -> Option<Secret> {
    let (mut key, mut digits, mut period) = (Secret(source.into()), 6, 30);
    if source.contains("://") {
        let address = url::Url::parse(source).ok().filter(|a| a.scheme() == "otpauth" && a.host_str() == Some("totp"))?;
        for (name, value) in address.query_pairs() {
            match &*name {
                "secret" => key = Secret(value.into_owned()),
                "digits" => digits = value.parse().ok().filter(|d| (6..=8).contains(d))?,
                "period" => period = value.parse().ok().filter(|p| *p > 0)?,
                "algorithm" if value != "SHA1" => return None,
                _ => {}
            }
        }
    }
    let plain = Secret(key.0.chars().filter(|c| !c.is_whitespace() && !matches!(c, '-' | '=')).collect::<String>().to_ascii_uppercase());
    let mut bytes = data_encoding::BASE32_NOPAD.decode(plain.0.as_bytes()).ok().filter(|b| !b.is_empty())?;
    let mut mac = <hmac::Hmac<sha1::Sha1> as hmac::KeyInit>::new_from_slice(&bytes).ok()?;
    bytes.fill(0);
    hmac::Mac::update(&mut mac, &(now / period).to_be_bytes());
    let sum = hmac::Mac::finalize(mac).into_bytes();
    let at = (sum[19] & 15) as usize;
    let number = u32::from_be_bytes(sum[at..at + 4].try_into().ok()?) & 0x7fff_ffff;
    Some(Secret(format!("{:0digits$}", number % 10_u32.pow(digits as u32))))
}

fn wipe(value: &mut Value) {
    match value {
        Value::String(text) => drop(Secret(std::mem::take(text))),
        Value::Array(list) => list.iter_mut().for_each(wipe),
        Value::Object(map) => map.values_mut().for_each(wipe),
        _ => {}
    }
}

// --- lists from other programs ---

fn csv(text: &str) -> Vec<Vec<String>> {
    let (mut rows, mut row, mut cell, mut quoted) = (Vec::new(), Vec::new(), String::new(), false);
    let mut chars = text.trim_start_matches('\u{feff}').chars().peekable();
    while let Some(c) = chars.next() {
        match c {
            '"' if quoted && chars.peek() == Some(&'"') => cell.extend(chars.next()),
            '"' if quoted || cell.is_empty() => quoted = !quoted,
            ',' if !quoted => row.push(std::mem::take(&mut cell)),
            '\n' if !quoted => {
                row.push(std::mem::take(&mut cell));
                rows.push(std::mem::take(&mut row));
            }
            '\r' if !quoted => {}
            c => cell.push(c),
        }
    }
    if !cell.is_empty() || !row.is_empty() {
        row.push(cell);
        rows.push(row);
    }
    rows
}

/// Chrome, Firefox and Dashlane name their columns in the first line. Apps and entries without an address are left out.
fn parse_logins(text: &str) -> Option<Vec<Pending>> {
    let mut rows = csv(text).into_iter();
    let names: Vec<String> = rows.next()?.iter().map(|name| name.trim().to_lowercase()).collect();
    let column = |wanted: &str| names.iter().position(|name| name == wanted);
    let (url, password) = (column("url")?, column("password")?);
    let users: Vec<usize> = ["username", "username2", "username3"].into_iter().filter_map(column).collect();
    Some(rows.filter_map(|mut row| {
        let secret = Secret(std::mem::take(row.get_mut(password)?));
        let user = users.iter().filter_map(|&i| row.get(i)).map(|name| clean(name)).find(|name| !name.is_empty()).unwrap_or_default();
        Some(Pending { ticket: 0, host: host_of(row.get(url)?)?, user, password: secret, made: false, drafts: Vec::new() }).filter(|login| !login.password.0.is_empty())
    }).collect())
}

// --- strong passwords ---

fn random(bytes: &mut [u8]) {
    fs::File::open("/dev/urandom").and_then(|mut source| source.read_exact(bytes)).expect("no random numbers");
}

/// Groups of letters and digits that can't be mistaken for each other, 6 bits each.
fn strong(longest: usize) -> String {
    const SIGNS: &[u8; 64] = b"abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789+*=@#%?";
    loop {
        let mut bytes = [0; 20];
        random(&mut bytes);
        let mut text: String = bytes.iter().map(|b| SIGNS[(b & 63) as usize] as char).collect();
        text.replace_range(6..7, "-");
        text.replace_range(13..14, "-");
        text.truncate(longest.clamp(8, 20));
        // what most sites insist on
        if [char::is_lowercase, char::is_uppercase, char::is_numeric].iter().all(|kind| text.contains(*kind)) {
            return text;
        }
    }
}

fn nonce() -> &'static str {
    static NONCE: OnceLock<String> = OnceLock::new();
    NONCE.get_or_init(|| {
        let mut bytes = [0; 16];
        random(&mut bytes);
        bytes.iter().map(|b| format!("{b:02x}")).collect()
    })
}

fn list<'a>(logins: impl IntoIterator<Item = &'a Login>) -> QString {
    QString::from(&Value::Array(logins.into_iter().map(Login::json).collect()).to_string())
}

impl qobject::Vault {
    fn load(mut self: Pin<&mut Self>) {
        if !self.loaded {
            self.as_mut().rust_mut().loaded = true;
            self.as_mut().refresh();
            self.ask_dashlane(false); // so that the names are there before the first form
        }
    }

    fn refresh(self: Pin<&mut Self>) {
        self.read_names();
    }

    fn read_names(&self) {
        let qt = self.qt_thread();
        run(&KEYRING, move || {
            let found = search();
            let _ = qt.queue(move |mut vault| {
                vault.as_mut().set_keyring(QString::from(if found.is_some() { "ready" } else { "missing" }));
                vault.as_mut().rust_mut().saved = found.unwrap_or_default();
                let version = vault.version + 1;
                vault.set_version(version);
            });
        });
    }

    fn ask_dashlane(mut self: Pin<&mut Self>, again: bool) {
        let state = self.dashlane.to_string();
        let fresh = Duration::from_secs(if state == "ready" { 900 } else { 20 });
        if state == "asking" || !again && self.asked.is_some_and(|at| at.elapsed() < fresh) {
            return;
        }
        if again { self.forget() }
        self.as_mut().rust_mut().asked = Some(Instant::now());
        self.as_mut().set_dashlane(QString::from("asking"));
        let qt = self.qt_thread();
        run(&DASHLANE, move || {
            let (state, logins) = dashlane();
            let _ = qt.queue(move |mut vault| {
                vault.as_mut().rust_mut().theirs = logins;
                vault.as_mut().set_dashlane(QString::from(state));
                let version = vault.version + 1;
                vault.set_version(version);
            });
        });
    }

    fn for_host(&self, host: &str) -> Vec<&Login> {
        let mut hits: Vec<&Login> = self.saved.iter().chain(&self.theirs).filter(|login| fits(login, host)).collect();
        hits.sort_by_key(|login| login.host != host); // this very host first
        hits
    }

    fn find(&self, address: &QString) -> QString {
        list(site(&address.to_string()).filter(|site| site.trusted).map(|site| self.for_host(&site.host)).unwrap_or_default())
    }

    fn saved(&self) -> QString {
        list(&self.rust().saved)
    }

    fn host(&self, address: &QString) -> QString {
        QString::from(&site(&address.to_string()).filter(|site| site.trusted).map(|site| site.host).unwrap_or_default())
    }

    fn origin(&self, address: &QString) -> QString {
        QString::from(&site(&address.to_string()).filter(|site| site.trusted).map(|site| site.origin).unwrap_or_default())
    }

    fn prepare(&self, address: &QString) {
        let Some(site) = site(&address.to_string()).filter(|site| site.trusted) else { return };
        let ids: Vec<String> = self.for_host(&site.host).iter().filter(|login| login.dashlane).take(8).map(|login| login.id.clone()).collect();
        run(&DASHLANE, move || {
            let missing: Vec<String> = ids.into_iter().filter(|id| !READY.lock().unwrap().iter().any(|r| r.id == *id)).collect();
            if !missing.is_empty() { fetch(&missing); }
        });
    }

    fn forget(&self) {
        READY.lock().unwrap().clear();
    }

    fn secret(&self, id: &QString, code: bool) -> i32 {
        let (id, ticket, qt) = (id.to_string(), TICKET.fetch_add(1, Ordering::Relaxed), self.qt_thread());
        let theirs = self.theirs.iter().any(|login| login.id == id);
        if let Some(secret) = ready(&id, code).filter(|_| theirs) {
            let _ = qt.queue(move |vault| vault.given(ticket, QString::from(&secret.0))); // later, because the number has to be known first
            return ticket;
        }
        run(if theirs { &DASHLANE } else { &KEYRING }, move || {
            let secret = if theirs { dashlane_secret(&id, code) } else { id.split_once(' ').and_then(|(host, user)| lookup(host, user)) };
            let _ = qt.queue(move |vault| vault.given(ticket, secret.map(|s| QString::from(&s.0)).unwrap_or_default()));
        });
        ticket
    }

    fn offer(&self, address: &QString, user: &QString, password: &QString, made: bool) -> i32 {
        let Some(site) = site(&address.to_string()).filter(|site| site.trusted && !private()) else { return 0 };
        let (user, password, qt) = (clean(&user.to_string()), Secret(password.to_string()), self.qt_thread());
        let same: Vec<&Login> = self.for_host(&site.host).into_iter().filter(|login| (user.is_empty() || login.user == user) && !is_draft(&login.user)).collect();
        // Dashlane keeps this one, and its program can't change it. But nobody else knows a password that was made here
        // shortcut: one typed by hand isn't offered either when Dashlane has the same name for a sibling of this host
        if password.0.is_empty() || !made && same.iter().any(|login| login.dashlane) {
            return 0;
        }
        let number = TICKET.fetch_add(1, Ordering::Relaxed);
        // only a login of this very host is changed: mail.example.com and shop.example.com can be two accounts
        let (own, near): (Vec<&Login>, Vec<&Login>) = same.into_iter().partition(|login| login.host == site.host);
        // without a name it can only be the one login there is
        let known = own.first().filter(|_| !user.is_empty() || own.len() == 1).map(|login| login.user.clone());
        let near: Vec<(String, String)> = near.iter().map(|login| (login.host.clone(), login.user.clone())).collect();
        let drafts: Vec<String> = self.saved.iter().filter(|login| login.host == site.host && is_draft(&login.user)).map(|login| login.user.clone()).collect();
        run(&KEYRING, move || {
            let old = known.as_ref().and_then(|user| lookup(&site.host, user));
            let (host, user, update) = (site.host, known.unwrap_or(user), old.is_some());
            let same = |old: Secret| old.0 == password.0;
            let news = match old {
                Some(old) => !same(old),
                None => !near.iter().any(|(host, user)| lookup(host, user).is_some_and(same)),
            };
            // also those of an earlier start, which nobody has answered
            let mut drafts: Vec<String> = drafts.into_iter().filter(|name| lookup(&host, name).is_some_and(same)).collect();
            let mut pending = PENDING.lock().unwrap();
            let before = pending.len();
            // what was typed last counts. But somebody who signs in with another account must not lose the password made for a new one
            // nor the first of two for the same one: perhaps the site has taken it. It goes when the other is saved
            let other = |p: &Pending| !user.is_empty() && !p.user.is_empty() && p.user != user; // two accounts can have the same password
            let mine = |p: &Pending| p.host == host && p.password.0 == password.0 && !other(p);
            let made = made || !drafts.is_empty() || pending.iter().any(|p| mine(p) && p.made);
            for name in pending.iter().filter(|p| mine(p)).flat_map(|p| &p.drafts) {
                if !drafts.contains(name) { drafts.push(name.clone()) }
            }
            pending.retain(|p| p.host != host || !mine(p) && (p.made || other(p)));
            if !news && !made && pending.len() == before && drafts.is_empty() {
                return; // a question about another site stays
            }
            let (text, name) = (QString::from(&host), QString::from(&user));
            drop(pending); // the keyring may ask to be unlocked, and the window needs the list
            if !news {
                clear(&host, &drafts); // it has been saved in the meantime
                drafts.clear();
            } else if made && drafts.is_empty() {
                // with a number: two for the same site must not take each other's place
                let draft = format!("{user} (not saved yet {})", std::time::UNIX_EPOCH.elapsed().map_or(0, |t| t.as_millis() % 10_000_000));
                if store(&host, &draft, &password) { drafts.push(draft) } // otherwise only the question still knows it
            }
            if news {
                PENDING.lock().unwrap().push(Pending { ticket: number, host, user, password, made, drafts });
            }
            let _ = qt.queue(move |vault| vault.offered(text, name, update, number, made));
        });
        number
    }

    /// Gives the number that `kept` answers with, or 0 when there is nothing to save any more.
    fn keep(&self, ticket: i32, user: &QString) -> i32 {
        let Some(mut login) = take(ticket) else { return 0 };
        let (user, qt) = (clean(&user.to_string()), self.qt_thread());
        // those made before for the same account: nobody needs them once this one is saved
        let mut older: Vec<Pending> = PENDING.lock().unwrap().extract_if(.., |p| p.ticket < ticket && p.host == login.host && p.user == user).collect();
        run(&KEYRING, move || {
            let ok = store(&login.host, &user, &login.password);
            let _ = qt.queue(move |vault| vault.kept(ticket, ok));
            login.user = user;
            older.push(login);
            for p in older {
                if ok {
                    clear(&p.host, &p.drafts);
                    continue;
                }
                // nobody else may know this password, so the question comes back
                let (host, name, ticket, made) = (QString::from(&p.host), QString::from(&p.user), p.ticket, p.made);
                PENDING.lock().unwrap().push(p);
                let _ = qt.queue(move |vault| vault.offered(host, name, false, ticket, made));
            }
        });
        self.read_names();
        ticket
    }

    fn waits(&self, ticket: i32) -> bool {
        PENDING.lock().unwrap().iter().any(|p| p.ticket == ticket)
    }

    fn discard(&self, ticket: i32) {
        let Some((host, drafts)) = take(ticket).map(|p| (p.host.clone(), p.drafts.clone())).filter(|(_, drafts)| !drafts.is_empty()) else { return };
        run(&KEYRING, move || clear(&host, &drafts));
        self.read_names();
    }

    fn remove(&self, id: &QString) {
        if private() {
            return;
        }
        let id = id.to_string();
        run(&KEYRING, move || {
            if let Some(login) = id.split_once(' ') {
                let _ = keyring(&["clear"], Some(login)).status();
            }
        });
        self.read_names();
    }

    fn import_file(&self, path: &QString) -> i32 {
        if private() {
            return 0;
        }
        let (path, qt, ticket) = (path.to_string(), self.qt_thread(), TICKET.fetch_add(1, Ordering::Relaxed));
        run(&KEYRING, move || {
            let text = Secret(fs::read(path).map(|bytes| String::from_utf8_lossy(&bytes).into_owned()).unwrap_or_default());
            let (mut added, mut had, mut failed) = (-1, 0, 0);
            let (logins, saved) = (parse_logins(&text.0), search());
            if let (Some(logins), None) = (&logins, &saved) {
                (added, failed) = (0, logins.len() as i32); // without knowing what is there it could replace newer passwords
            } else if let Some(logins) = logins {
                added = 0;
                // what is saved here is at least as new as the file
                let mut known: HashSet<String> = saved.unwrap_or_default().into_iter().map(|login| login.id).collect();
                for login in logins {
                    if !known.insert(Login::saved(&login.host, &login.user).id) {
                        had += 1;
                    } else if failed == 0 && store(&login.host, &login.user, &login.password) {
                        added += 1;
                    } else {
                        failed += 1; // without a keyring no other would be saved either
                    }
                }
            }
            let _ = qt.queue(move |vault| vault.imported(ticket, added, had, failed));
        });
        self.read_names();
        ticket
    }

    fn strong(&self, longest: i32) -> QString {
        QString::from(&strong(longest.max(0) as usize))
    }

    fn script(&self, keep: bool) -> QString {
        QString::from(&include_str!("logins.js").replace("NONCE", nonce()).replace("KEEP", if keep { "true" } else { "false" }))
    }

    fn nonce(&self) -> QString {
        QString::from(nonce())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn fit(login: &str, page: &str) -> bool {
        let login = Login::saved(&host_of(login).unwrap(), "me");
        site(page).filter(|site| site.trusted).is_some_and(|site| fits(&login, &site.host))
    }

    #[test]
    fn whose_login() {
        assert!(fit("https://example.com/login", "https://example.com"));
        assert!(fit("accounts.example.com", "https://www.example.com:8443/a?b#c"));
        assert!(fit("example.co.uk", "https://shop.example.co.uk"));
        assert!(fit("https://příklad.cz", "https://www.xn--pklad-zsa96e.cz/"));
        assert!(fit("http://example.com", "https://example.com"));
        assert!(fit("outlook.com", "https://login.microsoftonline.com")); // one company
        assert!(!fit("outlook.com", "https://accounts.google.com"));
        // others
        assert!(!fit("example.com", "https://example.com.evil.net"));
        assert!(!fit("example.com", "https://badexample.com"));
        assert!(!fit("example.com", "https://evil.net/https://example.com"));
        assert!(!fit("example.com", "https://example.com@evil.net/"));
        assert!(!fit("a.co.uk", "https://b.co.uk"));
        assert!(!fit("me.github.io", "https://you.github.io"));
        assert!(!fit("1.2.3.4", "https://9.2.3.4"));
        // pages others could read or change
        assert!(!fit("example.com", "http://example.com"));
        assert!(!fit("192.168.1.1", "http://192.168.1.1"));
        assert!(!fit("example.com", "file:///example.com"));
        assert!(!fit("example.com", "about:blank"));
        // every port of this computer is another program
        assert!(fit("http://localhost:3000", "http://localhost:3000/x"));
        assert!(!fit("http://localhost:3000", "http://localhost:4000"));
        assert!(!fit("http://localhost:3000", "http://localhost"));
        assert!(fit("http://[::1]:3000", "http://[::1]:3000"));
    }

    #[test]
    fn names_from_the_keyring() {
        let text = "attribute.application = traevl\nattribute.user = \nattribute.host = b.example\nattribute.kind = login\n\
                    attribute.host = a.example\nattribute.application = traevl\nattribute.user = me = you\nattribute.kind = login\n";
        assert_eq!(parse_names(text), [Login::saved("a.example", "me = you"), Login::saved("b.example", "")]);
    }

    #[test]
    fn one_time_codes() {   // the examples of RFC 6238
        const KEY: &str = "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ";
        let code = |source: &str, now| one_time(source, now).map(|s| s.0.clone());
        let long = format!("otpauth://totp/A:me?secret={KEY}&digits=8&period=30&algorithm=SHA1");
        for (now, wanted) in [(59, "94287082"), (1111111109, "07081804"), (20000000000, "65353130")] {
            assert_eq!(code(&long, now).as_deref(), Some(wanted));
            assert_eq!(code(KEY, now).as_deref(), Some(&wanted[2..]));
        }
        assert_eq!(code("gezd gnbv gy3t qojq gezd gnbv gy3t qojq", 59), code(KEY, 59));
        assert!(["", "ABC", "otpauth://hotp/A?secret=GEZDGNBV&counter=1", &long.replace("SHA1", "SHA256")].iter().all(|s| code(s, 59).is_none()));
    }

    #[test]
    fn dashlane_logins() {
        let text = "warn: something\n[{\"id\":\"{A-1}\",\"title\":\"Example\",\"url\":\"https://www.example.com/in\",\"login\":\"\",\"email\":\"me@example.com\",\
                    \"password\":\"p\\\"[1]\",\"subdomainOnly\":\"true\",\"otpSecret\":\"ABC\"},{\"id\":\"{B}\",\"url\":\"other.org\",\"login\":\"me\",\"password\":\"x\"},\
                    {\"id\":\"{C}\",\"password\":\"no address\"}]\n";
        let logins = parse_dashlane(text).unwrap();
        assert_eq!(logins.len(), 2);
        assert_eq!(logins[0], Login { id: "{A-1}".into(), host: "www.example.com".into(), user: "me@example.com".into(), title: "Example".into(), dashlane: true, exact: true, code: true });
        assert!(fits(&logins[0], "www.example.com") && !fits(&logins[0], "example.com"));
        assert!(fits(&logins[1], "a.other.org") && !logins[1].code);
        assert!(parse_dashlane("error: not signed in").is_none());
    }

    #[test]
    fn lists_of_other_browsers() {
        let read = |text: &str| -> Vec<(String, String, String)> { parse_logins(text).unwrap().iter().map(|l| (l.host.clone(), l.user.clone(), l.password.0.clone())).collect() };
        let row = |a: &str, b: &str, c: &str| (a.to_string(), b.to_string(), c.to_string());
        assert_eq!(read("name,url,username,password,note\r\nExample,https://example.com/a,me,\"a,\"\"b\"\"\nc\",\r\nApp,android://x@com.app/,me,x,\r\n"), [row("example.com", "me", "a,\"b\"\nc")]);
        assert_eq!(read("\u{feff}\"url\",\"username\",\"password\",\"httpRealm\",\"formActionOrigin\",\"guid\"\n\"https://a.example\",\"\",\" p \",,\"\",\"{1}\""), [row("a.example", "", " p ")]);
        assert_eq!(read("username,username2,username3,title,password,note,url,category,otpSecret\n,me@x.cz,,X,secret,,x.cz,,\nyou,,,Y,,,y.cz,,\n"), [row("x.cz", "me@x.cz", "secret")]);
        assert!(parse_logins("just,some\ntable,here").is_none() && parse_logins("").is_none());
    }

    #[test]
    fn strong_passwords() {
        assert!((0..200).all(|_| strong(12).len() == 12));
        assert_eq!((strong(0).len(), strong(99).len()), (8, 20));
        assert_ne!(strong(20), strong(20));
    }
}

//! Files of the browser, its single running copy, and small favours from the system.

use crate::ai::helper;
use crate::{spelling, widevine, NAME, TITLE};
use cxx_qt::Threading;
use cxx_qt_lib::{QString, QUrl};
use data_encoding::HEXLOWER;
use serde_json::{json, Value};
use sha2::{Digest, Sha256};
use std::collections::BTreeMap;
use std::ffi::c_void;
use std::io::{Read, Write};
use std::net::{Shutdown, TcpStream, ToSocketAddrs, UdpSocket};
use std::os::unix::fs::OpenOptionsExt;
use std::os::unix::net::{UnixListener, UnixStream};
use std::path::{Path, PathBuf};
use std::pin::Pin;
use std::process::{Command, Stdio};
use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::mpsc::{channel, Sender};
use std::sync::{Mutex, OnceLock};
use std::time::{Duration, UNIX_EPOCH};
use std::{env, fs, io, thread};

static LISTENER: Mutex<Option<UnixListener>> = Mutex::new(None);

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
        include!("traevl/src/webengine.h");
        #[cxx_name = "engine_version"]
        fn engine() -> QString;
        fn key_name(key: i32, modifiers: i32) -> QString;
        fn qt_programs() -> QString;
        fn page_first(keys: &QString);
        fn use_token(token: &QString);
        fn fastest_screen() -> f64;
        fn let_touchpads_glide();
        fn draw_at_most(pictures: i32, watched: i32);
        fn rest_unseen(rest: bool);
    }

    unsafe extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[qml_singleton]
        type Store = super::StoreRust;

        /// An address opened from another program while the browser runs.
        #[qsignal]
        fn opened(self: Pin<&mut Store>, address: QString);

        /// Widevine is there and new, or `why` it isn't.
        #[qsignal]
        fn video(self: Pin<&mut Store>, why: QString);
        #[qinvokable]
        #[cxx_name = "getVideo"]
        fn get_video(self: Pin<&mut Store>);
        #[qinvokable]
        #[cxx_name = "videoPossible"]
        fn video_possible(self: &Store) -> bool;

        /// A dictionary has arrived.
        #[qsignal]
        fn spelled(self: Pin<&mut Store>, why: QString);

        /// The languages of this computer, two letters each.
        #[qinvokable]
        fn languages(self: &Store) -> QString;
        /// The languages there are dictionaries for.
        #[qinvokable]
        fn dictionaries(self: &Store) -> QString;
        /// Which of these languages can be checked now. The others are downloaded, once.
        #[qinvokable]
        fn spelling(self: Pin<&mut Store>, codes: &QString) -> QString;
        /// The code that shows only the article of a page, or the one that tells whether there is one.
        #[qinvokable]
        fn reader(self: &Store, look: &QString) -> QString;

        #[qinvokable]
        fn wanted(self: &Store) -> QString;
        #[qinvokable]
        fn mark(self: &Store, secret: &QString, host: &QString) -> QString;

        #[qinvokable]
        fn listen(self: Pin<&mut Store>);
        /// Waits for the disk and says whether everything is there.
        #[qinvokable]
        fn saved(self: &Store) -> bool;
        /// The text of one of our JSON files, or nothing. A damaged file is put aside, not overwritten.
        #[qinvokable]
        fn read(self: &Store, name: &QString) -> QString;
        /// The lists that couldn't be read and were put aside.
        #[qinvokable]
        fn damaged(self: &Store) -> QString;
        #[qinvokable]
        fn write(self: &Store, name: &QString, text: &QString) -> bool;
        #[qinvokable]
        fn folder(self: &Store, what: &QString) -> QString;
        /// Own scripts and styles as JSON: [{name, code}].
        #[qinvokable]
        fn scripts(self: &Store) -> QString;
        /// The script that makes this computer harder to recognise, for all sites but the `allowed` ones.
        #[qinvokable]
        fn disguise(self: &Store, seed: &QString, allowed: &QString) -> QString;
        /// All fonts of the system by name. Pages and we ourselves get only the common ones, see prepare().
        #[qinvokable]
        fn fonts(self: &Store) -> QString;
        /// Bookmarks from the HTML file that every browser can export, as JSON: [{url, title, folder}].
        #[qinvokable]
        #[cxx_name = "importMarks"]
        fn import_marks(self: &Store, path: &QString) -> QString;
        /// Other browsers on this computer as JSON: [{name, path}].
        #[qinvokable]
        fn browsers(self: &Store) -> QString;
        /// Bookmarks and history of one of them.
        #[qinvokable]
        fn bring(self: &Store, path: &QString) -> QString;
        /// An address as people may see it, see `honest`.
        #[qinvokable]
        fn honest(self: &Store, address: &QString) -> QString;
        /// Megabytes used by the browser and everything it started.
        #[qinvokable]
        fn memory(self: &Store) -> i32;
        #[qinvokable]
        fn show(self: &Store, path: &QString);
        #[qinvokable]
        fn notify(self: Pin<&mut Store>, id: i32, title: &QString, text: &QString);
        /// The notification is gone, or `clicked`.
        #[qsignal]
        fn notified(self: Pin<&mut Store>, id: i32, clicked: bool);
        /// Finds out why a site can't be reached. It looks up the name and knocks, so only when the user asks for it.
        #[qinvokable]
        fn probe(self: Pin<&mut Store>, host: &QString, port: i32);
        /// "offline", "names", "unknown", "refused", "silent" or "there", see `reach`.
        #[qsignal]
        fn probed(self: Pin<&mut Store>, host: QString, what: QString);
        /// Puts a finished download where the user wants it, or deletes it when `to` is empty.
        #[qinvokable]
        #[cxx_name = "moveFile"]
        fn move_file(self: Pin<&mut Store>, id: i32, from: &QString, to: &QString, over: bool);
        #[qinvokable]
        fn exists(self: &Store, path: &QString) -> bool;
        #[qinvokable]
        #[cxx_name = "keepFile"]
        fn keep_file(self: &Store, from: &QString, name: &QString) -> QString;
        /// It is at `path` now, and `why` says why it isn't where it should be.
        #[qsignal]
        fn moved(self: Pin<&mut Store>, id: i32, path: QString, why: QString);
        /// Keys that the page gets before we do, one per line.
        #[qinvokable]
        #[cxx_name = "pageFirst"]
        fn page_first(self: &Store, keys: &QString);
        /// How many pictures a second the windows and pages may draw at most, and how many while the user only watches.
        #[qinvokable]
        #[cxx_name = "setPace"]
        fn set_pace(self: &Store, pictures: i32, watched: i32);
        /// Whether pages may stop drawing while nobody can see the window.
        #[qinvokable]
        #[cxx_name = "restUnseen"]
        fn rest_unseen(self: &Store, rest: bool);
        #[qinvokable]
        #[cxx_name = "hasTouchpad"]
        fn has_touchpad(self: &Store) -> bool;
        #[qinvokable]
        #[cxx_name = "onBattery"]
        fn on_battery(self: &Store) -> bool;
        #[qinvokable]
        #[cxx_name = "isDefault"]
        fn is_default(self: &Store) -> bool;
        #[qinvokable]
        #[cxx_name = "makeDefault"]
        fn make_default(self: &Store) -> bool;
        /// Site data can only be deleted while no page uses it, so it goes at the next start.
        #[qinvokable]
        #[cxx_name = "forgetSites"]
        fn forget_sites(self: &Store) -> bool;
        /// Desktops that arrange windows themselves need no title bar.
        #[qinvokable]
        fn tiling(self: &Store) -> bool;
        #[qinvokable]
        fn about(self: &Store) -> QString;
        #[qinvokable]
        fn restart(self: &Store);
        /// The name of a key combination, such as Ctrl+Shift+K.
        #[qinvokable]
        fn keys(self: &Store, key: i32, modifiers: i32) -> QString;
        #[qinvokable]
        fn private_window(self: &Store, address: &QString);
    }

    impl cxx_qt::Threading for Store {}
}

#[derive(Default)]
pub struct StoreRust;

fn base(variable: &str, fallback: &str) -> PathBuf {
    env::var_os(variable).filter(|d| !d.is_empty()).map(PathBuf::from)
        .unwrap_or_else(|| env::home_dir().unwrap_or_default().join(fallback))
        .join(NAME)
}
pub fn cache_dir() -> PathBuf { base("XDG_CACHE_HOME", ".cache") }
pub fn config_dir() -> PathBuf { base("XDG_CONFIG_HOME", ".config") }
pub fn data_dir() -> PathBuf { base("XDG_DATA_HOME", ".local/share") }

fn path(name: &str) -> PathBuf {
    if name == "settings.json" { config_dir().join(name) } else { data_dir().join(name) }
}

pub fn private() -> bool {
    arguments().any(|a| a == "--private")
}

pub fn read_json(file: &Path) -> Option<Value> {
    let value = match fs::read(file) {
        Err(e) if e.kind() == io::ErrorKind::NotFound => return None,
        bytes => bytes.ok().and_then(|bytes| serde_json::from_slice(&bytes).ok()),
    };
    if value.is_none() {
        // the next save would write over it. An older one that was put aside stays too
        let aside = (1..).map(|n| file.with_extension(if n == 1 { "damaged".into() } else { format!("damaged{n}") })).find(|p| !p.exists());
        if aside.is_some_and(|aside| fs::rename(file, aside).is_ok()) {
            DAMAGED.lock().unwrap().extend(file.file_stem().map(|name| name.to_string_lossy().into_owned()));
        }
    }
    value
}
static DAMAGED: Mutex<Vec<String>> = Mutex::new(Vec::new()); // the user hears about them once the window is there

/// Only this account can read the file, and it is never left half written.
pub fn write_private(file: &Path, text: &str) -> io::Result<()> {
    fs::create_dir_all(file.parent().ok_or(io::ErrorKind::InvalidInput)?)?;
    let part = file.with_extension("part");
    let _ = fs::remove_file(&part);
    let mut out = fs::OpenOptions::new().write(true).create_new(true).mode(0o600).open(&part)?;
    out.write_all(text.as_bytes())?;
    out.sync_all()?;
    fs::rename(&part, file)
}

/// Also those that aren't proper text, as the name of a file can be.
fn arguments() -> impl Iterator<Item = String> {
    env::args_os().skip(1).map(|a| a.to_string_lossy().into_owned())
}

/// The address this copy shall open. That of a private window comes apart: every account on the computer can read arguments.
pub fn wanted() -> String {
    arguments().find(|a| !a.starts_with("--")).or_else(|| env::var(PRIVATE_ADDRESS).ok().filter(|_| private())).unwrap_or_default()
}
const PRIVATE_ADDRESS: &str = "BROWSER_PRIVATE_ADDRESS";

/// Files are written in order on a thread of their own: waiting for the disk would stop the window.
fn on_disk(job: impl FnOnce() + Send + 'static) {
    static DISK: OnceLock<Sender<Box<dyn FnOnce() + Send>>> = OnceLock::new();
    let disk = DISK.get_or_init(|| {
        let (sender, jobs) = channel::<Box<dyn FnOnce() + Send>>();
        thread::spawn(move || jobs.into_iter().for_each(|job| job()));
        sender
    });
    let _ = disk.send(Box::new(job));
}

static UNSAVED: Mutex<BTreeMap<String, String>> = Mutex::new(BTreeMap::new()); // files whose last version couldn't be written, and what it is

fn save(name: String, text: String) -> bool {
    let file = path(&name);
    let done = write_private(&file, &text).inspect_err(|e| eprintln!("{}: {e}", file.display())).is_ok();
    let mut unsaved = UNSAVED.lock().unwrap();
    if done { unsaved.remove(&name); } else { unsaved.insert(name, text); }
    done
}

/// Waits until all of them are written.
pub fn settled() {
    let (done, wait) = channel::<()>();
    on_disk(move || drop(done));
    let _ = wait.recv();
}

/// Hands the address to a copy that already runs, or takes the lock. Two copies would damage each other's cookies.
/// Says whether this one has to end.
pub fn hand_over(address: &str, tries: u32) -> bool {
    let socket = env::var_os("XDG_RUNTIME_DIR").map(PathBuf::from).unwrap_or_else(data_dir).join(format!("{NAME}.sock"));
    if let Ok(mut stream) = UnixStream::connect(&socket) {
        // the proof that the user clicked, so that the window may come to the front. On its own, because the running
        // copy can be an older one that would take it for a part of the address
        if let Ok(token) = env::var("XDG_ACTIVATION_TOKEN") {
            let _ = write_private(&socket.with_extension("token"), &token);
        }
        if stream.write_all(address.as_bytes()).is_ok() && stream.shutdown(Shutdown::Write).is_ok() {
            // one that is just ending closes without a word. One that is only busy will get to it
            let _ = stream.set_read_timeout(Some(Duration::from_secs(10)));
            match stream.read(&mut [0; 2]) {
                Ok(0) => {}
                Err(e) if !matches!(e.kind(), io::ErrorKind::WouldBlock | io::ErrorKind::TimedOut) => {}
                _ => return true,
            }
        }
    }
    let _ = fs::create_dir_all(data_dir());
    // two that start at the same moment both find nobody. Whoever gets the lock is the browser, the other one asks again
    static LOCK: Mutex<Option<fs::File>> = Mutex::new(None);
    let refuse = |why: &str| {
        eprintln!("{NAME}: {why}");
        let _ = quiet("notify-send").args(["--app-name", TITLE, "--", "Trævl can't start", why]).status(); // nobody sees the line above after a click in a menu
        true
    };
    let file = data_dir().join("lock");
    let lock = match fs::File::create(&file) {
        Ok(lock) => lock,
        Err(e) => return refuse(&format!("{}: {e}", file.display())),
    };
    match lock.try_lock() {
        Err(fs::TryLockError::WouldBlock) if tries == 0 => return refuse("It is running already, but it doesn't answer."),
        Err(fs::TryLockError::WouldBlock) => {
            thread::sleep(Duration::from_millis(100));
            return hand_over(address, tries - 1);
        }
        // shortcut: a home on a disk without locks still works, without this protection
        Err(fs::TryLockError::Error(e)) if e.kind() != io::ErrorKind::Unsupported => return refuse(&format!("{}: {e}", file.display())),
        _ => *LOCK.lock().unwrap() = Some(lock), // until the end of the program
    }
    let _ = fs::remove_file(&socket);
    *LISTENER.lock().unwrap() = UnixListener::bind(&socket).ok();
    false
}

/// Why a site can't be reached: "offline", "names" when no name can be looked up, "unknown" when only this one can't,
/// "refused", "silent", or "there" when it answers.
// shortcut: looks past a proxy, which would have to be asked instead
fn reach(host: &str, port: u16) -> &'static str {
    // a UDP socket sends nothing when it connects, it only asks the system for a way out
    let out = |from: &str, to: &str| UdpSocket::bind(from).and_then(|s| s.connect(to)).is_ok();
    let online = || out("0.0.0.0:0", "1.1.1.1:53") || out("[::]:0", "[2606:4700:4700::1111]:53");
    let Ok(places) = (host, port).to_socket_addrs() else {
        return if !online() { "offline" } else if ("example.com", 443).to_socket_addrs().is_err() { "names" } else { "unknown" };
    };
    let mut what = "silent";
    for place in places.take(4) {
        match TcpStream::connect_timeout(&place, Duration::from_secs(4)) {
            Ok(_) => return "there",
            Err(e) if e.kind() == io::ErrorKind::ConnectionRefused => what = "refused",
            Err(_) => {}
        }
    }
    if what == "silent" && !online() { "offline" } else { what }
}

fn settings() -> Value {
    read_json(&config_dir().join("settings.json")).unwrap_or_default()
}

/// Deletes what sites left behind, when the user wants that at each start or asked for it once.
pub fn forget() {
    let (once, always) = (data_dir().join("forget-sites"), settings()["remember"] == false);
    const GONE: &str = "signed-out-"; // a profile that is only waiting to be deleted, and perhaps an earlier start couldn't
    for entry in fs::read_dir(data_dir()).into_iter().flatten().flatten().filter(|e| e.file_name().to_string_lossy().starts_with(GONE)) {
        let _ = fs::remove_dir_all(entry.path());
    }
    if !always && !once.exists() {
        return;
    }
    // lists of the past that were put aside, because they couldn't be read
    let aside = |p: &PathBuf| p.is_file() && p.extension().is_some_and(|e| e.to_string_lossy().starts_with("damaged")) && !p.with_extension("").ends_with("bookmarks");
    let mut gone: Vec<PathBuf> = fs::read_dir(data_dir()).into_iter().flatten().flatten().map(|entry| entry.path()).filter(aside).collect();
    if always {
        gone.extend(["history.json", "session.json", "closed.json", "downloads.json", "jobs.json"].map(|name| data_dir().join(name)));
    }
    let clean = |path: &PathBuf| if path.is_dir() { fs::remove_dir_all(path) } else { fs::remove_file(path) };
    let failed = |path: &PathBuf| clean(path).is_err_and(|e| e.kind() != io::ErrorKind::NotFound && { eprintln!("{}: {e}", path.display()); true });
    failed(&cache_dir().join("web")); // only copies, and nobody is signed out twice because of them
    gone.iter().for_each(|path| { failed(path); });
    // moved away first: when something in it can't be deleted, what comes after it must not go with it at the next start
    let web = data_dir().join("web");
    let old = data_dir().join(format!("{GONE}{}", UNIX_EPOCH.elapsed().map_or(0, |t| t.as_millis())));
    let moved = fs::rename(&web, &old).is_ok();
    if moved { failed(&old); }
    if moved || !failed(&web) {
        let _ = fs::remove_file(once);
    }
}

const FLAGS: &str = "QTWEBENGINE_CHROMIUM_FLAGS";
static GIVEN: OnceLock<String> = OnceLock::new(); // what stood there at the start, without what our settings add

/// Another copy of this program, which reads the settings itself.
fn copy(mut command: Command) -> Command {
    command.env(FLAGS, GIVEN.get().map_or("", |flags| flags));
    command
}

/// Where this program is. After an update the running one is a file that is gone, and its name says so.
fn program() -> PathBuf {
    let path = env::current_exe().unwrap_or_else(|_| NAME.into());
    path.to_str().and_then(|p| p.strip_suffix(" (deleted)")).map(PathBuf::from).unwrap_or(path)
}

/// Settings that Chromium only reads when it starts.
pub fn prepare() {
    let settings = settings();
    let mut flags = env::var(FLAGS).unwrap_or_default();
    let _ = GIVEN.set(flags.clone());
    for flag in chromium_flags(&settings) {
        flags.push(' ');
        flags.push_str(&flag);
    }
    env::set_var(FLAGS, flags.trim());
    if settings["disguise"] != false {
        common_fonts(settings["font"].as_str().unwrap_or(""));
    }
    // GTK's own file dialog runs inside this program, and when it fails (an assertion in gtkpathbar.c) everything is gone.
    // The one of the desktop has a process of its own
    let portal = Path::new("/usr/share/dbus-1/services/org.freedesktop.portal.Desktop.service").exists();
    if portal && env::var("QT_QPA_PLATFORMTHEME").map_or(true, |theme| theme.is_empty() || theme == "gtk3") {
        env::set_var("QT_QPA_PLATFORMTHEME", "xdgdesktopportal");
    }
    if env::var_os("QTWEBENGINE_DICTIONARIES_PATH").is_none() {
        // it has to be there when the engine starts, or nothing is checked until the next time
        let _ = fs::create_dir_all(spelling::folder());
        env::set_var("QTWEBENGINE_DICTIONARIES_PATH", spelling::folder());
    }
}

/// Chromium begins with 60 pictures a second and waits to hear what the screen can do, but Qt never tells it
/// (https://github.com/qutebrowser/qutebrowser/issues/4397). That number is among the constants of the library exactly once, together with
/// a zero, and only the parts that pace the drawing read it. So it is changed there, in the memory of this program and not in the file.
/// Where it isn't found once, as may happen with another Qt, everything stays at 60. To be called before the first page.
/// shortcut: a faster screen that is plugged in later counts from the next start
pub fn full_rate() -> Option<()> {
    let rate = qobject::fastest_screen();
    if !(61.0..=1000.0).contains(&rate) {
        return None;
    }
    const OLD: [i64; 2] = [0, 16_666]; // when it began, and microseconds from one picture to the next
    let bytes: Vec<u8> = OLD.iter().flat_map(|n| n.to_le_bytes()).collect();
    let maps = fs::read_to_string("/proc/self/maps").ok()?;
    let mut found = Vec::new();
    for line in maps.lines().filter(|line| line.contains(" r--p ") && line.contains("/libQt6WebEngineCore.so")) {
        let mut words = line.split_ascii_whitespace();
        let (start, end) = words.next()?.split_once('-')?;
        let number = |text| usize::from_str_radix(text, 16).ok();
        let (start, end, at) = (number(start)?, number(end)?, number(words.nth(1)?)?);
        // from the file, because all that is looked at in memory would stay there
        let mut part = vec![0; end - start];
        let file = fs::File::open(&line[line.find('/')?..]).ok()?;
        let length = std::os::unix::fs::FileExt::read_at(&file, &mut part, at as u64).ok()?;
        found.extend(part[..length].chunks_exact(16).enumerate().filter(|(_, pair)| *pair == bytes).map(|(i, _)| start + i * 16));
    }
    let &[place] = &found[..] else { return None };
    let (page, constant) = (place & !0xfff, place as *mut [i64; 2]);
    // SAFETY: the library stays loaded, the place is aligned and lies in one page, and no page of the web is open yet that could read it
    unsafe {
        if constant.read_volatile() != OLD || mprotect(page as *mut c_void, 4096, 3) != 0 {
            return None;
        }
        constant.write_volatile([0, (1e6 / rate) as i64]);
        mprotect(page as *mut c_void, 4096, 1);
    }
    Some(())
}

fn power() -> PathBuf { env::var_os("TRAEVL_POWER").map_or("/sys/class/power_supply".into(), PathBuf::from) } // the tests have their own
/// Whether the computer's own battery is being used up. Mice and headsets have one too.
fn on_battery(power: &Path) -> bool {
    let is = |dir: &Path, what: &str, value: &str| fs::read_to_string(dir.join(what)).is_ok_and(|text| text.trim() == value);
    fs::read_dir(power).into_iter().flatten().flatten().map(|entry| entry.path())
        .any(|dir| is(&dir, "type", "Battery") && !is(&dir, "scope", "Device") && is(&dir, "status", "Discharging"))
}

extern "C" {
    fn mprotect(start: *mut c_void, length: usize, rights: i32) -> i32; // 1 read, 2 write
}

#[link(name = "fontconfig")]
extern "C" {
    fn FcInit() -> i32;
    fn FcInitReinitialize() -> i32;
    fn FcConfigGetFonts(config: *const c_void, set: i32) -> *const i32; // begins with their number
}

/// Which fonts are installed says a lot about a computer. Pages see only those that most have, and so do we, because it is
/// one process. `ours` is the font of our own interface.
fn common_fonts(ours: &str) {
    if ["FONTCONFIG_FILE", "FONTCONFIG_PATH"].iter().any(|name| env::var_os(name).is_some()) {
        return; // somebody has fonts of their own in mind
    }
    let file = cache_dir().join("fonts.conf");
    if fs::create_dir_all(cache_dir()).and_then(|_| fs::write(&file, fonts_file(&font_files(ours)))).is_err() {
        return;
    }
    // only while it is read: programs that we start should have all fonts
    env::set_var("FONTCONFIG_FILE", &file);
    let count = unsafe { if FcInit() == 0 { 0 } else { FcConfigGetFonts(std::ptr::null(), 0).as_ref().copied().unwrap_or(0) } };
    env::remove_var("FONTCONFIG_FILE");
    if count < 4 {
        unsafe { FcInitReinitialize() }; // none of them is here, so all are better than no letters
    }
}

fn font_files(name: &str) -> Vec<String> {
    let name: String = name.chars().filter(|c| c.is_alphanumeric() || *c == ' ').collect();
    if name.is_empty() || name == "Source Sans 3" || name == "Noto Sans" {
        return Vec::new(); // we bring it, or it is there anyway
    }
    let out = Command::new("fc-list").args([&format!(":family={name}"), "file"]).stderr(Stdio::null()).output();
    out.map(|o| String::from_utf8_lossy(&o.stdout).lines().map(|l| l.trim_end_matches([':', ' ']).to_string()).collect()).unwrap_or_default()
}

fn fonts_file(ours: &[String]) -> String {
    // the usual ones, and those for writing that they don't cover
    let common = ["noto", "Noto", "google-noto", "dejavu", "DejaVu", "liberation", "Liberation", "wqy", "source-han", "SourceHan", "DroidSansFallback", "nanum", "Nanum", "unfonts",
        "takao", "ipafont", "arphic", "lohit", "Lohit", "tlwg", "KhmerOS"].map(|name| format!("<glob>*/{name}*</glob>")).concat();
    let ours: String = ours.iter().filter(|file| !file.contains(['<', '&', '*', '?'])).map(|file| format!("<glob>{file}</glob>")).collect();
    // not simply everything: a folder that is refused isn't looked into
    let all = ["ttf", "TTF", "otf", "OTF", "ttc", "TTC", "otc", "pfa", "pfb", "PFB", "t1", "pcf", "bdf", "gz", "woff", "woff2"].map(|kind| format!("<glob>*.{kind}</glob>")).concat();
    format!("<?xml version=\"1.0\"?><!DOCTYPE fontconfig SYSTEM \"urn:fontconfig:fonts.dtd\"><fontconfig><include ignore_missing=\"yes\">/etc/fonts/fonts.conf</include>\
        <selectfont><rejectfont>{all}</rejectfont><acceptfont>{common}{ours}</acceptfont></selectfont>\
        <config><rescan><int>0</int></rescan></config></fontconfig>\n")
}

fn chromium_flags(settings: &Value) -> Vec<String> {
    let mut flags = Vec::new();
    // Qt leaves this off: a page and the ads or videos of other sites in it would share a process
    if settings["isolate"] != false {
        flags.push("--site-per-process".into());
    }
    if settings["shareProcesses"] != false {
        flags.push("--process-per-site".into());
    }
    // sites are told 8 processors, and the size of the window instead of the size of the screen
    if settings["disguise"] != false {
        flags.push("--enable-blink-features=ReduceHardwareConcurrency,ReduceScreenSize".into());
    }
    if settings["gpu"] == false {
        flags.push("--disable-gpu".into());
    }
    // shortcut: flags are parted by spaces, so it doesn't work in a home folder that has one in its name
    if let Some(file) = widevine::library().filter(|f| settings["protectedVideo"] == true && !f.to_string_lossy().contains(' ')) {
        flags.push(format!("--widevine-path={}", file.display()));
    }
    // Sound waits until the page has been clicked once, as in Chrome. Qt only knows never, or a click for each video,
    // and overwrites the engine's own flag for it, but not this one: 2 is kDocumentUserActivationRequired.
    if settings["autoplay"] != true {
        flags.push("--blink-settings=autoplayPolicy=2".into());
    }
    flags.extend(settings["flags"].as_str().unwrap_or("").split_whitespace().map(String::from));
    flags
}

fn quiet(program: &str) -> Command {
    let mut command = Command::new(program);
    command.stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null());
    command
}

/// Gives a file its name, on the same disk. Without `over` it replaces nothing: a taken name gets a number.
fn rename(from: &Path, to: &Path, over: bool) -> io::Result<PathBuf> {
    if over {
        return fs::rename(from, to).map(|_| to.into());
    }
    let (stem, end) = (to.file_stem().unwrap_or_default().to_string_lossy(), to.extension().map_or(String::new(), |e| format!(".{}", e.to_string_lossy())));
    for name in std::iter::once(to.to_path_buf()).chain((1..).map(|n| to.with_file_name(format!("{stem} ({n}){end}")))) {
        // only one can create it, so what we replace then is our own empty file
        match fs::OpenOptions::new().write(true).create_new(true).open(&name) {
            Err(e) if e.kind() == io::ErrorKind::AlreadyExists => continue,
            Err(e) => return Err(e),
            Ok(_) => return fs::rename(from, &name).inspect_err(|_| drop(fs::remove_file(&name))).map(|_| name),
        }
    }
    unreachable!()
}

/// Moves a download, also to another disk. When that fails it stays in its folder under the name it should have had.
fn place(from: &Path, to: &Path, over: bool) -> (PathBuf, String) {
    if to.as_os_str().is_empty() {
        let _ = fs::remove_file(from);
        return (PathBuf::new(), String::new());
    }
    let copied = || {
        // whoever looks there meanwhile, or pulls the stick out, must not find half a file under the right name
        static COUNT: AtomicUsize = AtomicUsize::new(0);
        let part = to.with_file_name(format!(".{NAME}-{}-{}.part", std::process::id(), COUNT.fetch_add(1, Ordering::Relaxed)));
        let mut out = fs::OpenOptions::new().write(true).create_new(true).open(&part)?;
        let done = io::copy(&mut fs::File::open(from)?, &mut out).and_then(|_| out.sync_all()).and_then(|_| rename(&part, to, over));
        let _ = fs::remove_file(if done.is_ok() { from } else { &part });
        done
    };
    match rename(from, to, over).or_else(|e| if e.kind() == io::ErrorKind::CrossesDevices { copied() } else { Err(e) }) {
        Ok(path) => (path, String::new()),
        Err(e) => (rename(from, &from.with_file_name(to.file_name().unwrap_or_default()), false).unwrap_or(from.into()), e.to_string()),
    }
}

/// Runs a helper without keeping the window waiting.
fn launch(mut command: Command) {
    thread::spawn(move || command.status());
}

/// Qt writes аррӏе.com in Cyrillic so that it looks just like apple.com. A site whose name has letters other than ours
/// keeps its xn-- form instead, so that nobody types a password into the wrong one.
/// shortcut: names in other alphabets are always xn--, until someone uses the browser in one of them.
fn honest(address: &str) -> String {
    let ours = |c: char| c.is_ascii() || matches!(c, 'À'..='ž' | 'Ș'..='ț') && !matches!(c, '×' | '÷' | 'ı' | 'ĸ' | 'Ŀ' | 'ŀ' | 'ŉ');
    let split = |address: &str| {
        let start = address.find("://")? + 3;
        Some((start, address[start..].find(['/', '?', '#']).map_or(address.len(), |end| start + end)))
    };
    // https://mybank.cz@evil.com is evil.com, what stands before the @ is only a name to sign in with
    let shown = split(address).and_then(|(start, end)| Some(format!("{}{}", &address[..start], &address[start + address[start..end].rfind('@')? + 1..])));
    let address = shown.as_deref().unwrap_or(address);
    match split(address) {
        Some((start, end)) if !address[start..end].chars().all(ours) => {
            let encoded = QUrl::from(&QString::from(address)).to_encoded();
            let encoded = String::from_utf8_lossy(encoded.as_slice());
            split(&encoded).map(|(_, stop)| format!("{}{}", &encoded[..stop], &address[end..])).unwrap_or_default()
        }
        _ => address.into(),
    }
}

impl qobject::Store {
    fn honest(&self, address: &QString) -> QString { QString::from(&honest(&address.to_string())) }

    fn get_video(self: Pin<&mut Self>) {
        let qt = self.qt_thread();
        thread::spawn(move || match widevine::fetch() {
            Ok(false) => {}
            Ok(true) => drop(qt.queue(|store| store.video(QString::default()))),
            Err(why) => drop(qt.queue(move |store| store.video(QString::from(&why)))),
        });
    }

    fn video_possible(&self) -> bool { widevine::possible() }

    fn languages(&self) -> QString { QString::from(&spelling::spoken().join(" ")) }

    fn dictionaries(&self) -> QString { QString::from(&spelling::KNOWN.iter().map(|(code, _)| *code).collect::<Vec<_>>().join(" ")) }

    fn spelling(self: Pin<&mut Self>, codes: &QString) -> QString {
        static TRIED: Mutex<Vec<String>> = Mutex::new(Vec::new()); // on their way, or there
        let codes = codes.to_string();
        let known = codes.split_whitespace().filter(|code| spelling::KNOWN.iter().any(|(k, _)| k == code));
        let (ready, missing): (Vec<&str>, Vec<&str>) = known.partition(|code| spelling::ready(code));
        for code in missing.into_iter().filter(|_| !private()) {
            let mut tried = TRIED.lock().unwrap();
            if tried.iter().any(|t| t == code) {
                continue;
            }
            tried.push(code.into());
            let (qt, code, tools) = (self.qt_thread(), code.to_string(), PathBuf::from(qobject::qt_programs().to_string()));
            thread::spawn(move || match spelling::fetch(&code, &tools) {
                Ok(()) => drop(qt.queue(|store| store.spelled(QString::default()))),
                Err(why) => {
                    TRIED.lock().unwrap().retain(|t| *t != code);
                    drop(qt.queue(move |store| store.spelled(QString::from(&why))));
                }
            });
        }
        QString::from(&ready.join(" "))
    }

    fn reader(&self, look: &QString) -> QString {
        if look.is_empty() {
            return QString::from(concat!("(() => { ", include_str!("../assets/Readability-readerable.js"), "\nreturn [isProbablyReaderable(document), !!globalThis.reader] })()"));
        }
        QString::from(&format!("(() => {{ {}\nreturn (\n{})({look}) }})()", include_str!("../assets/Readability.js"), include_str!("reader.js")))
    }

    fn listen(self: Pin<&mut Self>) {
        let Some(listener) = LISTENER.lock().unwrap().take() else { return };
        let qt = self.qt_thread();
        thread::spawn(move || {
            for stream in listener.incoming().flatten() {
                let _ = stream.set_read_timeout(Some(Duration::from_secs(1)));
                let mut address = String::new();
                if (&stream).take(2 << 20).read_to_string(&mut address).is_ok() {   // Chromium opens nothing longer
                    let file = env::var_os("XDG_RUNTIME_DIR").map(PathBuf::from).unwrap_or_else(data_dir).join(format!("{NAME}.token"));
                    let token = fs::read_to_string(&file).unwrap_or_default();
                    let _ = fs::remove_file(file);
                    let _ = qt.queue(move |store| {
                        qobject::use_token(&QString::from(&token));
                        store.opened(QString::from(&address));
                        let _ = (&stream).write_all(b"ok");
                    });
                }
            }
        });
    }

    fn wanted(&self) -> QString { QString::from(&wanted()) }

    /// What a page may know of a secret: another word for each site, so that they can't compare it.
    fn mark(&self, secret: &QString, host: &QString) -> QString {
        QString::from(&HEXLOWER.encode(&Sha256::digest(format!("{secret} {host}")))[..32])
    }

    fn read(&self, name: &QString) -> QString {
        settled();
        QString::from(&read_json(&path(&name.to_string())).map(|v| v.to_string()).unwrap_or_default())
    }

    /// A private window keeps nothing: what it knows is older than what the normal one has saved since.
    fn write(&self, name: &QString, text: &QString) -> bool {
        if private() {
            return true;
        }
        let (name, text) = (name.to_string(), text.to_string());
        if name == "settings.json" {
            return save(name, text);
        }
        on_disk(move || { save(name, text); });
        UNSAVED.lock().unwrap().is_empty() // how it went the last time, because nobody waits for the disk
    }

    fn saved(&self) -> bool {
        settled();
        let again = UNSAVED.lock().unwrap().clone(); // perhaps there is room by now
        again.into_iter().fold(true, |fine, (name, text)| save(name, text) && fine)
    }

    fn damaged(&self) -> QString {
        QString::from(&DAMAGED.lock().unwrap().join(", "))
    }

    fn folder(&self, what: &QString) -> QString {
        let folder = match what.to_string().as_str() {
            "config" => config_dir(),
            "scripts" => config_dir().join("scripts"),
            "web" => data_dir().join("web"),
            "webcache" => cache_dir().join("web"),
            _ => data_dir(),
        };
        QString::from(&*folder.to_string_lossy())
    }

    fn disguise(&self, seed: &QString, allowed: &QString) -> QString {
        let allowed: Vec<String> = allowed.to_string().split_whitespace().map(String::from).collect();
        QString::from(&include_str!("disguise.js").replace("ALLOWED", &json!(allowed).to_string()).replace("SEED", &json!(seed.to_string()).to_string()))
    }

    fn fonts(&self) -> QString {
        let out = Command::new("fc-list").args([":", "family"]).stderr(Stdio::null()).output();
        QString::from(&out.map(|o| String::from_utf8_lossy(&o.stdout).replace(',', "\n")).unwrap_or_default())
    }

    fn scripts(&self) -> QString {
        let mut found = Vec::new();
        let mut entries: Vec<_> = fs::read_dir(config_dir().join("scripts")).into_iter().flatten().flatten().collect();
        entries.sort_by_key(|entry| entry.file_name()); // the disk has an order of its own
        for entry in entries {
            let (file, name) = (entry.path(), entry.file_name().to_string_lossy().into_owned());
            let Ok(text) = fs::read_to_string(&file) else { continue };
            let code = match file.extension().and_then(|e| e.to_str()) {
                Some("js") => text,
                Some("css") => format!(
                    "// ==UserScript==\n{}// ==/UserScript==\n\
                     const s = document.createElement('style'); s.textContent = {}; document.documentElement.append(s)",
                    text.lines().filter_map(|l| Some(format!("// @match {}\n", l.split_once("@match")?.1.split_whitespace().next()?))).collect::<String>(),
                    json!(text)
                ),
                _ => continue,
            };
            found.push(json!({"name": name, "code": code}));
        }
        QString::from(&json!(found).to_string())
    }

    fn import_marks(&self, path: &QString) -> QString {
        let text = fs::read(path.to_string()).unwrap_or_default();
        QString::from(&json!(parse_marks(&String::from_utf8_lossy(&text))).to_string())
    }

    fn browsers(&self) -> QString {
        QString::from(&json!(crate::bring::browsers(&env::home_dir().unwrap_or_default())).to_string())
    }

    fn bring(&self, path: &QString) -> QString {
        QString::from(&crate::bring::bring(Path::new(&path.to_string())).to_string())
    }

    fn memory(&self) -> i32 {
        let mut all = Vec::new(); // (process, parent, kilobytes)
        for entry in fs::read_dir("/proc").into_iter().flatten().flatten() {
            let Some(id) = entry.file_name().to_str().and_then(|n| n.parse::<u32>().ok()) else { continue };
            let Ok(status) = fs::read_to_string(entry.path().join("status")) else { continue };
            // memory of its own; shared program files would be counted once for every process
            all.push((id, field(&status, "PPid:"), field(&status, "RssAnon:") + field(&status, "RssShmem:")));
        }
        (family(&all, std::process::id()) / 1024) as i32
    }

    fn show(&self, path: &QString) {
        let path = path.to_string();
        let mut open = quiet("xdg-open");
        open.arg(&path);
        if Path::new(&path).starts_with(config_dir()) {
            let _ = fs::create_dir_all(&path);
        }
        launch(open);
    }

    fn notify(self: Pin<&mut Self>, id: i32, title: &QString, text: &QString) {
        // the text may hold signs that mean bold or a link there
        let (title, text, qt) = (title.to_string(), text.to_string().replace('&', "&amp;").replace('<', "&lt;"), self.qt_thread());
        // shortcut: while it shows, other accounts on this computer can read it in the list of processes. Until we speak D-Bus ourselves
        // each one waits for a click for ten minutes with two small helpers, so only a few may
        static WAITING: AtomicUsize = AtomicUsize::new(0);
        let waiting = WAITING.fetch_add(1, Ordering::Relaxed);
        if waiting >= 20 {
            WAITING.fetch_sub(1, Ordering::Relaxed);
            return; // a page that sends them in a loop
        }
        thread::spawn(move || {
            let send = |more: &[&str]| helper("timeout").args(["600", "notify-send", "-a", TITLE]).args(more).args(["--", &title, &text]).stdin(Stdio::null()).output();
            let many = waiting >= 5;
            let sent = send(if many { &[] } else { &["--action=default=Open", "--activation-token-fd=2"] });
            WAITING.fetch_sub(1, Ordering::Relaxed);
            let Ok(out) = sent else { return };
            if out.status.code() == Some(1) && !many {
                let _ = send(&[]); // an older one knows no actions
            }
            let clicked = String::from_utf8_lossy(&out.stdout).trim() == "default";
            let token = String::from_utf8_lossy(&out.stderr).trim().lines().last().unwrap_or("").to_string();
            let _ = qt.queue(move |store| {
                if clicked {
                    qobject::use_token(&QString::from(&token));
                }
                store.notified(id, clicked);
            });
        });
    }

    /// Gives a finished file a name people can find, in the folder where it is.
    fn keep_file(&self, from: &QString, name: &QString) -> QString {
        let from = PathBuf::from(from.to_string());
        QString::from(&*rename(&from, &from.with_file_name(name.to_string()), false).unwrap_or(from).to_string_lossy())
    }

    fn exists(&self, path: &QString) -> bool { Path::new(&path.to_string()).exists() }

    fn probe(self: Pin<&mut Self>, host: &QString, port: i32) {
        let (host, qt) = (host.to_string(), self.qt_thread());
        thread::spawn(move || {
            let what = reach(&host, port as u16);
            let _ = qt.queue(move |store| store.probed(QString::from(&host), QString::from(what)));
        });
    }

    fn move_file(self: Pin<&mut Self>, id: i32, from: &QString, to: &QString, over: bool) {
        let (from, to, qt) = (PathBuf::from(from.to_string()), PathBuf::from(to.to_string()), self.qt_thread());
        thread::spawn(move || {
            let (path, why) = place(&from, &to, over);
            let _ = qt.queue(move |store| store.moved(id, QString::from(&*path.to_string_lossy()), QString::from(&why)));
        });
    }

    fn page_first(&self, keys: &QString) { qobject::page_first(keys) }

    fn set_pace(&self, pictures: i32, watched: i32) { qobject::draw_at_most(pictures, watched) }

    fn rest_unseen(&self, rest: bool) { qobject::rest_unseen(rest) }

    fn has_touchpad(&self) -> bool { fs::read_to_string("/proc/bus/input/devices").is_ok_and(|list| list.to_lowercase().contains("touchpad")) }

    fn on_battery(&self) -> bool { on_battery(&power()) }

    fn is_default(&self) -> bool {
        let out = Command::new("xdg-settings").args(["get", "default-web-browser"]).stderr(Stdio::null()).output();
        out.is_ok_and(|o| String::from_utf8_lossy(&o.stdout).trim() == format!("{NAME}.desktop"))
    }

    fn make_default(&self) -> bool {
        quiet("xdg-settings").args(["set", "default-web-browser", &format!("{NAME}.desktop")]).status().is_ok_and(|s| s.success())
    }

    fn forget_sites(&self) -> bool { !private() && fs::write(data_dir().join("forget-sites"), "").is_ok() }

    fn tiling(&self) -> bool {
        let desktop = env::var("XDG_CURRENT_DESKTOP").unwrap_or_default().to_lowercase();
        let tilers = ["niri", "hyprland", "sway", "river", "i3", "bspwm", "dwm", "dwl", "mango", "awesome", "xmonad", "qtile", "herbstluftwm"];
        desktop.split(':').any(|d| tilers.contains(&d))
    }

    fn about(&self) -> QString {
        QString::from(&json!({
            "name": TITLE, "version": env!("CARGO_PKG_VERSION"), "engine": qobject::engine().to_string(),
        }).to_string())
    }

    fn keys(&self, key: i32, modifiers: i32) -> QString {
        qobject::key_name(key, modifiers)
    }

    fn private_window(&self, address: &QString) {
        let mut window = copy(quiet(&program().to_string_lossy()));
        window.arg("--private").env(PRIVATE_ADDRESS, address.to_string());
        launch(window);
    }

    /// The new copy waits for this one to end; whoever calls it then closes the window.
    fn restart(&self) {
        let _ = copy(quiet("sh")).args(["-c", "while kill -0 \"$1\" 2>/dev/null; do sleep 0.1; done; shift; exec \"$@\"", "restart"])
            .arg(std::process::id().to_string()).arg(program()).args(private().then_some("--private")).spawn();
    }
}

fn field(status: &str, name: &str) -> u32 {
    status.lines().find_map(|l| l.strip_prefix(name)?.split_whitespace().next()?.parse().ok()).unwrap_or(0)
}

/// The format is from Netscape times: <H3> names a folder, the <DL> after it holds its links, tags are often not closed.
fn parse_marks(html: &str) -> Vec<Value> {
    let (mut found, mut folders, mut next) = (Vec::new(), Vec::new(), String::new());
    for piece in html.split('<').skip(1) {
        let Some((tag, text)) = piece.split_once('>') else { continue };
        let (name, attributes) = tag.split_once(char::is_whitespace).unwrap_or((tag, ""));
        let text = unescape(text.trim());
        match name.to_ascii_lowercase().as_str() {
            // the bookmarks bar is not a folder anybody made
            "h3" => next = if attributes.to_ascii_uppercase().contains("PERSONAL_TOOLBAR_FOLDER=\"TRUE\"") { String::new() } else { text },
            "dl" => folders.push(std::mem::take(&mut next)),
            "/dl" => drop(folders.pop()),
            "a" => {
                let start = attributes.to_ascii_uppercase().find("HREF=\"").map(|at| at + 6);
                let url = start.and_then(|at| attributes[at..].split_once('"')).map(|(url, _)| unescape(url)).unwrap_or_default();
                if url.starts_with("http://") || url.starts_with("https://") {
                    let folder = folders.iter().filter(|f| !f.is_empty()).cloned().collect::<Vec<_>>().join(" / ");
                    found.push(json!({"title": if text.is_empty() { &url } else { &text }, "url": url, "folder": folder}));
                }
            }
            _ => {}
        }
    }
    found
}

fn unescape(text: &str) -> String {
    text.replace("&lt;", "<").replace("&gt;", ">").replace("&quot;", "\"").replace("&#39;", "'").replace("&amp;", "&")
}

/// What a process and everything below it use together.
fn family(all: &[(u32, u32, u32)], root: u32) -> u32 {
    let own = all.iter().find(|p| p.0 == root).map_or(0, |p| p.2);
    own + all.iter().filter(|p| p.1 == root && p.0 != root).map(|p| family(all, p.0)).sum::<u32>()
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::os::unix::fs::PermissionsExt;

    #[test]
    fn says_why_a_site_is_not_reached() {
        let there = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
        let port = there.local_addr().unwrap().port();
        assert_eq!(reach("127.0.0.1", port), "there");
        drop(there);
        assert_eq!(reach("127.0.0.1", port), "refused");
    }

    #[test]
    fn only_the_own_battery_counts() {
        let dir = env::temp_dir().join(format!("traevl-power-{}", std::process::id()));
        let put = |name: &str, files: &[(&str, &str)]| {
            fs::create_dir_all(dir.join(name)).unwrap();
            files.iter().for_each(|(file, text)| fs::write(dir.join(name).join(file), format!("{text}\n")).unwrap());
        };
        assert!(!on_battery(&dir)); // a desktop computer
        put("mouse", &[("type", "Battery"), ("scope", "Device"), ("status", "Discharging")]);
        put("AC0", &[("type", "Mains"), ("online", "1")]);
        put("BAT0", &[("type", "Battery"), ("status", "Full")]);
        assert!(!on_battery(&dir));
        put("BAT0", &[("status", "Discharging")]);
        assert!(on_battery(&dir));
        fs::remove_dir_all(dir).unwrap();
    }

    #[test]
    fn downloads_find_their_place() {
        let dir = env::temp_dir().join(format!("traevl-place-{}", std::process::id()));
        fs::create_dir_all(dir.join("there")).unwrap();
        let part = dir.join(".a.zip.part");
        let put = || fs::write(&part, "x").unwrap();
        put();
        assert_eq!(place(&part, &dir.join("there/b.zip"), false), (dir.join("there/b.zip"), String::new()));
        put();
        let (path, why) = place(&part, &dir.join("nowhere/c.zip"), false); // it can't go there, but it isn't lost
        assert!(path == dir.join("c.zip") && path.exists() && !why.is_empty() && !part.exists());
        put();
        assert_eq!(place(&part, &dir.join("nowhere/c.zip"), false).0, dir.join("c (1).zip")); // nor hidden behind another one
        put();
        fs::create_dir_all(dir.join("e.zip/x")).unwrap(); // the same folder: it must not be taken for its own copy
        assert_eq!(place(&part, &dir.join("e.zip"), true).0, dir.join("e (1).zip"));
        put();
        fs::create_dir_all(dir.join("full/d.zip/x")).unwrap(); // nothing may stay half done where it can't go
        assert_eq!(place(&part, &dir.join("full/d.zip"), true).0, dir.join("d.zip"));
        assert_eq!(fs::read_dir(dir.join("full")).unwrap().count(), 1);
        put();
        assert_eq!(place(&part, &dir.join("there/b.zip"), false).0, dir.join("there/b (1).zip")); // somebody was faster
        put();
        assert_eq!(place(&part, &dir.join("there/b.zip"), true).0, dir.join("there/b.zip"));
        put();
        place(&part, Path::new(""), false);
        assert!(!part.exists());
        fs::remove_dir_all(dir).unwrap();
    }

    #[test]
    fn lookalikes() {
        for same in ["https://apple.com/a?b", "https://www.háčkyčárky.cz/ž", "https://żółw.pl", "http://127.0.0.1:80/", "file:///home/а", "about:blank", "", "https://a.cz/аррӏе.com"] { assert_eq!(honest(same), same) }
        assert_eq!(honest("https://аррӏе.com/login?a=ř"), "https://xn--80ak6aa92e.com/login?a=ř");
        assert_eq!(honest("https://аpple.com"), "https://xn--pple-43d.com");
        assert_eq!(honest("http://me@аpple.localhost:81/#x"), "http://xn--pple-43d.localhost:81/#x");
        assert_eq!(honest("https://www.mybank.cz:443-login@evil.com/a@b"), "https://evil.com/a@b");
        assert_eq!(honest("https://a@b@evil.com"), "https://evil.com");
    }

    #[test]
    fn files() {
        let folder = env::temp_dir().join(format!("{NAME}-test-{}", std::process::id()));
        let file = folder.join("a.json");
        write_private(&file, "{\"a\":1}").unwrap();
        write_private(&file, "{\"a\":2}").unwrap();
        assert_eq!(read_json(&file).unwrap()["a"], 2);
        assert_eq!(fs::metadata(&file).unwrap().permissions().mode() & 0o777, 0o600);
        fs::write(&file, "{broken").unwrap();
        assert!(read_json(&file).is_none());
        assert_eq!(fs::read_to_string(folder.join("a.damaged")).unwrap(), "{broken");
        fs::write(&file, b"[\xff").unwrap();
        assert!(read_json(&file).is_none() && !file.exists());
        assert_eq!(fs::read(folder.join("a.damaged2")).unwrap(), b"[\xff");
        assert_eq!(fs::read_to_string(folder.join("a.damaged")).unwrap(), "{broken");
        // to another disk
        let there = Path::new("/dev/shm").join(folder.file_name().unwrap());
        fs::create_dir_all(&there).unwrap();
        fs::write(folder.join("big"), vec![7; 300_000]).unwrap();
        let (path, why) = place(&folder.join("big"), &there.join("big"), false);
        assert_eq!((path, why.as_str()), (there.join("big"), ""));
        assert!(fs::read(there.join("big")).unwrap() == vec![7; 300_000] && !folder.join("big").exists());
        assert_eq!(fs::read_dir(&there).unwrap().count(), 1);
        fs::remove_dir_all(there).unwrap();
        fs::remove_dir_all(folder).unwrap();
    }

    #[test]
    fn bookmarks_of_other_browsers() {
        let html = "<!DOCTYPE NETSCAPE-Bookmark-file-1>\n<TITLE>Bookmarks</TITLE>\n<H1>Bookmarks</H1>\n<DL><p>\n\
            <DT><H3 ADD_DATE=\"1\" PERSONAL_TOOLBAR_FOLDER=\"true\">Bar</H3>\n<DL><p>\n\
            <DT><A HREF=\"https://a.cz/?x=1&amp;y=2\" ICON=\"data:image/png;base64,AA==\">Žába &amp; spol</A>\n\
            <DT><H3>School</H3>\n<DL><p>\n<DT><A HREF=\"http://b.cz/\"></A>\n<DT><H3>Maths</H3>\n<DL><p>\n\
            <DT><a href=\"https://c.cz/\">C</a>\n</DL><p>\n</DL><p>\n</DL><p>\n\
            <DT><A HREF=\"javascript:alert(1)\">No</A>\n<DT><A HREF=\"https://d.cz/\">D</A>\n</DL>";
        assert_eq!(json!(parse_marks(html)), json!([
            {"url": "https://a.cz/?x=1&y=2", "title": "Žába & spol", "folder": ""},
            {"url": "http://b.cz/", "title": "http://b.cz/", "folder": "School"},
            {"url": "https://c.cz/", "title": "C", "folder": "School / Maths"},
            {"url": "https://d.cz/", "title": "D", "folder": ""},
        ]));
        assert!(parse_marks("no bookmarks < here").is_empty());
    }

    #[test]
    fn memory_of_a_family() {
        assert_eq!(family(&[(1, 0, 5), (2, 1, 10), (3, 2, 20), (4, 1, 40), (9, 0, 99)], 1), 75);
        assert_eq!(field("Name:\tx\nRssAnon:\t  123 kB\n", "RssAnon:"), 123);
    }

    #[test]
    fn font_file() {
        let file = fonts_file(&["/f/Inter.ttf".into(), "/f/<evil>.ttf".into()]);
        assert!(file.contains("<glob>/f/Inter.ttf</glob>") && !file.contains("evil") && file.contains("<glob>*/noto*</glob>"), "{file}");
    }

    #[test]
    fn flags() {
        assert_eq!(chromium_flags(&json!({})), ["--site-per-process", "--process-per-site", "--enable-blink-features=ReduceHardwareConcurrency,ReduceScreenSize", "--blink-settings=autoplayPolicy=2"]);
        assert_eq!(chromium_flags(&json!({ "disguise": false, "isolate": false, "shareProcesses": false, "gpu": false, "autoplay": true, "flags": " --a  --b"})), ["--disable-gpu", "--a", "--b"]);
    }
}

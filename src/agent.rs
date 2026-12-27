//! The connection of the browser-mcp extension, made by the browser itself: an AI agent's MCP server listens on this
//! computer, we connect to it and answer its requests. The requests themselves are carried out in ui/Agent.qml.
//!
//! Address, token, blocked sites and page scripts come from the folder that browser-mcp prepares for its extension,
//! so they always fit the installed server. The token stays in this file: it is never sent, shown or logged.

use crate::store;
use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::QString;
use data_encoding::{BASE64, HEXLOWER};
use hmac::{Hmac, KeyInit, Mac};
use serde_json::{json, Value};
use sha2::Sha256;
use std::io::{self, Read, Write};
use std::net::{IpAddr, Ipv4Addr, Shutdown, SocketAddr, TcpStream};
use std::path::PathBuf;
use std::pin::Pin;
use std::sync::{Arc, Condvar, Mutex};
use std::time::{Duration, Instant};
use std::{env, fs, thread};
use tungstenite::client::IntoClientRequest;
use tungstenite::handshake::client::generate_key;
use tungstenite::protocol::Role;
use tungstenite::{Message, WebSocket};
use url::{Host, Url};

/// Says honestly what connects. browser-mcp must accept it, see README.md.
const ORIGIN: &str = "builtin-agent://browser";

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
    }

    unsafe extern "RustQt" {
        #[qobject]
        #[qml_element]
        type AgentLink = super::AgentLinkRust;

        /// missing, waiting, connected, refused or stranger.
        #[qsignal]
        fn changed(self: Pin<&mut AgentLink>, status: QString);
        /// A request as JSON: {id, method, params}.
        #[qsignal]
        fn asked(self: Pin<&mut AgentLink>, request: QString);

        /// News about sessions and requests that were called off, as JSON.
        #[qsignal]
        fn told(self: Pin<&mut AgentLink>, news: QString);

        /// Port 0 is the one that browser-mcp was set up with. Another one belongs to a job that this browser started.
        #[qinvokable]
        fn start(self: Pin<&mut AgentLink>, port: i32);
        /// Where the installed browser-mcp is, or nothing.
        #[qinvokable]
        fn server(self: &AgentLink) -> QString;
        #[qinvokable]
        fn answer(self: &AgentLink, text: &QString);
        /// The entry of the blocked list that covers this address, or nothing. `more` are the user's own entries.
        #[qinvokable]
        fn blocked(self: &AgentLink, more: &QString, address: &QString) -> QString;
        /// Is it a full http or https address?
        #[qinvokable]
        fn web(self: &AgentLink, address: &QString) -> bool;
        /// A page script of the extension.
        #[qinvokable]
        fn source(self: &AgentLink, name: &QString) -> QString;
        /// Where a picture of a page may lie for a moment.
        #[qinvokable]
        #[cxx_name = "pictureFile"]
        fn picture_file(self: &AgentLink, png: bool) -> QString;
        /// That picture as a data: address. The file is gone afterwards.
        #[qinvokable]
        #[cxx_name = "takePicture"]
        fn take_picture(self: &AgentLink, file: &QString) -> QString;
    }

    impl cxx_qt::Threading for AgentLink {}
}

#[derive(Default)]
struct Line {
    over: Mutex<bool>,
    ended: Condvar,
    out: Mutex<Option<TcpStream>>,
    blocked: Mutex<Vec<String>>,
}

#[derive(Default)]
pub struct AgentLinkRust {
    line: Arc<Line>,
}

impl Drop for AgentLinkRust {
    fn drop(&mut self) {
        *self.line.over.lock().unwrap() = true;
        self.line.ended.notify_all();
        if let Some(stream) = &*self.line.out.lock().unwrap() {
            let _ = stream.shutdown(Shutdown::Both);
        }
    }
}

/// The reading thread and the window both write, so a message goes out whole or not at all.
struct Stream(TcpStream, Arc<Line>);
impl Read for Stream {
    fn read(&mut self, buffer: &mut [u8]) -> io::Result<usize> { self.0.read(buffer) }
}
impl Write for Stream {
    fn write(&mut self, data: &[u8]) -> io::Result<usize> {
        let _alone = self.1.out.lock().unwrap();
        // half a message is worth nothing, so a server that reads too slowly loses the connection
        within(&mut self.0, data, WAIT).map(|()| data.len()).inspect_err(|_| drop(self.0.shutdown(Shutdown::Both)))
    }
    fn flush(&mut self) -> io::Result<()> { Ok(()) }
}

/// The window waits while it answers, so a server that was paused must not freeze it.
const WAIT: Duration = Duration::from_secs(2);

/// Writes all of it in this time or fails. A timeout of the socket alone starts anew with every piece that gets through.
fn within(stream: &mut TcpStream, mut data: &[u8], time: Duration) -> io::Result<()> {
    let end = Instant::now() + time;
    while !data.is_empty() {
        let left = end.saturating_duration_since(Instant::now());
        if left.is_zero() { return Err(io::ErrorKind::TimedOut.into()) }
        stream.set_write_timeout(Some(left))?;
        match stream.write(data) {
            Ok(0) => return Err(io::ErrorKind::WriteZero.into()),
            Ok(sent) => data = &data[sent..],
            Err(e) if e.kind() == io::ErrorKind::Interrupted => {}
            Err(e) => return Err(e),
        }
    }
    Ok(())
}

fn prepared(name: &str) -> PathBuf {
    store::data_dir().with_file_name("browser-mcp").join("extension-chromium").join(name)
}

/// The extension's config.js: `const CONFIG = {…};`
fn config() -> Option<Value> {
    let text = fs::read_to_string(prepared("config.js")).ok()?;
    serde_json::from_str(text.trim().strip_prefix("const CONFIG =")?.trim_end_matches(';')).ok()
}

/// Only a server on this computer is ever contacted.
fn local(endpoint: &str) -> Option<SocketAddr> {
    let url = Url::parse(endpoint).ok().filter(|u| u.scheme() == "ws")?;
    let ip: IpAddr = match url.host()? {
        Host::Ipv4(ip) => ip.into(),
        Host::Ipv6(ip) => ip.into(),
        Host::Domain(name) => (name == "localhost").then_some(Ipv4Addr::LOCALHOST)?.into(),
    };
    Some(SocketAddr::new(ip, url.port_or_known_default()?)).filter(|_| ip.is_loopback())
}

/// With both ends of the connection in it: a program that got in between has another one, so it can't pass the proof on.
fn proof(token: &str, side: &str, ends: &str, ours: &str, theirs: &str) -> Hmac<Sha256> {
    let mut mac = Hmac::<Sha256>::new_from_slice(token.as_bytes()).expect("any length will do");
    mac.update(format!("{side}:{ends}|{ours}|{theirs}").as_bytes());
    mac
}

/// One connection, from the handshake to its end. Says how it ended.
fn talk(line: &Arc<Line>, id: &str, port: i32, tell: &impl Fn(&str, String)) -> &'static str {
    let Some(config) = config() else { return "missing" };
    let (Some(endpoint), Some(token)) = (config["endpoint"].as_str(), config["token"].as_str().filter(|t| !t.is_empty())) else { return "missing" };
    *line.blocked.lock().unwrap() = config["blocked"].as_array().into_iter().flatten().filter_map(|b| b.as_str().map(String::from)).collect();

    let own = format!("ws://127.0.0.1:{port}");
    let endpoint = if port > 0 { &own } else { endpoint };
    let Some((stream, ends)) = local(endpoint).and_then(|to| {
        let stream = TcpStream::connect(to).ok()?;
        let from = stream.local_addr().ok()?;
        Some((stream, format!("{from}:{}", to.port())))
    }) else { return "waiting" };
    let _ = stream.set_read_timeout(Some(Duration::from_secs(5)));
    let (Ok(spare), Ok(mut request)) = (stream.try_clone(), endpoint.into_client_request()) else { return "waiting" };
    *line.out.lock().unwrap() = Some(spare);
    if *line.over.lock().unwrap() { return "waiting" }
    request.headers_mut().insert("Origin", ORIGIN.parse().expect("a plain word"));
    let mut socket = match tungstenite::client(request, Stream(stream, line.clone())) {
        Ok((socket, _)) => socket,
        Err(tungstenite::HandshakeError::Failure(tungstenite::Error::Http(_))) => return "refused",
        Err(_) => return "waiting",
    };

    // the token never crosses the socket: each side proves that it knows it
    let ours = generate_key();
    let hello = json!({ "t": "hello", "cn": ours, "id": id, "name": crate::TITLE, "family": "chromium", "version": env!("CARGO_PKG_VERSION"), "bound": true, "can": ["jobs", "changes"] });
    if socket.send(Message::text(hello.to_string())).is_err() { return "waiting" }
    let mut trusted = false;
    while let Ok(message) = socket.read() {
        let Message::Text(text) = message else { continue };
        let Ok(m) = serde_json::from_str::<Value>(&text) else { continue };
        match m["t"].as_str() {
            Some("auth") if !trusted => {
                let theirs = m["sn"].as_str().unwrap_or("");
                let given = HEXLOWER.decode(m["proof"].as_str().unwrap_or("").as_bytes()).unwrap_or_default();
                if proof(token, "server", &ends, &ours, theirs).verify_slice(&given).is_err() { return "stranger" }
                let answer = HEXLOWER.encode(&proof(token, "client", &ends, &ours, theirs).finalize().into_bytes());
                if socket.send(Message::text(json!({ "t": "auth", "proof": answer }).to_string())).is_err() { break }
                let _ = socket.get_ref().0.set_read_timeout(None);
                trusted = true;
                tell("changed", "connected".into());
            }
            Some("req") if trusted => tell("asked", text.to_string()),
            Some("sessions" | "cancel") if trusted => tell("told", text.to_string()),
            _ => {}
        }
    }
    "waiting"
}

/// One form for a name: lower case, punycode, no port, no `*.` in front and no dot at the end.
fn host(text: &str) -> Option<String> {
    let text = text.trim();
    let cut = |t: &str, start: &str| t.get(..start.len()).filter(|s| s.eq_ignore_ascii_case(start)).map(|_| t[start.len()..].to_string());
    let text = cut(text, "view-source:").unwrap_or(text.into());
    let text = cut(&text, "blob:").unwrap_or(text);
    let text = text.trim_start_matches("*.").trim_start_matches('.');
    let url = if text.contains("://") { Url::parse(text) } else { Url::parse(&format!("https://{text}")) };
    url.ok()?.host_str().map(|h| h.trim_end_matches('.').to_lowercase()).filter(|h| !h.is_empty())
}

fn covering(list: impl Iterator<Item = String>, address: &str) -> Option<String> {
    let name = host(address)?;
    list.filter_map(|b| host(&b)).find(|b| name == *b || name.ends_with(&format!(".{b}")))
}

fn is_web(address: &str) -> bool {
    Url::parse(address).is_ok_and(|u| matches!(u.scheme(), "http" | "https") && u.has_host())
}

impl qobject::AgentLink {
    fn start(self: Pin<&mut Self>, port: i32) {
        let (qt, line) = (self.qt_thread(), self.rust().line.clone());
        thread::spawn(move || {
            let tell = |what: &str, text: String| {
                let (what, text) = (what.to_string(), QString::from(&text));
                let _ = qt.queue(move |link| match &*what {
                    "asked" => link.asked(text),
                    "told" => link.told(text),
                    _ => link.changed(text),
                });
            };
            let (id, mut pause) = (generate_key(), 0.3);
            loop {
                let end = talk(&line, &id, port, &tell);
                *line.out.lock().unwrap() = None;
                tell("changed", end.into());
                if end == "missing" { return }   // people without browser-mcp pay nothing for it
                // as patient as the extension: later every 10 s. The server of an own job starts in a second or two
                let (over, _) = line.ended.wait_timeout_while(line.over.lock().unwrap(), Duration::from_secs_f64(pause), |over| !*over).unwrap();
                if *over { return }
                pause = if port > 0 { 0.3 } else { (pause * 2.0).min(10.0) };
            }
        });
    }

    fn answer(&self, text: &QString) {
        let Some(stream) = self.rust().line.out.lock().unwrap().as_ref().and_then(|s| s.try_clone().ok()) else { return };
        let mut socket = WebSocket::from_raw_socket(Stream(stream, self.rust().line.clone()), Role::Client, None);
        let _ = socket.send(Message::text(text.to_string()));
    }

    fn blocked(&self, more: &QString, address: &QString) -> QString {
        let mut list = self.rust().line.blocked.lock().unwrap().clone();
        list.extend(more.to_string().split([' ', ',', '\n']).filter(|b| !b.is_empty()).map(String::from));
        QString::from(&covering(list.into_iter(), &address.to_string()).unwrap_or_default())
    }

    fn server(&self) -> QString {
        let server = config().and_then(|c| c["server"].as_str().map(PathBuf::from)).filter(|s| s.is_file());
        QString::from(&*server.unwrap_or_default().to_string_lossy())
    }

    fn web(&self, address: &QString) -> bool { is_web(&address.to_string()) }

    fn source(&self, name: &QString) -> QString {
        QString::from(&fs::read_to_string(prepared(&name.to_string())).unwrap_or_default())
    }

    fn picture_file(&self, png: bool) -> QString {
        let folder = env::var_os("XDG_RUNTIME_DIR").map(PathBuf::from).unwrap_or_else(store::cache_dir);
        QString::from(&*folder.join(format!("{}-agent-{}.{}", crate::NAME, std::process::id(), if png { "png" } else { "jpg" })).to_string_lossy())
    }

    fn take_picture(&self, file: &QString) -> QString {
        let file = file.to_string();
        let data = fs::read(&file).unwrap_or_default();
        let _ = fs::remove_file(&file);
        let kind = if file.ends_with("png") { "png" } else { "jpeg" };
        QString::from(&if data.is_empty() { String::new() } else { format!("data:image/{kind};base64,{}", BASE64.encode(&data)) })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn blocked_sites_in_every_spelling() {
        let hit = |list: &str, address: &str| covering(list.split(' ').map(String::from), address).is_some();
        for address in ["https://bank.cz/", "https://my.bank.cz/a?b", "HTTPS://BANK.CZ", "https://bank.cz./", "bank.cz", "http://bank.cz:8080/x", "https://you@bank.cz/", "https://bank.cz\\@shop.cz/",
            "blob:https://bank.cz/123", "view-source:https://bank.cz/"] {
            assert!(hit("shop.org *.bank.cz", address), "{address}");
            assert!(hit("https://Bank.cz:443/login", address), "{address}");
        }
        for address in ["https://notbank.cz/", "https://bank.cz.evil.com/", "https://shop.cz/?u=bank.cz", "https://bank.cz@shop.cz/", "", "about:blank"] {
            assert!(!hit("bank.cz", address), "{address}");
        }
        assert!(hit("háček.cz", &format!("https://{}/", host("háček.cz").unwrap())));
        assert!(hit("127.0.0.1", "http://127.1:80/"));
    }

    #[test]
    fn only_web_addresses() {
        for good in ["https://example.com", "http://localhost:3000/a"] { assert!(is_web(good), "{good}") }
        for bad in ["file:///etc/passwd", "javascript:alert(1)", "data:text/html,x", "about:blank", "chrome://version", "example.com", "blob:https://a.cz/1", "view-source:https://a.cz", ""] { assert!(!is_web(bad), "{bad}") }
    }

    #[test]
    fn only_this_computer() {
        for good in ["ws://127.0.0.1:8787", "ws://[::1]:9000/", "ws://localhost:1"] { assert!(local(good).is_some(), "{good}") }
        for bad in ["ws://192.0.2.1:8787", "http://127.0.0.1:8787", "ws://127.0.0.1.evil.invalid:1", ""] { assert!(local(bad).is_none(), "{bad}") }
    }

    #[test]
    fn proof_is_the_servers_hmac() {
        // node: crypto.createHmac("sha256", "secret").update("server:80|a|b").digest("hex")
        let expected = std::process::Command::new("node").args(["-p", r#"crypto.createHmac("sha256","secret").update("server:80|a|b").digest("hex")"#]).output();
        if let Ok(out) = expected { assert_eq!(HEXLOWER.encode(&proof("secret", "server", "80", "a", "b").finalize().into_bytes()), String::from_utf8_lossy(&out.stdout).trim()) }
    }
}

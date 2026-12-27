//! A job that the user gives to an agent in the browser: the user's own Claude Code works on it with nothing but this
//! browser's tools. It has no shell, no files, no settings and no other connections, so a hostile page that talks it
//! into something can reach the browser at most. It signs in by itself, this program never sees how.
//!
//! The process lives as long as the job, and ends with the browser (see `ai::helper`).

use crate::ai::{find_program, helper};
use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::QString;
use serde_json::{json, Value};
use std::io::{BufRead, BufReader, Read, Write};
use std::pin::Pin;
use std::process::{Child, Command, Stdio};
use std::sync::{mpsc, Arc, Mutex};
use std::thread;

const MOST_TURNS: &str = "300";

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
    }

    unsafe extern "RustQt" {
        #[qobject]
        #[qml_element]
        type Worker = super::WorkerRust;

        /// Something it did or said, as Claude Code's own JSON.
        #[qsignal]
        fn heard(self: Pin<&mut Worker>, event: QString);
        /// The process is gone. `why` is empty when it ended as it should.
        #[qsignal]
        fn ended(self: Pin<&mut Worker>, why: QString);

        /// {server, port, model, effort, system, files, prompt}
        #[qinvokable]
        fn start(self: Pin<&mut Worker>, options: &QString);
        /// Another message from the user. It reads it before its next step.
        #[qinvokable]
        fn say(self: &Worker, text: &QString) -> bool;
        /// No more messages will come, so it ends after the answer.
        #[qinvokable]
        fn finish(self: &Worker);
        #[qinvokable]
        fn stop(self: &Worker);
        /// A port that nothing uses now.
        #[qinvokable]
        #[cxx_name = "freePort"]
        fn free_port(self: &Worker) -> i32;
    }

    impl cxx_qt::Threading for Worker {}
}

#[derive(Default)]
struct Run {
    child: Option<Child>,
    input: Option<mpsc::Sender<String>>,   // closing it closes the input of the process
    stopped: bool,
}

#[derive(Default)]
pub struct WorkerRust {
    run: Arc<Mutex<Run>>,
}

impl Drop for WorkerRust {
    fn drop(&mut self) {
        end(&self.run);
    }
}

fn end(run: &Mutex<Run>) {
    let mut run = run.lock().unwrap();
    run.stopped = true;
    run.input = None;
    if let Some(child) = &run.child {
        let _ = Command::new("kill").arg(child.id().to_string()).stderr(Stdio::null()).status();
    }
}

fn message(text: &str) -> String {
    json!({"type": "user", "message": {"role": "user", "content": text}}).to_string() + "\n"
}

fn command(options: &Value) -> Command {
    let text = |key: &str| options[key].as_str().unwrap_or_default();
    let node = find_program("node").unwrap_or_else(|| "node".into());
    let tools = json!({"mcpServers": {"browser": {"command": node, "args": [text("server")], "env": {
        "BROWSER_MCP_PORT": options["port"].to_string(), "BROWSER_MCP_NO_COPY": "1", "BROWSER_MCP_INSIDE": "1", "BROWSER_MCP_FILES": text("files")}}}});
    let mut command = helper("claude");
    command
        .args(["-p", "--model", text("model"), "--effort", text("effort"), "--system-prompt", text("system")])
        // --restricted ignores the user's settings, --tools "" takes away everything that isn't the browser
        .args(["--restricted", "--tools", "", "--disable-slash-commands", "--strict-mcp-config", "--mcp-config", &tools.to_string()])
        .args(["--allowedTools", "mcp__browser", "--permission-mode", "dontAsk", "--permission-prompts", "none"])
        .args(["--input-format", "stream-json", "--output-format", "stream-json", "--verbose"])
        .args(["--no-session-persistence", "--max-turns", MOST_TURNS])
        // a question to the user may wait for hours, and the job waits with it
        .env("CLAUDE_CODE_MCP_AUTO_BACKGROUND_MS", "0")
        .env("CLAUDE_CODE_MCP_TOOL_IDLE_TIMEOUT", "0")
        .current_dir("/");
    command
}

/// Only what the interface shows. A page can be long, so results of tools stay out.
fn worth_showing(line: &str) -> bool {
    serde_json::from_str::<Value>(line).is_ok_and(|e| matches!(e["type"].as_str(), Some("assistant" | "result")))
}

fn work(run: &Mutex<Run>, options: &Value, tell: impl Fn(&str)) -> String {
    let child = command(options).stdin(Stdio::piped()).stdout(Stdio::piped()).stderr(Stdio::piped()).spawn();
    let mut child = match child {
        Ok(child) => child,
        Err(error) => return format!("setpriv: {error}"),
    };
    let (mut input, output, mut errors) = (child.stdin.take().unwrap(), child.stdout.take().unwrap(), child.stderr.take().unwrap());
    // a thread of its own writes: a process that doesn't read would hold up whoever waits for it, in the end the window
    let (say, said) = mpsc::channel::<String>();
    let _ = say.send(message(options["prompt"].as_str().unwrap_or_default()));
    let stopped = {
        let mut run = run.lock().unwrap();
        (run.child, run.input) = (Some(child), Some(say));
        run.stopped
    };
    thread::spawn(move || for text in said { if input.write_all(text.as_bytes()).is_err() { break } });
    if stopped {
        end(run);
    }
    // read beside the output: a full pipe would stop the process
    let complaints = thread::spawn(move || {
        let mut text = Vec::new();
        let _ = errors.read_to_end(&mut text);
        String::from_utf8_lossy(&text[text.len().saturating_sub(600)..]).trim().to_string()
    });
    for line in BufReader::new(output).lines().map_while(Result::ok) {
        if worth_showing(&line) {
            tell(&line);
        }
    }
    let child = run.lock().unwrap().child.take();
    let fine = child.is_none_or(|mut child| child.wait().is_ok_and(|status| status.success()));
    let why = complaints.join().unwrap_or_default();
    match (fine, why.is_empty()) {
        (true, _) => String::new(),
        (false, true) => "Claude Code ended without saying why.".into(),
        (false, false) => why,
    }
}

impl qobject::Worker {
    fn start(self: Pin<&mut Self>, options: &QString) {
        let options: Value = serde_json::from_str(&options.to_string()).unwrap_or_default();
        let (qt, run) = (self.qt_thread(), self.rust().run.clone());
        *run.lock().unwrap() = Run::default();
        thread::spawn(move || {
            let why = work(&run, &options, |line| {
                let line = QString::from(line);
                let _ = qt.queue(move |worker| worker.heard(line));
            });
            let _ = qt.queue(move |worker| worker.ended(QString::from(&why)));
        });
    }

    fn say(&self, text: &QString) -> bool {
        self.rust().run.lock().unwrap().input.as_ref().is_some_and(|input| input.send(message(&text.to_string())).is_ok())
    }

    fn finish(&self) {
        self.rust().run.lock().unwrap().input = None;
    }

    fn stop(&self) {
        end(&self.rust().run);
    }

    fn free_port(&self) -> i32 {
        std::net::TcpListener::bind(("127.0.0.1", 0)).and_then(|l| l.local_addr()).map_or(0, |a| a.port().into())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn an_agent_gets_nothing_but_the_browser() {
        let command = command(&json!({"server": "/x/index.mjs", "port": 4321, "model": "m", "effort": "low", "system": "s", "files": "/down", "prompt": "p"}));
        let args: Vec<String> = command.get_args().map(|a| a.to_string_lossy().into()).collect();
        let after = |name: &str| args[args.iter().position(|a| a == name).unwrap() + 1].clone();
        assert_eq!(after("--tools"), "");
        assert_eq!(after("--allowedTools"), "mcp__browser");
        assert_eq!(after("--permission-mode"), "dontAsk");
        for flag in ["--restricted", "--strict-mcp-config"] {
            assert!(args.iter().any(|a| a == flag), "{flag}");
        }
        let tools: Value = serde_json::from_str(&after("--mcp-config")).unwrap();
        assert_eq!(tools["mcpServers"].as_object().unwrap().len(), 1);
        assert_eq!(tools["mcpServers"]["browser"]["env"]["BROWSER_MCP_PORT"], "4321");
        assert!(!args.iter().any(|a| a.contains("dangerously")));
    }

    #[test]
    fn what_is_shown() {
        assert!(worth_showing(r#"{"type":"assistant","message":{}}"#) && worth_showing(r#"{"type":"result"}"#));
        assert!(!worth_showing(r#"{"type":"user"}"#) && !worth_showing("noise") && !worth_showing(r#"{"type":"system","subtype":"init"}"#));
    }
}

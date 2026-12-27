//! Spelling. The engine checks the words itself, but it comes without dictionaries: we take those of LibreOffice once
//! and turn them into the engine's own form with the program that Qt has for it.

use crate::{ai::helper, store};
use std::path::{Path, PathBuf};
use std::process::Stdio;
use std::{env, fs};

const SOURCE: &str = "https://raw.githubusercontent.com/LibreOffice/dictionaries/master";
/// Only those that Qt's program can read: it crashes on the Hungarian and Ukrainian ones.
pub const KNOWN: &[(&str, &str)] = &[
    ("cs", "cs_CZ/cs_CZ"), ("de", "de/de_DE_frami"), ("en", "en/en_US"), ("en-GB", "en/en_GB"), ("es", "es/es_ES"), ("it", "it_IT/it_IT"),
    ("nl", "nl_NL/nl_NL"), ("pl", "pl_PL/pl_PL"), ("pt", "pt_PT/pt_PT"), ("ru", "ru_RU/ru_RU"), ("sk", "sk_SK/sk_SK"),
];

pub fn folder() -> PathBuf { store::data_dir().join("dictionaries") }

fn file(code: &str) -> PathBuf { folder().join(format!("{code}.bdic")) }

pub fn ready(code: &str) -> bool { file(code).is_file() }

/// The languages of this computer, two letters each. Many people have English words but the dates of their own country.
pub fn spoken() -> Vec<String> {
    let set = |name: &str| env::var(name).ok().filter(|value| !value.is_empty());
    match set("LC_ALL") {
        Some(all) => languages([all].into_iter()),   // it stands above the others
        None => languages(["LANG", "LC_CTYPE", "LC_TIME", "LC_MONETARY"].into_iter().filter_map(set)),
    }
}

fn languages(settings: impl Iterator<Item = String>) -> Vec<String> {
    let mut list = Vec::new();
    for setting in settings {
        let code = setting.split(['_', '.', '@']).next().unwrap_or("").to_lowercase();
        if code.len() == 2 && !list.contains(&code) {
            list.push(code);
        }
    }
    list
}

/// Downloads a dictionary and converts it. `tools` is where Qt keeps its programs.
pub fn fetch(code: &str, tools: &Path) -> Result<(), String> {
    let (_, from) = KNOWN.iter().find(|(known, _)| *known == code).ok_or("no dictionary for this language")?;
    let place = folder().join(format!("{code}.part"));
    let _ = fs::remove_dir_all(&place);
    fs::create_dir_all(&place).map_err(|e| e.to_string())?;
    let got = (|| {
        for end in ["aff", "dic"] {
            let mut curl = helper("curl");
            curl.args(["-sSfL", "--compressed", "--proto", "=https", "--proto-redir", "=https", "--max-time", "120", "--max-filesize", "30000000", "-o"]);
            if !curl.arg(place.join(format!("words.{end}"))).arg(format!("{SOURCE}/{from}.{end}")).status().is_ok_and(|s| s.success()) {
                return Err("it couldn't be downloaded".to_string());
            }
        }
        let made = place.join("words.bdic");
        let done = helper("timeout").arg("60").arg(tools.join("qwebengine_convert_dict")).arg(place.join("words.dic")).arg(&made).stdout(Stdio::null()).stderr(Stdio::null()).status();
        if !done.is_ok_and(|s| s.success()) || !made.is_file() {
            return Err("Qt's program for dictionaries is missing or failed".to_string());
        }
        fs::rename(&made, file(code)).map_err(|e| e.to_string())
    })();
    let _ = fs::remove_dir_all(&place);
    got
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn languages_of_a_mixed_computer() {
        let read = |list: &[&str]| languages(list.iter().map(|s| s.to_string()));
        assert_eq!(read(&["en_US.UTF-8", "en_US.UTF-8", "cs_CZ.UTF-8", "cs_CZ"]), ["en", "cs"]);
        assert!(read(&["C.UTF-8", "POSIX", ""]).is_empty());
        assert_eq!(read(&["sr@latin"]), ["sr"]);
    }
}

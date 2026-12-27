//! Protected video, as on Netflix or Spotify, needs Widevine: a closed program by Google that nobody else may hand out.
//! Only when the user turns it on it comes from Google's own address, and its checksum has to be the one that Mozilla
//! lists for Firefox. The engine runs it in a sandboxed process of its own.

use crate::{ai::helper, store};
use data_encoding::HEXLOWER;
use serde_json::Value;
use sha2::{Digest, Sha512};
use std::path::{Path, PathBuf};
use std::process::Stdio;
use std::time::{Duration, SystemTime};
use std::{fs, io};

const LIST: &str = "https://raw.githubusercontent.com/mozilla-firefox/firefox/main/toolkit/content/gmp-sources/widevinecdm.json";
const INSIDE: &str = "_platform_specific/linux_x64/libwidevinecdm.so";

fn folder() -> PathBuf { store::data_dir().join("widevine") }

/// Google makes it for this kind of processor only.
pub fn possible() -> bool { cfg!(target_arch = "x86_64") }

pub fn library() -> Option<PathBuf> { Some(folder().join("libwidevinecdm.so")).filter(|file| file.is_file()) }

fn download(url: &str, to: &Path) -> Result<(), String> {
    let mut curl = helper("curl");
    curl.args(["-sSfL", "--proto", "=https", "--proto-redir", "=https", "--max-time", "180", "--max-filesize", "80000000", "-o"]).arg(to).arg(url);
    if curl.status().is_ok_and(|status| status.success()) { Ok(()) } else { Err("it couldn't be downloaded".into()) }
}

/// Address and SHA-512 from Mozilla's list. Whatever the list says, the file comes from Google.
fn source(list: &str) -> Option<(String, String)> {
    let list: Value = serde_json::from_str(list).ok()?;
    let one = &list["vendors"]["gmp-widevinecdm"]["platforms"]["Linux_x86_64-gcc3"];
    let (url, sum) = (one["fileUrl"].as_str()?, one["hashValue"].as_str()?.to_lowercase());
    let host = url.strip_prefix("https://")?.split('/').next()?;
    (sum.len() == 128 && (host.ends_with(".gvt1.com") || host == "www.google.com")).then(|| (url.into(), sum))
}

/// A crx file is a zip with a header in front.
fn zip(crx: &[u8]) -> Option<&[u8]> {
    let head = u32::from_le_bytes(crx.strip_prefix(b"Cr24")?.get(4..8)?.try_into().ok()?);
    crx.get(12usize.checked_add(head as usize)?..)
}

/// Services refuse old versions, so it is looked at once a week. Says whether there is a new one.
pub fn fetch() -> Result<bool, String> {
    let (folder, week) = (folder(), Duration::from_secs(7 * 86400));
    let (list, sum_file) = (folder.join("list.json"), folder.join("sum"));
    let fresh = fs::metadata(&list).and_then(|m| m.modified()).is_ok_and(|at| SystemTime::now().duration_since(at).is_ok_and(|age| age < week));
    if fresh && library().is_some() {
        return Ok(false);
    }
    let said = |e: io::Error| e.to_string();
    fs::create_dir_all(&folder).map_err(said)?;
    let part = folder.join("list.part");
    match download(LIST, &part) {
        Err(_) if library().is_some() => return Ok(false), // without a connection the one that is there will do
        got => got?,
    }
    let (url, sum) = source(&fs::read_to_string(&part).map_err(said)?).ok_or("Mozilla's list looks different now")?;
    let new = library().is_none() || fs::read_to_string(&sum_file).map_or(true, |had| had != sum);
    if new {
        let (crx, packed, unpacked) = (folder.join("crx.part"), folder.join("zip.part"), folder.join("so.part"));
        let done = (|| {
            download(&url, &crx)?;
            let data = fs::read(&crx).map_err(said)?;
            if HEXLOWER.encode(&Sha512::digest(&data)) != sum {
                return Err("its checksum is wrong".to_string());
            }
            fs::write(&packed, zip(&data).ok_or("it isn't packed as expected")?).map_err(said)?;
            let out = fs::File::create(&unpacked).map_err(said)?;
            let unzip = helper("bsdtar").arg("-xOf").arg(&packed).arg(INSIDE).stdout(out).stderr(Stdio::null()).status();
            if !unzip.is_ok_and(|status| status.success()) {
                return Err("bsdtar couldn't unpack it".into());
            }
            // a running browser keeps the old file, because the new one only takes over its name
            fs::rename(&unpacked, folder.join("libwidevinecdm.so")).and_then(|()| fs::write(&sum_file, &sum)).map_err(said)
        })();
        for file in [crx, packed, unpacked] {
            let _ = fs::remove_file(file);
        }
        done?;
    }
    fs::rename(part, list).map_err(said)?;
    Ok(new)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_google_and_only_with_a_sum() {
        let list = |url: &str, sum: &str| serde_json::json!({"vendors": {"gmp-widevinecdm": {"platforms": {"Linux_x86_64-gcc3": {"fileUrl": url, "hashValue": sum}}}}}).to_string();
        let sum = "AB".repeat(64);
        assert_eq!(source(&list("https://edgedl.me.gvt1.com/a.crx3", &sum)), Some(("https://edgedl.me.gvt1.com/a.crx3".into(), "ab".repeat(64))));
        assert_eq!(source(&list("https://gvt1.com.evil.example/a", &sum)), None);
        assert_eq!(source(&list("http://edgedl.me.gvt1.com/a", &sum)), None);
        assert_eq!(source(&list("https://edgedl.me.gvt1.com/a", "")), None);
        assert_eq!(source("{}"), None);
    }

    #[test]
    fn the_zip_in_a_crx() {
        assert_eq!(zip(b"Cr24\x03\0\0\0\x02\0\0\0hhPK.."), Some(&b"PK.."[..]));
        assert_eq!(zip(b"PK\x03\x04"), None);
        assert_eq!(zip(b"Cr24\x03\0\0\0\xff\xff\xff\xffx"), None);
    }
}

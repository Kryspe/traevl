use std::net::Ipv4Addr;

/// What was typed in the address field: an address, or a search. `service` has %s where the words go.
pub fn to_url(text: &str, service: &str) -> String {
    let text = text.trim();
    let begins = |s: &&str| text.get(..s.len()).is_some_and(|start| start.eq_ignore_ascii_case(s));
    if ["http://", "https://", "file://"].iter().any(|s| begins(s)) || text == "about:blank" {
        return text.into();
    }
    // as in other browsers: what comes after it is never an address
    if let Some(words) = text.strip_prefix('?') {
        return search(words.trim(), service);
    }
    // a file, from another program or typed. Its path is nobody's business
    if text.starts_with('/') {
        return format!("file://{}", encode(text, b"-_.~/"));
    }
    let host = &text[..text.find(['/', '?', '#']).unwrap_or(text.len())];
    let (name, port) = match host.rsplit_once(':') {
        Some((name, port)) if !port.is_empty() && port.bytes().all(|b| b.is_ascii_digit()) => (name, port),
        _ => (host, ""),
    };
    if text.contains(char::is_whitespace) || (host.contains(':') && port.is_empty() && host != "[::1]") {
        return search(text, service);
    }
    if name == "localhost" || name == "[::1]" || host == "[::1]" || name.parse::<Ipv4Addr>().is_ok() || name.contains('.') && crate::blocker::is_near(name) {
        return format!("http://{text}");
    }
    let word = |c: char| c.is_alphanumeric() || c == '_';
    let labels: Vec<&str> = name.split('.').collect();
    let named = labels.len() > 1
        && labels.iter().all(|l| !l.is_empty() && l.chars().all(|c| word(c) || c == '-'))
        && labels[labels.len() - 1].starts_with(|c: char| word(c) && !c.is_numeric());
    if named { format!("https://{text}") } else { search(text, service) }
}

fn encode(text: &str, plain: &[u8]) -> String {
    text.bytes().map(|b| if b.is_ascii_alphanumeric() || plain.contains(&b) { (b as char).to_string() } else { format!("%{b:02X}") }).collect()
}

fn search(text: &str, service: &str) -> String {
    let url = encode(text, b"-_.~ ").replace(' ', "+");
    if service.contains("%s") { service.replace("%s", &url) } else { format!("{service}{url}") }
}

#[cfg(test)]
mod tests {
    #[test]
    fn to_url() {
        for (typed, url) in [
            ("example.com", "https://example.com"),
            ("nas.local/x", "http://nas.local/x"),
            ("? node.js", "https://duckduckgo.com/?q=node.js"),
            ("/home/me/my file č.zip", "file:///home/me/my%20file%20%C4%8D.zip"),
            ("HTTPS://example.org/reset?token=1", "HTTPS://example.org/reset?token=1"), // never to the search service
            (" example.com/a?b=c d", "https://duckduckgo.com/?q=example.com%2Fa%3Fb%3Dc+d"),
            ("http://example.com", "http://example.com"),
            ("example.com:8443/x", "https://example.com:8443/x"),
            ("háčky.cz/cesta", "https://háčky.cz/cesta"),
            ("localhost:3000/x", "http://localhost:3000/x"),
            ("localhost", "http://localhost"),
            ("[::1]:80/x", "http://[::1]:80/x"),
            ("[::1]", "http://[::1]"),
            ("192.168.1.1", "http://192.168.1.1"),
            ("3.14", "https://duckduckgo.com/?q=3.14"),
            ("co je qml?", "https://duckduckgo.com/?q=co+je+qml%3F"),
            ("konec.", "https://duckduckgo.com/?q=konec."),
            ("javascript:alert(1)", "https://duckduckgo.com/?q=javascript%3Aalert%281%29"),
            ("example.com:x", "https://duckduckgo.com/?q=example.com%3Ax"),
        ] {
            assert_eq!(super::to_url(typed, "https://duckduckgo.com/?q=%s"), url, "{typed}");
        }
        assert_eq!(super::to_url("a b", "https://x.cz/%s/all"), "https://x.cz/a+b/all");
    }
}

import Foundation

/// Decides what was typed: an address or words to search for. The same rules as src/address.rs on the desktop.
enum Address {
    private static let near = #"^(localhost|.*\.(localhost|local|lan|home|internal|home\.arpa)|10(\.\d{1,3}){3}|127(\.\d{1,3}){3}|192\.168(\.\d{1,3}){2}|172\.(1[6-9]|2\d|3[01])(\.\d{1,3}){2}|169\.254(\.\d{1,3}){2}|\[::1\])$"#

    static func isNear(_ host: String) -> Bool { host.range(of: near, options: [.regularExpression, .caseInsensitive]) != nil }

    static func toURL(_ typed: String, _ service: String) -> String {
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.range(of: "^https?://", options: [.regularExpression, .caseInsensitive]) != nil { return text }
        if text.hasPrefix("?") { return search(text.dropFirst().trimmingCharacters(in: .whitespaces), service) }
        let host = String(text.prefix { !"/?#".contains($0) })
        let port = host.contains(":") ? host.split(separator: ":", omittingEmptySubsequences: false).last.map(String.init) ?? "" : ""
        let named = !port.isEmpty && port.allSatisfy { ("0"..."9").contains($0) } && host != "[::1]"
        let name = named ? String(host.dropLast(port.count + 1)) : host
        if text.contains(where: \.isWhitespace) || (host.contains(":") && !named && host != "[::1]") { return search(text, service) }
        if name.range(of: #"^\d{1,3}(\.\d{1,3}){3}$"#, options: .regularExpression) != nil || isNear(name) { return "http://" + text }
        let labels = name.split(separator: ".", omittingEmptySubsequences: false)
        let fits = labels.count > 1 && labels.allSatisfy { !$0.isEmpty && $0.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" } } && (labels.last!.first!.isLetter || labels.last!.first! == "_")
        return fits ? "https://" + text : search(text, service)
    }

    private static let plain = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
    private static func search(_ words: String, _ service: String) -> String {
        service.replacingOccurrences(of: "%s", with: words.addingPercentEncoding(withAllowedCharacters: plain) ?? "")
    }

    /// Whether two addresses belong to the same site, down to the port.
    static func sameSite(_ a: String, _ b: String) -> Bool {
        guard let a = URL(string: a), let b = URL(string: b), a.host() != nil else { return false }
        return a.scheme == b.scheme && a.host() == b.host() && a.port == b.port
    }

    /// What the bar shows. The engine turns letters that aren't Latin into their plain form (xn--…), so no name of a page can look like another.
    /// An address without a name is shown as it is, never as what the page calls itself.
    static func shown(_ url: String) -> String {
        let host = URL(string: url)?.host(percentEncoded: false) ?? ""
        if host.isEmpty { return String(url.prefix(200)) }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}

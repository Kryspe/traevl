import Foundation
import Observation
import Security

struct Page: Codable, Hashable { var url: String; var title: String; var at = Date.now }

/// Settings, history and bookmarks. Everything stays in the app's own folder, and isn't part of the phone's backup.
@MainActor @Observable final class Store {
    static let shared = Store()
    static let searches = [
        ("DuckDuckGo", "https://duckduckgo.com/?q=%s"), ("Brave Search", "https://search.brave.com/search?q=%s"), ("Startpage", "https://www.startpage.com/sp/search?query=%s"),
        ("Ecosia", "https://www.ecosia.org/search?q=%s"), ("Google", "https://www.google.com/search?q=%s"), ("Seznam", "https://search.seznam.cz/?q=%s"),
    ]
    static let looks = ["Black", "Light", "Like the phone"]
    @ObservationIgnored private let folder: URL
    @ObservationIgnored private let settings = UserDefaults.standard
    private(set) var history: [Page] = []
    private(set) var bookmarks: [Page] = []
    var search: String { didSet { settings.set(search, forKey: "search") } }
    var look: String { didSet { settings.set(look, forKey: "look") } }
    var service: String { didSet { settings.set(service, forKey: "service") } }
    var keepHistory: Bool { didSet { settings.set(!keepHistory, forKey: "no history"); if !keepHistory { clearHistory() } } }
    var searchURL: String { Self.searches.first { $0.0 == search }?.1 ?? Self.searches[0].1 }

    private init() {
        var place = URL.applicationSupportDirectory.appending(path: "traevl")
        try? FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
        var values = URLResourceValues(); values.isExcludedFromBackup = true
        try? place.setResourceValues(values)
        folder = place
        search = settings.string(forKey: "search") ?? "DuckDuckGo"
        look = settings.string(forKey: "look") ?? "Black"
        service = settings.string(forKey: "service") ?? ""
        keepHistory = !settings.bool(forKey: "no history")
        history = read("history.json") ?? []
        bookmarks = read("bookmarks.json") ?? []
    }

    func text(_ name: String) -> String { settings.string(forKey: name) ?? "" }
    func setText(_ name: String, _ value: String) { settings.set(value, forKey: name) }

    func read<T: Decodable>(_ name: String) -> T? { (try? Data(contentsOf: folder.appending(path: name))).flatMap { try? JSONDecoder().decode(T.self, from: $0) } }
    func write(_ name: String, _ value: some Encodable) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        try? data.write(to: folder.appending(path: name), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func visit(_ url: String, _ title: String) {
        guard keepHistory, url.hasPrefix("http") else { return }
        history.removeAll { $0.url == url }
        history.insert(Page(url: url, title: title), at: 0)
        if history.count > 2000 { history.removeLast(history.count - 2000) }
        write("history.json", history)
    }
    func name(_ url: String, _ title: String) {
        guard !title.isEmpty, let i = history.firstIndex(where: { $0.url == url }), history[i].title != title else { return }
        history[i].title = title
        write("history.json", history)
    }
    func forget(_ page: Page) { history.removeAll { $0.url == page.url }; write("history.json", history) }
    func clearHistory() { history = []; write("history.json", history) }
    func isMarked(_ url: String) -> Bool { bookmarks.contains { $0.url == url } }
    func mark(_ url: String, _ title: String) {
        if isMarked(url) { bookmarks.removeAll { $0.url == url } } else { bookmarks.insert(Page(url: url, title: title.isEmpty ? url : title), at: 0) }
        write("bookmarks.json", bookmarks)
    }
    static func find(_ words: String, in pages: [Page]) -> [Page] {
        let all = words.lowercased().split(separator: " ")
        return pages.filter { p in all.allSatisfy { p.url.lowercased().contains($0) || p.title.lowercased().contains($0) } }
    }
    func suggest(_ words: String) -> [Page] {
        if words.trimmingCharacters(in: .whitespaces).isEmpty { return Array(bookmarks.prefix(8)) }
        var seen = Set<String>()
        return Array(Self.find(words, in: bookmarks + history).filter { seen.insert($0.url).inserted }.prefix(8))
    }

    // AI keys are in the Keychain, only on this phone and only while it is unlocked
    private func query(_ place: String) -> [CFString: Any] { [kSecClass: kSecClassGenericPassword, kSecAttrService: "Trævl AI", kSecAttrAccount: place] }
    @discardableResult func setKey(_ place: String, _ key: String) -> Bool {
        SecItemDelete(query(place) as CFDictionary)
        if key.isEmpty { return true }
        return SecItemAdd(query(place).merging([kSecValueData: Data(key.utf8), kSecAttrAccessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]) { $1 } as CFDictionary, nil) == errSecSuccess
    }
    func key(_ place: String) -> String {
        var found: CFTypeRef?
        guard SecItemCopyMatching(query(place).merging([kSecReturnData: true]) { $1 } as CFDictionary, &found) == errSecSuccess, let data = found as? Data else { return "" }
        return String(decoding: data, as: UTF8.self)
    }
}

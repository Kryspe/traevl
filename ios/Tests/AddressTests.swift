import XCTest
@testable import Traevl

final class AddressTests: XCTestCase {
    func testAddressesAndWords() {
        for (typed, url) in [
            ("example.com", "https://example.com"), ("example.com:8080/x", "https://example.com:8080/x"), ("localhost:3000", "http://localhost:3000"), ("192.168.1.1", "http://192.168.1.1"),
            ("nas.lan/x", "http://nas.lan/x"), ("[::1]:80/", "http://[::1]:80/"), ("http://a.cz", "http://a.cz"), ("?example.com", "https://find.example/?q=example.com"), ("3.14", "https://find.example/?q=3.14"),
            ("what is c++", "https://find.example/?q=what%20is%20c%2B%2B"), ("javascript:alert(1)", "https://find.example/?q=javascript%3Aalert%281%29"), ("file:///etc/hosts", "https://find.example/?q=file%3A%2F%2F%2Fetc%2Fhosts"), ("háčky.cz", "https://háčky.cz"),
        ] { XCTAssertEqual(Address.toURL(typed, "https://find.example/?q=%s"), url, typed) }
    }
    func testWhoseItIs() {
        XCTAssertEqual(Address.shown("https://bank.example@evil.example/"), "evil.example")
        XCTAssertEqual(Address.shown("https://www.xn--pple-43d.com/"), "xn--pple-43d.com")
        XCTAssertEqual(Address.shown("https://www.a.example:8080/x?y#z"), "a.example")
        XCTAssertEqual(Address.shown("blob:https://evil.example/1"), "blob:https://evil.example/1")
        XCTAssertTrue(Address.sameSite("https://a.example/1", "https://a.example/2#x"))
        for other in ["http://a.example/1", "https://a.example:4443/1", "https://b.example/1", "about:blank"] { XCTAssertFalse(Address.sameSite("https://a.example/1", other)); XCTAssertFalse(Address.sameSite(other, "https://a.example/1")) }
    }
    @MainActor func testKeysGoOnlyWhereTheyBelong() {
        let own = Ask.services.last!, theirs = Ask.services[0]
        XCTAssertNotNil(Ask.problem(own, "http://example.com/v1", "")); XCTAssertNil(Ask.problem(own, "http://192.168.1.10:11434/v1", "")); XCTAssertNil(Ask.problem(own, "https://example.com/v1", ""))
        XCTAssertNotNil(Ask.problem(own, "file:///x", "")); XCTAssertNotNil(Ask.problem(theirs, theirs.url, ""))
        XCTAssertNotEqual(Ask.place(own, "https://a.example/v1"), Ask.place(own, "https://b.example/v1"))
        XCTAssertEqual(Ask.read(theirs, #"{"type":"content_block_delta","delta":{"type":"text_delta","text":"Hi"}}"#).0, "Hi")
        XCTAssertNotNil(Ask.read(theirs, #"{"type":"message_delta","delta":{"stop_reason":"refusal"}}"#).1)
        XCTAssertEqual(Ask.read(own, #"{"choices":[{"delta":{"content":"Hi"}}]}"#).0, "Hi")
        XCTAssertEqual(String(rich("## Price\n- **9** or __less__", .red).characters), "Price\n•  9 or less")
    }
}

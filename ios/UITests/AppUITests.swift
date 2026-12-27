import Network
import XCTest

/// Uses the app like a person: with a small site and a pretend AI that run inside the test.
final class AppUITests: XCTestCase {
    private var app: XCUIApplication!
    private var site: Site!

    override func setUp() async throws {
        continueAfterFailure = false
        site = try await Site()
        await MainActor.run { app = XCUIApplication(); app.launch() }
    }
    @MainActor private func shot(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }
    @MainActor private func see(_ words: String, _ wait: TimeInterval = 20, line: UInt = #line) {
        let it = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
        if !it.waitForExistence(timeout: wait) { shot("missing"); XCTFail("not on the screen: \(words)", line: line) }
    }
    @MainActor private func tap(_ name: String, line: UInt = #line) {
        let it = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        if !it.waitForExistence(timeout: 20) { shot("missing"); XCTFail("no button: \(name)", line: line) }
        it.tap()
    }
    @MainActor private func go(_ address: String) {
        app.buttons["address"].tap()
        let field = app.textFields["Search or type an address"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap(); field.typeText(address + "\n")
    }

    @MainActor func testEveryday() async throws {
        XCTAssertTrue(app.buttons["address"].waitForExistence(timeout: 60))
        shot("home")
        go("127.0.0.1:\(site.port)/")
        see("Why ponds freeze from the top"); see("script: loaded")
        // the rules of the blocker are made ready once, at the first start
        let start = Date.now
        while !app.staticTexts["ad: blocked"].waitForExistence(timeout: 2) {
            if Date.now.timeIntervalSince(start) > 150 { shot("missing"); XCTFail("ads aren't blocked"); return }
            tap("Menu"); tap("Load again")
        }
        print("BLOCKING after \(Int(Date.now.timeIntervalSince(start))) s, asked for ads \(site.asked.filter { $0.hasPrefix("/adasync") }.count) times")
        shot("page")

        // from now on it has to block from the first page after a start
        try await Task.sleep(for: .seconds(2))
        app.terminate(); site.forget(); app.launch()
        see("Why ponds freeze from the top", 60); see("ad: blocked")
        print("AFTER A RESTART asked for ads \(site.asked.filter { $0.hasPrefix("/adasync") }.count) times")
        XCTAssertFalse(site.asked.contains { $0.hasPrefix("/adasync") }, "an ad was asked for after a restart")

        app.links["The second page"].tap(); see("This is the second page")
        tap("Back"); see("Why ponds freeze")
        tap("Menu"); shot("menu"); tap("Bookmark"); see("Bookmarked")

        app.links["Save the file"].tap(); see("ponds.csv is in Files")

        tap("Menu"); tap("New tab")
        go("127.0.0.1:\(site.port)/two"); see("This is the second page")
        tap("Tabs"); see("2 tabs"); shot("tabs"); tap("Private tab"); see("Nothing from it is kept")
        go("127.0.0.1:\(site.port)/secret"); see("Nobody knows")
        tap("Menu"); app.swipeUp(); tap("History"); see("Second"); see("Ponds"); shot("history")
        XCTAssertFalse(app.staticTexts["Secret"].exists, "a private page is in the history")
        tap("Close")
        tap("Tabs"); see("3 tabs"); tap("Ponds"); see("Why ponds freeze")
        tap("Menu"); tap("Ads and trackers"); try await Task.sleep(for: .seconds(4)); shot("blocker")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
        try await Task.sleep(for: .seconds(1))
        go("http://127.0.0.1:9/"); see("refused the connection"); shot("error")
    }

    @MainActor func testAsk() async throws {
        go("127.0.0.1:\(site.port)/"); see("Why ponds freeze from the top")
        tap("Menu"); tap("Ask AI")
        tap("Connect an AI"); tap("Your own server")
        let url = app.textViews["http://192.168.1.10:11434/v1"].exists ? app.textViews["http://192.168.1.10:11434/v1"] : app.textFields["http://192.168.1.10:11434/v1"]
        XCTAssertTrue(url.waitForExistence(timeout: 10))
        url.tap(); url.typeText("http://127.0.0.1:\(site.port)/v1")
        let key = app.secureTextFields.firstMatch; key.tap(); key.typeText("a-secret-key")
        tap("Show its models"); tap("pond-model")
        see("Why", 2)
        let question = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Ask pond-model'")).firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 10))
        question.tap(); question.typeText("Why?")
        tap("Send"); see("Ice is lighter than water"); shot("ask")
        let sent = try XCTUnwrap(site.question)
        XCTAssertTrue(sent.contains("four degrees") && sent.contains("Why?"), "the AI didn't get the page")
        XCTAssertEqual(site.key, "Bearer a-secret-key")
        tap("Close"); tap("Menu"); app.swipeUp(); tap("Settings"); see("Search with"); shot("settings")
    }
}

/// A web server of a few lines.
final class Site: @unchecked Sendable {
    private let listener: NWListener
    private let lock = NSLock()
    private var _asked: [String] = [], _question: String?, _key: String?
    var port: UInt16 { listener.port!.rawValue }
    var asked: [String] { lock.withLock { _asked } }
    var question: String? { lock.withLock { _question } }
    var key: String? { lock.withLock { _key } }
    func forget() { lock.withLock { _asked = [] } }

    init() async throws {
        let p = NWParameters.tcp; p.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: p)
        listener.newConnectionHandler = { [weak self] c in c.start(queue: .global()); self?.read(c, Data()) }
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            listener.stateUpdateHandler = { [listener] in if case .ready = $0 { listener.stateUpdateHandler = nil; done.resume() } }
            listener.start(queue: .global())
        }
    }
    private func read(_ c: NWConnection, _ had: Data) {
        c.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { data, _, end, error in
            let all = had + (data ?? Data())
            if let cut = all.range(of: Data("\r\n\r\n".utf8)) {
                let head = String(decoding: all[..<cut.lowerBound], as: UTF8.self), body = all[cut.upperBound...]
                func header(_ name: String) -> String? { head.components(separatedBy: "\r\n").first { $0.lowercased().hasPrefix(name + ":") }.map { String($0.dropFirst(name.count + 1)).trimmingCharacters(in: .whitespaces) } }
                if body.count >= Int(header("content-length") ?? "0")! { return self.answer(c, String(head.split(separator: " ")[1]), String(decoding: body, as: UTF8.self), header("authorization")) }
            }
            if end || error != nil { c.cancel() } else { self.read(c, all) }
        }
    }
    private func answer(_ c: NWConnection, _ path: String, _ body: String, _ auth: String?) {
        lock.withLock { _asked.append(path); if path == "/v1/chat/completions" { _question = body; _key = auth } }
        var type = "text/html; charset=utf-8", more = "", code = "200 OK", text = ""
        switch path {
        case "/": text = Self.ponds
        case "/two": text = "<title>Second</title><meta name=viewport content='width=device-width'><h1>This is the second page</h1>"
        case "/secret": text = "<title>Secret</title><meta name=viewport content='width=device-width'><h1>Nobody knows</h1>"
        case "/plain.js": type = "text/javascript"; text = "document.getElementById('plain').textContent = 'script: loaded'"
        case "/adasync.js": type = "text/javascript"; text = "document.getElementById('ad').textContent = 'ad: shown'"
        case "/ponds.csv": type = "text/csv"; more = "Content-Disposition: attachment; filename=\"ponds.csv\"\r\n"; text = "pond,depth\nupper,3.2\n"
        case "/v1/models": type = "application/json"; text = #"{"data":[{"id":"pond-model"},{"id":"other-model"}]}"#
        case "/v1/chat/completions": type = "text/event-stream"
            text = ["**Ice is ", #"lighter than water**, so it floats.\n\n## Below\n- The deepest water stays at **4 °C**\n- __Fish survive__ there"#].map { "data: {\"choices\":[{\"delta\":{\"content\":\"\($0)\"}}]}\n\n" }.joined() + "data: [DONE]\n\n"
        default: code = "404 Not Found"; text = "nothing"
        }
        let bytes = Data(text.utf8)
        c.send(content: Data("HTTP/1.1 \(code)\r\nContent-Type: \(type)\r\nContent-Length: \(bytes.count)\r\nCache-Control: no-store\r\n\(more)Connection: close\r\n\r\n".utf8) + bytes, completion: .contentProcessed { _ in c.cancel() })
    }
    private static let ponds = """
    <!doctype html><html lang=en><title>Ponds</title><meta name=viewport content="width=device-width"><style>body{font:18px/1.6 serif;margin:24px;background:#f6f4ee;color:#222}h1{font-size:28px;line-height:1.2}</style>
    <h1>Why ponds freeze from the top</h1><p>Most liquids get heavier as they cool. Water does so only down to four degrees Celsius. Below that it grows lighter again.</p>
    <p>In autumn the cold water sinks and the warmer rises, until the whole pond has four degrees. After that the coldest water stays on the surface, and that is where the ice begins.</p>
    <p><a href="/two">The second page</a></p><p><a href="/ponds.csv">Save the file</a></p>
    <p id=plain>script: waiting</p><p id=ad>ad: waiting</p><script src="/plain.js"></script><script src="/adasync.js" onerror="document.getElementById('ad').textContent='ad: blocked'"></script></html>
    """
}

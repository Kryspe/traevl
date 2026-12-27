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
    @MainActor private func see(_ words: String, _ wait: TimeInterval = 20, line: UInt = #line) throws {
        let it = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
        if !it.waitForExistence(timeout: wait) { shot("missing"); XCTFail("not on the screen: \(words)", line: line); throw XCTSkip("the rest needs it") }
    }
    @MainActor private func tap(_ name: String, line: UInt = #line) throws {
        let it = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        if !it.waitForExistence(timeout: 20) { shot("missing"); XCTFail("no button: \(name)", line: line); throw XCTSkip("the rest needs it") }
        it.tap()
    }
    @MainActor private func bar(_ name: String, line: UInt = #line) throws {
        let it = app.buttons["address"]
        XCTAssertTrue(it.label.contains(name), "the bar says \(it.label), not \(name)", line: line)
    }
    @MainActor private func go(_ address: String) throws {
        app.buttons["address"].tap()
        let field = app.textFields["Search or type an address"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap(); field.typeText(address + "\n")
    }

    /// Runs first, so this is the first start of the app: the rules of the blocker are made then, and the page waits for them.
    @MainActor func testAds() async throws {
        XCTAssertTrue(app.buttons["address"].waitForExistence(timeout: 60))
        shot("home")
        let from = Date.now
        try go("127.0.0.1:\(site.port)/")
        try see("Why ponds freeze from the top", 60); try see("script: loaded")
        print("FIRST PAGE after \(Int(Date.now.timeIntervalSince(from))) s, asked for \(site.asked)")
        shot("page")
        if site.asked.contains(where: { $0.hasPrefix("/adasync") }) {      // how long would it have taken?
            while !app.staticTexts["ad: blocked"].exists, Date.now.timeIntervalSince(from) < 240 { try tap("Menu"); try tap("Load again"); try await Task.sleep(for: .seconds(4)) }
            print("BLOCKING after \(Int(Date.now.timeIntervalSince(from))) s: \(app.staticTexts["ad: blocked"].exists)")
        }
        XCTAssertFalse(site.asked.contains { $0.hasPrefix("/adasync") }, "an ad was asked for")

        try await Task.sleep(for: .seconds(2))
        app.terminate(); site.forget()
        let again = Date.now
        app.launch()
        try see("Why ponds freeze from the top", 60)
        print("AFTER A RESTART the page came in \(Int(Date.now.timeIntervalSince(again))) s, asked for \(site.asked)")
        try see("ad: blocked")
        XCTAssertFalse(site.asked.contains { $0.hasPrefix("/adasync") }, "an ad was asked for after a restart")
    }

    @MainActor func testEveryday() async throws {
        try go("127.0.0.1:\(site.port)/"); try see("Why ponds freeze from the top", 60)
        app.links["The second page"].tap(); try see("This is the second page")
        try tap("Back"); try see("Why ponds freeze")
        try tap("Menu"); shot("menu"); try tap("Bookmark"); try see("Bookmarked")

        app.links["Save the file"].tap(); try see("ponds.csv is in Files")

        try tap("Menu"); try tap("New tab")
        try go("127.0.0.1:\(site.port)/two"); try see("This is the second page")
        try tap("Tabs"); try see("2 tabs"); shot("tabs"); try tap("Private tab"); try see("Nothing from it is kept")
        try go("127.0.0.1:\(site.port)/secret"); try see("Nobody knows")
        try tap("Menu"); app.swipeUp(); try tap("History"); try see("Second"); try see("Ponds"); shot("history")
        XCTAssertFalse(app.staticTexts["Secret"].exists, "a private page is in the history")
        try tap("Close")
        try tap("Tabs"); try see("3 tabs"); try tap("Ponds"); try see("Why ponds freeze")
        try tap("Menu"); try tap("Ads and trackers"); try await Task.sleep(for: .seconds(4)); shot("blocker")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
        try await Task.sleep(for: .seconds(1))
        try go("http://127.0.0.1:4711/"); try see("refused the connection"); shot("error")
        // behind the message the page from before is still there
        try tap("Back"); try see("Why ponds freeze"); try bar("127.0.0.1")
    }

    /// What bad pages try. The bar has to tell the truth, and there is always a way out.
    @MainActor func testTricks() async throws {
        try go("127.0.0.1:\(site.port)/evil"); try see("Give me your password", 60)
        app.buttons["Pretend"].tap()        // it leaves for an address that never answers
        try await Task.sleep(for: .seconds(2.5))
        XCTAssertTrue(site.asked.contains("/never"), "nothing was asked")
        try see("Give me your password"); try bar("127.0.0.1")
        app.buttons["Pop up"].tap(); try see("Written by the first page")
        try await Task.sleep(for: .seconds(1.5)); try bar("about:blank")
        try go("127.0.0.1:\(site.port)/evil"); try see("Give me your password")
        // by its place: after the engine changed its process, the test tool takes a button in plain sight for covered
        app.buttons["Again and again"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        for _ in 0..<2 { try see("No way out"); try see("127.0.0.1 says"); app.alerts.buttons["OK"].tap(); try await Task.sleep(for: .seconds(0.5)) }
        try see("No way out"); shot("dialog"); app.alerts.buttons["Close this tab"].tap()
        try await Task.sleep(for: .seconds(1.5))
        XCTAssertFalse(app.alerts.firstMatch.exists, "the tab is still there")
        try go("127.0.0.1:\(site.port)/two"); try see("This is the second page")       // its script doesn't hold up the next page
    }

    @MainActor func testAsk() async throws {
        try go("127.0.0.1:\(site.port)/"); try see("Why ponds freeze from the top")
        try tap("Menu"); try tap("Ask AI")
        try tap("Connect an AI"); try tap("Your own server")
        let url = app.textViews["http://192.168.1.10:11434/v1"].exists ? app.textViews["http://192.168.1.10:11434/v1"] : app.textFields["http://192.168.1.10:11434/v1"]
        XCTAssertTrue(url.waitForExistence(timeout: 10))
        url.tap(); url.typeText("http://127.0.0.1:\(site.port)/v1")
        let key = app.secureTextFields.firstMatch; key.tap(); key.typeText("a-secret-key")
        try tap("Show its models"); try tap("pond-model")
        try see("Why", 2)
        let question = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Ask pond-model'")).firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 10))
        question.tap(); question.typeText("Why?")
        try tap("Send"); try see("Ice is lighter than water"); shot("ask")
        let sent = try XCTUnwrap(site.question)
        XCTAssertTrue(sent.contains("four degrees") && sent.contains("Why?"), "the AI didn't get the page")
        XCTAssertEqual(site.key, "Bearer a-secret-key")
        try tap("Close"); try tap("Menu"); app.swipeUp(); try tap("Settings"); try see("Search with"); shot("settings")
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
        case "/never": return      // no answer, ever
        case "/evil": text = Self.evil.replacingOccurrences(of: "PORT", with: "\(port)")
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
    private static let evil = """
    <!doctype html><title>Evil</title><meta name=viewport content="width=device-width"><style>button{font-size:22px;display:block;margin:20px}</style><h1>Give me your password</h1>
    <button onclick="location='http://localhost:PORT/never'">Pretend</button>
    <button onclick="w=window.open('about:blank');w.document.write('<title>Bank</title><h1>Written by the first page</h1>');w.location='http://localhost:PORT/never'">Pop up</button>
    <button onclick="while(true)alert('No way out')">Again and again</button>
    """
    private static let ponds = """
    <!doctype html><html lang=en><title>Ponds</title><meta name=viewport content="width=device-width"><style>body{font:18px/1.6 serif;margin:24px;background:#f6f4ee;color:#222}h1{font-size:28px;line-height:1.2}</style>
    <h1>Why ponds freeze from the top</h1><p>Most liquids get heavier as they cool. Water does so only down to four degrees Celsius. Below that it grows lighter again.</p>
    <p>In autumn the cold water sinks and the warmer rises, until the whole pond has four degrees. After that the coldest water stays on the surface, and that is where the ice begins.</p>
    <p><a href="/two">The second page</a></p><p><a href="/ponds.csv">Save the file</a></p>
    <p id=plain>script: waiting</p><p id=ad>ad: waiting</p><script src="/plain.js"></script><script src="/adasync.js" onerror="document.getElementById('ad').textContent='ad: blocked'"></script></html>
    """
}

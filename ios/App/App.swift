import SwiftUI
import WebKit

@main struct TraevlApp: App {
    @Environment(\.scenePhase) private var phase
    @Environment(\.colorScheme) private var system
    private var store = Store.shared
    private var dark: Bool { store.look == "Black" || store.look != "Light" && system == .dark }
    var body: some Scene {
        WindowGroup {
            Browser().environment(\.c, dark ? .black : .light)
                .preferredColorScheme(store.look == "Black" ? .dark : store.look == "Light" ? .light : nil)
                .task { await Web.shared.start() }
        }.onChange(of: phase) { if phase != .active { Web.shared.keepNow() } }
    }
}

enum Sheet: String, Identifiable { case address, tabs, menu, bookmarks, history, ask, settings; var id: String { rawValue } }

struct Browser: View {
    @Environment(\.c) private var c
    @Environment(\.scenePhase) private var phase
    @State private var sheet: Sheet?
    @State private var next: Sheet?
    private var web = Web.shared
    var body: some View {
        let tab = web.current
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                c.bg.ignoresSafeArea()
                if let tab, let failed = tab.failed { Failed(tab: tab, why: failed) }
                else if let view = tab?.view, tab?.home == false { PageView(view: view) }
                else if tab?.home == true { Home(tab: tab) { sheet = .address } }
                else { VStack(spacing: 14) { ProgressView().tint(c.accent); if !web.ready { Text("Getting uBlock Origin Lite ready…").font(.subheadline).foregroundStyle(c.faint) } }.frame(maxHeight: .infinity) }
                if web.bare != nil, tab?.home == false { Text("Ads aren't blocked: uBlock Origin Lite didn't start.").font(.footnote).padding(12).frame(maxWidth: .infinity).background(c.raised) }
            }
            Bar(tab: tab) { sheet = $0 }
        }
        .ignoresSafeArea(.keyboard)     // the bar stays under it, or it would cover the field that somebody writes in
        .foregroundStyle(c.text).background(c.surface.ignoresSafeArea())
        .overlay(alignment: .bottom) { if let n = web.notice { NoticeView(n: n).padding(.horizontal, 14).padding(.bottom, 74) } }
        // private tabs aren't in the picture that the phone takes for the list of apps
        .overlay { if phase != .active, tab?.priv == true { c.bg.ignoresSafeArea() } }
        .sheet(item: $sheet, onDismiss: { sheet = next; next = nil }) { s in
            Group {
                switch s {
                case .address: AddressPanel(tab: tab)
                case .tabs: Tabs()
                case .menu: Menu(tab: tab) { next = $0; sheet = nil }.presentationDetents([.medium, .large])
                case .bookmarks: Places(title: "Bookmarks", nothing: "Pages that you add with the star are kept here.", pages: { Store.shared.bookmarks }) { Store.shared.mark($0.url, $0.title) }
                case .history: Places(title: "History", nothing: "Nothing here yet.", pages: { Store.shared.history }) { Store.shared.forget($0) }
                case .ask: AskPanel(tab: tab)
                case .settings: Settings()
                }
            }.environment(\.c, c)
                .overlay { if phase != .active, web.tabs.contains(where: \.priv) { c.bg.ignoresSafeArea() } }
        }
    }
}

struct PageView: UIViewRepresentable {
    let view: WKWebView
    func makeUIView(context: Context) -> UIView { UIView() }
    func updateUIView(_ box: UIView, context: Context) {
        guard view.superview !== box else { return }
        box.subviews.forEach { $0.removeFromSuperview() }
        view.frame = box.bounds
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        box.addSubview(view)
    }
}

private struct Home: View {
    @Environment(\.c) private var c
    let tab: Tab?; let address: () -> Void
    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Image("Knot").resizable().scaledToFit().frame(width: 130).padding(.top, 70).accessibilityHidden(true)
                Text(tab?.priv == true ? "Private tab" : "Trævl").font(.title2.weight(.semibold))
                if tab?.priv == true { Text("Nothing from it is kept in this phone. Sites, your provider and the school or office network still see you.").font(.subheadline).foregroundStyle(c.faint).multilineTextAlignment(.center).padding(.horizontal, 36) }
                Push("Search or type an address", strong: true, act: address).padding(.horizontal, 40).padding(.vertical, 22)
                if tab?.priv != true { ForEach(Store.shared.bookmarks.prefix(6), id: \.url) { p in Line(p.title, Address.shown(p.url), image: "bookmark") { Web.shared.go(p.url) } } }
            }
        }.background(c.bg)
    }
}

private struct Failed: View {
    @Environment(\.c) private var c
    let tab: Tab; let why: String
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(Address.shown(tab.url)).font(.title2.weight(.semibold))
            Text(why).foregroundStyle(c.soft)
            Push("Try again", strong: true) { Web.shared.go(tab.url) }
        }.padding(28).padding(.top, 90).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).background(c.bg)
    }
}

private struct Bar: View {
    @Environment(\.c) private var c
    let tab: Tab?; let show: (Sheet) -> Void
    var body: some View {
        let away = tab == nil || tab!.home
        HStack(spacing: 2) {
            Icon("chevron.left", "Back") { if let tab { Web.shared.back(tab) } }.disabled(tab?.canGoBack != true).opacity(tab?.canGoBack == true ? 1 : 0.35)
            Button { show(.address) } label: {
                HStack(spacing: 8) {
                    if tab?.priv == true { Image(systemName: "eyeglasses").foregroundStyle(c.accent).accessibilityLabel("Private") }
                    if !away, tab!.url.hasPrefix("http:"), tab!.failed == nil { Text("Not secure").font(.footnote).foregroundStyle(c.bad) }
                    Text(away ? "Search or address" : Address.shown(tab!.url)).lineLimit(1).foregroundStyle(away ? c.faint : c.text)
                }.frame(maxWidth: .infinity, minHeight: 44).padding(.horizontal, 12).background(c.raised, in: .rect(cornerRadius: 14)).contentShape(.rect)
            }.accessibilityIdentifier("address")
            Button { show(.tabs) } label: { Text("\(min(Web.shared.tabs.count, 99))").font(.footnote.weight(.semibold)).frame(width: 25, height: 25).overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(c.text, lineWidth: 1.8)).frame(width: 46, height: 48).contentShape(.rect) }.accessibilityLabel("Tabs: \(Web.shared.tabs.count)")
            Icon("line.3.horizontal", "Menu") { show(.menu) }
        }
        .buttonStyle(.plain).padding(.horizontal, 4).padding(.vertical, 4).background(c.surface)
        .overlay(alignment: .top) { if let tab, tab.progress < 1 { GeometryReader { Rectangle().fill(c.accent).frame(width: $0.size.width * tab.progress, height: 2) }.frame(height: 2) } }
    }
}

private struct Icon: View {
    let image, name: String; let act: () -> Void
    init(_ image: String, _ name: String, act: @escaping () -> Void) { self.image = image; self.name = name; self.act = act }
    var body: some View { Button(action: act) { Image(systemName: image).font(.system(size: 19)).frame(width: 46, height: 48).contentShape(.rect) }.buttonStyle(.plain).accessibilityLabel(name) }
}

private struct NoticeView: View {
    @Environment(\.c) private var c
    let n: Notice
    var body: some View {
        HStack {
            Text(n.text).font(.subheadline).lineLimit(3).padding(.vertical, 14)
            Spacer()
            if let action = n.action { Button(action) { Web.shared.notice = nil; n.act() }.font(.subheadline.weight(.semibold)).foregroundStyle(c.accent).padding(12) }
        }.padding(.leading, 18).padding(.trailing, 6).background(c.pressed, in: .rect(cornerRadius: 14))
            .task(id: n.id) { UIAccessibility.post(notification: .announcement, argument: n.text); try? await Task.sleep(for: .seconds(n.action == nil ? 3.5 : 8)); if !Task.isCancelled, Web.shared.notice?.id == n.id { Web.shared.notice = nil } }
    }
}

private struct AddressPanel: View {
    @Environment(\.c) private var c
    @Environment(\.dismiss) private var dismiss
    let tab: Tab?
    @State private var text = ""
    @FocusState private var writing: Bool
    private func go(_ to: String) { if !to.trimmingCharacters(in: .whitespaces).isEmpty { Web.shared.go(to) }; dismiss() }
    var body: some View {
        Panel(title: "Search or address") {
            TextField("", text: $text, prompt: Text("Search or type an address").foregroundStyle(c.faint)).accessibilityLabel("Search or type an address")
                .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.webSearch).submitLabel(.go).focused($writing).onSubmit { go(text) }
                .foregroundStyle(c.text).tint(c.accent).padding(.horizontal, 16).frame(height: 50).background(c.raised, in: .rect(cornerRadius: 14)).padding(.horizontal, 14).padding(.vertical, 6)
            ScrollView {
                LazyVStack(spacing: 0) {
                    if text.isEmpty, let tab, !tab.home { Line("Edit this address", tab.url, image: "pencil") { text = tab.url } }
                    ForEach(Store.shared.suggest(text), id: \.url) { p in Line(p.title.isEmpty ? p.url : p.title, Address.shown(p.url), image: Store.shared.isMarked(p.url) ? "bookmark" : "clock") { go(p.url) } }
                }
            }.scrollDismissesKeyboard(.immediately)
        }.onAppear { writing = true }
    }
}

private struct Tabs: View {
    @Environment(\.c) private var c
    @Environment(\.dismiss) private var dismiss
    private var web = Web.shared
    var body: some View {
        Panel(title: web.tabs.count == 1 ? "1 tab" : "\(web.tabs.count) tabs") {
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(web.tabs) { t in
                            let name = t.home ? "New tab" : t.title.isEmpty ? Address.shown(t.url) : t.title
                            HStack(spacing: 0) {
                                Line(name, t.home ? "" : Address.shown(t.url), image: t.priv ? "eyeglasses" : nil) { web.select(t); dismiss() }
                                Icon("xmark", "Close \(name)") { let last = web.tabs.count == 1; web.close(t); if last { dismiss() } }
                            }.padding(.trailing, 6).background(t === web.current ? c.pressed : .clear).id(t.id)
                        }
                    }
                }.onAppear { reader.scrollTo(web.current?.id, anchor: .center) }
            }
            HStack(spacing: 10) { Push("New tab", strong: true) { web.open(); dismiss() }; Push("Private tab") { web.open(priv: true); dismiss() } }.padding(14)
        }
    }
}

private struct Menu: View {
    @Environment(\.c) private var c
    @Environment(\.dismiss) private var dismiss
    let tab: Tab?; let show: (Sheet) -> Void
    private var web = Web.shared
    init(tab: Tab?, show: @escaping (Sheet) -> Void) { self.tab = tab; self.show = show }
    var body: some View {
        let page = tab != nil && !tab!.home, marked = page && Store.shared.isMarked(tab!.url), loading = page && tab!.progress < 1
        ScrollView {
            HStack {
                Icon("chevron.right", "Forward") { tab?.view?.goForward(); dismiss() }.disabled(tab?.forward != true).opacity(tab?.forward == true ? 1 : 0.35)
                Spacer()
                Icon(loading ? "xmark" : "arrow.clockwise", loading ? "Stop" : "Load again") { if loading { tab?.view?.stopLoading() } else if let tab { web.reload(tab) }; dismiss() }.disabled(!page)
                Spacer()
                Icon(marked ? "star.fill" : "star", marked ? "Remove the bookmark" : "Bookmark") { Store.shared.mark(tab!.url, tab!.title); web.say(marked ? "Bookmark removed" : "Bookmarked"); dismiss() }.disabled(!page)
                Spacer()
                Icon("square.and.arrow.up", "Share") { let url = tab!.url; later { Dialog.share([URL(string: url) ?? url]) } }.disabled(!page)
                Spacer()
                Icon("plus", "New tab") { web.open(); dismiss() }
            }.padding(.horizontal, 14).padding(.top, 16)
            Line("Ask AI", image: "bubble.left") { show(.ask) }
            Group {
                Line("Ads and trackers", image: "shield") { later { web.showBlocker() } }
                Line("Find on the page", image: "magnifyingglass") { later { tab?.view?.findInteraction?.presentFindNavigator(showingReplace: false) } }
                Line(tab?.desktop == true ? "Site for phones" : "Site for computers", image: "desktopcomputer") { if let tab { web.desktop(tab) }; dismiss() }
            }.disabled(!page).opacity(page ? 1 : 0.4)
            Line("Bookmarks", image: "bookmark") { show(.bookmarks) }
            Line("History", image: "clock") { show(.history) }
            Line("Settings", image: "gearshape") { show(.settings) }
        }.background(c.surface).presentationBackground(c.surface).presentationDragIndicator(.visible)
    }
    /// After the menu is gone: two windows can't come at once.
    private func later(_ act: @escaping () -> Void) { dismiss(); Task { try? await Task.sleep(for: .milliseconds(600)); act() } }
}

private struct Places: View {
    @Environment(\.c) private var c
    @Environment(\.dismiss) private var dismiss
    let title, nothing: String; let pages: () -> [Page]; let remove: (Page) -> Void
    @State private var words = ""
    var body: some View {
        Panel(title: title) {
            if pages().isEmpty { Text(nothing).foregroundStyle(c.faint).padding(20) } else {
                Field("Search", $words).padding(.horizontal, 14).padding(.vertical, 6)
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Store.find(words, in: pages()), id: \.url) { p in
                            HStack(spacing: 0) { Line(p.title.isEmpty ? p.url : p.title, Address.shown(p.url)) { Web.shared.go(p.url); dismiss() }; Icon("xmark", "Remove \(p.title)") { remove(p) } }.padding(.trailing, 6)
                        }
                    }
                }
            }
        }
    }
}

private struct AskPanel: View {
    @Environment(\.c) private var c
    let tab: Tab?
    @State private var question = ""
    @State private var connecting = false
    @Bindable private var ask = Ask.shared
    init(tab: Tab?) { self.tab = tab }
    private func send(_ text: String) { guard !ask.busy else { return }; ask.ask(text, tab); question = "" }
    var body: some View {
        let page = tab != nil && !tab!.home
        Panel(title: "Ask AI") {
            if let service = ask.service {
                ScrollViewReader { reader in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            if ask.talk.isEmpty, page { ForEach(["What is this page about?", "What are the most important facts here?", "Explain it simply"], id: \.self) { q in Push(q) { send(q) } } }
                            ForEach(ask.talk) { said in
                                if said.user { Text(said.text).fontWeight(.semibold).padding(.horizontal, 14).padding(.vertical, 10).background(c.raised, in: .rect(cornerRadius: 14)) }
                                else { Text(rich(said.text.isEmpty && ask.busy ? "Reading…" : said.text, c.accent)).lineSpacing(5).textSelection(.enabled) }
                            }
                            Color.clear.frame(height: 1).id("end")
                        }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
                    }.onChange(of: ask.talk.last?.text) { reader.scrollTo("end") }
                }
                if page { Toggle(isOn: $ask.withPage) { VStack(alignment: .leading) { Text("Let it read this page"); Text("\(service.name) gets the text of \(Address.shown(tab!.url))").font(.footnote).foregroundStyle(c.faint) } }.tint(c.accent).padding(.horizontal, 20).padding(.vertical, 6) }
                HStack(alignment: .bottom, spacing: 2) {
                    Field("Ask \(ask.model(service))", $question)
                    if ask.busy { Icon("stop.fill", "Stop") { ask.stop() }.foregroundStyle(c.accent) } else { Icon("arrow.up", "Send") { send(question) }.foregroundStyle(c.accent).disabled(question.isEmpty) }
                }.padding(8)
                HStack(spacing: 10) { Push("Start again") { ask.clear() }.disabled(ask.talk.isEmpty); Push("Change the AI") { connecting = true } }.padding(.horizontal, 14).padding(.bottom, 8)
            } else {
                VStack(alignment: .leading, spacing: 18) { Text("Connect an AI and ask it about the page you are reading. You choose which one, with your own key."); Push("Connect an AI", strong: true) { connecting = true } }.padding(20)
            }
        }.foregroundStyle(c.text).sheet(isPresented: $connecting) { Connect().environment(\.c, c) }
    }
}

struct Connect: View {
    @Environment(\.c) private var c
    @Environment(\.dismiss) private var dismiss
    @State private var chosen = Ask.shared.service
    @State private var url = Ask.shared.service.map(Ask.shared.url) ?? ""
    @State private var key = ""
    @State private var models: [String] = []
    @State private var words = ""
    @State private var said = ""
    private var store = Store.shared
    var body: some View {
        Panel(title: "Connect an AI") {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let s = chosen { form(s) } else {
                        Text("The questions and the text of the page go to the one you choose. It may charge you for them.").font(.subheadline).foregroundStyle(c.soft).padding(.horizontal, 20).padding(.vertical, 8)
                        ForEach(Ask.services) { s in Line(s.name, s.id == "custom" ? "Ollama, LM Studio or anything that speaks the OpenAI format" : s.keys) { chosen = s; url = Ask.shared.url(s); key = ""; models = []; said = "" } }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.scrollDismissesKeyboard(.interactively)
        }.foregroundStyle(c.text)
    }
    @ViewBuilder private func form(_ s: Service) -> some View {
        let had = !store.key(Ask.place(s, url)).isEmpty
        VStack(alignment: .leading, spacing: 12) {
            Text(s.name).font(.headline).foregroundStyle(c.accent)
            if s.id == "custom" { Field("http://192.168.1.10:11434/v1", $url).textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL) } else { Text("Get a key at \(s.keys)").font(.subheadline).foregroundStyle(c.soft) }
            Field(had ? "The key is saved. Paste another to change it" : s.id == "custom" ? "Key, if the server wants one" : "Paste the key", $key, secret: true)
            Push("Show its models", strong: true) {
                said = "Asking \(s.name)…"; models = []
                let place = Ask.place(s, url), new = key.trimmingCharacters(in: .whitespacesAndNewlines), to = Ask.trimmed(url)
                Task {
                    let (all, why) = await Ask.models(s, to, new.isEmpty ? store.key(place) : new)
                    models = all; said = why ?? (all.isEmpty ? "It offers no models" : "Choose a model:")
                    guard why == nil else { return }
                    if s.id == "custom" { store.setText("url custom", to) }
                    if !new.isEmpty { if store.setKey(place, new) { key = "" } else { said = "The key can't be saved in the Keychain" } }
                }
            }
            if !said.isEmpty { Text(said).font(.subheadline).foregroundStyle(c.soft) }
            if models.count > 12 { Field("Search the models", $words) }
        }.padding(.horizontal, 20)
        ForEach(models.filter { words.isEmpty || $0.localizedCaseInsensitiveContains(words) }.prefix(60), id: \.self) { m in
            Line(m, m == Ask.shared.model(s) ? "Used now" : "") { store.setText("model " + s.id, m); store.service = s.id; Ask.shared.clear(); Web.shared.say("\(s.name) is connected"); dismiss() }
        }
        Line("Another service") { chosen = nil }.padding(.top, 14)
        if had || store.service == s.id { Line("Disconnect \(s.name)", "Deletes the key from this phone") { store.setKey(Ask.place(s, url), ""); if store.service == s.id { store.service = "" }; Ask.shared.clear(); chosen = nil } }
    }
}

private struct Settings: View {
    @Environment(\.c) private var c
    @Environment(\.dismiss) private var dismiss
    @Bindable private var store = Store.shared
    @State private var sure = false
    @State private var connecting = false
    var body: some View {
        Panel(title: "Settings") {
            ScrollView {
                VStack(spacing: 0) {
                    Line("Ask AI", Ask.shared.service.map { "\($0.name), \(Ask.shared.model($0))" } ?? "Not connected", image: "bubble.left") { connecting = true }
                    Title("Search with")
                    choice(Store.searches.map(\.0), $store.search)
                    Title("Look")
                    choice(Store.looks, $store.look)
                    Title("Privacy")
                    Line("Lists and rules for blocking", "The settings of uBlock Origin Lite", image: "shield") { Web.shared.showLists(); dismiss() }
                    Toggle(isOn: $store.keepHistory) { VStack(alignment: .leading) { Text("Keep history"); Text("Off also deletes the history up to now").font(.footnote).foregroundStyle(c.faint) } }.tint(c.accent).padding(.horizontal, 20).padding(.vertical, 8)
                    Line(sure ? "Really delete it? Tap once more" : "Delete history and data of all sites", sure ? "You will be signed out everywhere" : "Cookies, sign-ins and stored files. Bookmarks stay") { if sure { store.clearHistory(); Task { await Web.shared.clearSites() }; dismiss() } else { sure = true } }
                    Title("About")
                    Line("Trævl \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")", "Free software, GPL 3.0. Source code and help") { Web.shared.open("https://github.com/Kryspe/traevl"); dismiss() }
                    Text("Pages are shown by WebKit, the engine of Safari. Ads are blocked by uBlock Origin Lite (Raymond Hill, GPL 3.0).").font(.footnote).foregroundStyle(c.faint).padding(20).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }.foregroundStyle(c.text).sheet(isPresented: $connecting) { Connect().environment(\.c, c) }
    }
    private func choice(_ names: [String], _ now: Binding<String>) -> some View {
        ForEach(names, id: \.self) { name in Line(name) { now.wrappedValue = name } end: { if name == now.wrappedValue { Image(systemName: "checkmark").foregroundStyle(c.accent) } }.accessibilityAddTraits(name == now.wrappedValue ? .isSelected : []) }
    }
}

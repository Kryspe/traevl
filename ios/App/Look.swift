import SwiftUI

/// The same colours as on the desktop.
struct Colors {
    let bg, surface, raised, pressed, text, soft, faint, line, accent, onAccent, bad: Color
    static let black = Colors(bg: .black, surface: hex(0x071614), raised: hex(0x0d2421), pressed: hex(0x143531), text: hex(0xe4fff8), soft: hex(0xa9dccf), faint: hex(0x74b3a5), line: hex(0x0c3a36), accent: hex(0x5fe0c0), onAccent: hex(0x001a14), bad: hex(0xf07070))
    static let light = Colors(bg: hex(0xf4fbf9), surface: hex(0xe6f4f0), raised: hex(0xd9ece7), pressed: hex(0xc9e2db), text: hex(0x06211c), soft: hex(0x27493f), faint: hex(0x44665c), line: hex(0xcbe3dc), accent: hex(0x086354), onAccent: .white, bad: hex(0xb3261e))
    private static func hex(_ n: Int) -> Color { Color(red: Double(n >> 16 & 255) / 255, green: Double(n >> 8 & 255) / 255, blue: Double(n & 255) / 255) }
}
extension EnvironmentValues { @Entry var c = Colors.black }

struct Push: View {
    @Environment(\.c) private var c
    let text: String; var strong = false; let act: () -> Void
    init(_ text: String, strong: Bool = false, act: @escaping () -> Void) { self.text = text; self.strong = strong; self.act = act }
    var body: some View {
        Button(action: act) { Text(text).fontWeight(strong ? .semibold : .regular).frame(maxWidth: .infinity, minHeight: 48).padding(.horizontal, 14).background(strong ? c.accent : c.raised, in: .rect(cornerRadius: 12)).foregroundStyle(strong ? c.onAccent : c.text) }.buttonStyle(.plain)
    }
}

/// A line in a list: an icon, a name, a smaller line under it and something at the end.
struct Line<End: View>: View {
    @Environment(\.c) private var c
    let name: String; var under = ""; var image: String?; let act: () -> Void; @ViewBuilder let end: End
    init(_ name: String, _ under: String = "", image: String? = nil, act: @escaping () -> Void, @ViewBuilder end: () -> End = { EmptyView() }) { self.name = name; self.under = under; self.image = image; self.act = act; self.end = end() }
    var body: some View {
        Button(action: act) {
            HStack(spacing: 16) {
                if let image { Image(systemName: image).frame(width: 24).foregroundStyle(c.accent) }
                VStack(alignment: .leading, spacing: 2) { Text(name).foregroundStyle(c.text).lineLimit(2); if !under.isEmpty { Text(under).font(.footnote).foregroundStyle(c.faint).lineLimit(2) } }.multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                end
            }.padding(.horizontal, 20).padding(.vertical, 8).frame(minHeight: 54).contentShape(.rect)
        }.buttonStyle(.plain)
    }
}

struct Title: View {
    @Environment(\.c) private var c
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(c.accent).padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 4).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader) }
}

struct Field: View {
    @Environment(\.c) private var c
    let hint: String; @Binding var text: String; var secret = false
    init(_ hint: String, _ text: Binding<String>, secret: Bool = false) { self.hint = hint; _text = text; self.secret = secret }
    var body: some View {
        Group { if secret { SecureField("", text: $text, prompt: Text(hint).foregroundStyle(c.faint)) } else { TextField("", text: $text, prompt: Text(hint).foregroundStyle(c.faint), axis: .vertical).lineLimit(1...5) } }
            .accessibilityLabel(hint).foregroundStyle(c.text).tint(c.accent).padding(.horizontal, 16).padding(.vertical, 13).background(c.raised, in: .rect(cornerRadius: 14))
    }
}

/// A page of the app over the web page, with a name and a cross.
struct Panel<Content: View>: View {
    @Environment(\.c) private var c
    @Environment(\.dismiss) private var dismiss
    let title: String; @ViewBuilder let content: Content
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(title).font(.title3.weight(.semibold)).foregroundStyle(c.text).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { dismiss() } label: { Image(systemName: "xmark").frame(width: 48, height: 48).contentShape(.rect) }.foregroundStyle(c.text).accessibilityLabel("Close")
            }.padding(.leading, 20).padding(.trailing, 6).padding(.top, 8)
            content
        }.frame(maxHeight: .infinity, alignment: .top).background(c.surface.ignoresSafeArea()).presentationBackground(c.surface)
    }
}

/// The few signs that the AI is told to use: ## titles, - lists, **bold** and __underline__.
func rich(_ text: String, _ strong: Color) -> AttributedString {
    var all = AttributedString()
    for (i, raw) in text.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "\n").enumerated() {
        if i > 0 { all += AttributedString("\n") }
        var line = raw
        let title = line.range(of: "^#{1,4} +", options: .regularExpression)
        if let title { line.removeSubrange(title) } else { line = line.replacingOccurrences(of: #"^(\s*)[-*] +"#, with: "$1•  ", options: .regularExpression) }
        var from = line.startIndex
        while let m = line[from...].firstMatch(of: /\*\*(.+?)\*\*|__(.+?)__/) {
            var plain = AttributedString(line[from..<m.range.lowerBound]); if title != nil { plain.font = .title3.bold() }
            var part = AttributedString(m.1 ?? m.2 ?? "")
            if m.1 != nil { part.font = title != nil ? .title3.bold() : .body.bold(); part.foregroundColor = strong } else { part.underlineStyle = .single }
            all += plain + part
            from = m.range.upperBound
        }
        var rest = AttributedString(line[from...]); if title != nil { rest.font = .title3.bold() }
        all += rest
    }
    return all
}

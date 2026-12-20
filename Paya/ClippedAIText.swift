import SwiftUI

/// AI answers can be long. Show the first two short sentences; the rest opens on tap.
/// One rule for every AI card so no card turns into a paragraph.
enum ShortText {
    static func sentences(_ text: String) -> [String] {
        var out: [String] = []
        var current = ""
        let chars = Array(text.replacingOccurrences(of: "\n", with: " "))
        for (i, ch) in chars.enumerated() {
            current.append(ch)
            if ".!?".contains(ch) {
                let next = i + 1 < chars.count ? chars[i + 1] : " "
                if next == " " { out.append(current.trimmingCharacters(in: .whitespaces)); current = "" }
            }
        }
        let rest = current.trimmingCharacters(in: .whitespaces)
        if !rest.isEmpty { out.append(rest) }
        return out
    }

    /// First `n` sentences, and whether anything was cut.
    static func clip(_ text: String, sentences n: Int = 2) -> (short: String, cut: Bool) {
        let all = sentences(text)
        guard all.count > n else { return (text, false) }
        return (all.prefix(n).joined(separator: " "), true)
    }
}

struct ClippedAIText: View {
    let text: String
    var size: CGFloat = 15
    var color: Color = Pulse.textPrimary
    var sentenceLimit: Int = 2
    @State private var expanded = false

    var body: some View {
        let c = ShortText.clip(text, sentences: sentenceLimit)
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: expanded ? text : c.short)
                .font(.pulse(size: size))
                .foregroundColor(color)
                .fixedSize(horizontal: false, vertical: true)
            if c.cut {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { expanded.toggle() }
                } label: {
                    Text(Tr.t(expanded ? "Show less" : "More"))
                        .font(.pulse(size: 13, weight: .semibold))
                        .foregroundColor(Pulse.aiText)
                        .frame(minHeight: 44, alignment: .leading)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

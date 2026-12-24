import SwiftUI

/// Backlog W6 A (Emin, 24 Dec): "Ən çox yediklərin" — a shopping list made from the foods you log most.
/// Tick items off in the shop (ticks reset each week), share the list as text. Nothing is ordered or sent anywhere
/// unless you share it yourself.
struct GroceryListView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var items: [FoodMemoryEntry] = []
    @State private var got: Set<String> = []

    private static var weekKey: String {
        let c = Calendar.current.dateComponents([.yearForWeekOfYear, .weekOfYear], from: Date())
        return "grocery_got_\(c.yearForWeekOfYear ?? 0)_\(c.weekOfYear ?? 0)"
    }

    var body: some View {
        NavigationStack {
            Group {
                if items.isEmpty {
                    VStack(spacing: 10) {
                        Text(verbatim: "🛒").font(.system(size: 44))
                        Text(NCopy.t("Log a few meals and your list fills itself", "Bir neçə yemək qeyd et, siyahı özü dolacaq"))
                            .font(.pulse(size: 15)).foregroundColor(Pulse.textSecondary).multilineTextAlignment(.center)
                    }
                    .padding(32)
                } else {
                    List {
                        ForEach(items) { e in
                            let on = got.contains(e.key)
                            Button { toggle(e.key) } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: on ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 22)).foregroundColor(on ? Pulse.positive : Pulse.textTertiary)
                                    Text(verbatim: e.emoji).font(.system(size: 24))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(verbatim: Tr.t(e.name)).font(.pulse(size: 16, weight: .semibold))
                                            .foregroundColor(on ? Pulse.textTertiary : Pulse.textPrimary)
                                            .strikethrough(on)
                                        Text(verbatim: NCopy.f("Usually %@ · %lld times", "Adətən %@ · %lld dəfə", e.amountText, e.count))
                                            .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).lineLimit(1)
                                    }
                                }
                                .frame(minHeight: 48)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle(NCopy.t("Shopping list", "Bazar siyahısı"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(NCopy.t("Close", "Bağla")) { dismiss() } }
                if !items.isEmpty {
                    ToolbarItem(placement: .primaryAction) {
                        ShareLink(item: shareText) { Image(systemName: "square.and.arrow.up") }
                            .accessibilityLabel(Text(NCopy.t("Share", "Paylaş")))
                    }
                }
            }
        }
        .onAppear(perform: load)
    }

    private var shareText: String {
        NCopy.t("Shopping list", "Bazar siyahısı") + "\n" +
        items.filter { !got.contains($0.key) }.map { "• \($0.emoji) \(Tr.t($0.name))" }.joined(separator: "\n")
    }

    private func load() {
        let monthAgo = Date().addingTimeInterval(-30 * 86400)
        items = Array(FoodMemoryStore.all()
            .filter { $0.lastUsed >= monthAgo && !$0.isLiquid || ($0.isLiquid && $0.count >= 3 && $0.lastUsed >= monthAgo) }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.lastUsed > $1.lastUsed }
            .prefix(15))
        got = Set(UserDefaults.standard.stringArray(forKey: Self.weekKey) ?? [])
    }

    private func toggle(_ k: String) {
        Haptics.light()
        if got.contains(k) { got.remove(k) } else { got.insert(k) }
        UserDefaults.standard.set(Array(got), forKey: Self.weekKey)
    }
}

/// One-line entry on Qidalanma for the shopping list.
struct GroceryListRow: View {
    var onTap: () -> Void
    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                Text(verbatim: "🛒").font(.system(size: 22))
                Text(NCopy.t("Shopping list", "Bazar siyahısı")).font(.pulse(size: 15, weight: .semibold))
                    .foregroundColor(Pulse.textPrimary)
                Spacer()
                Image(systemName: "chevron.right").font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textTertiary)
            }
            .padding(.horizontal, 16).frame(minHeight: 52)
            .background(RoundedRectangle(cornerRadius: 18).fill(Pulse.surfaceFallback))
        }
        .buttonStyle(.plain)
    }
}

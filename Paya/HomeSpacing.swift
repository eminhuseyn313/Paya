import SwiftUI

/// Used on every screen (Emin Dec 30: "You should be adding this for all screens"), not only Home.
/// Dec 30 (Emin: "the problem is ... the pixels space between the cards and UX items"): one spacing system for Home.
/// 8-point grid: screen edge 16, card to card 16, inside a card 16, tiles in a grid 12, a button under its own card 12.
/// Many Home cards stay in the list while hidden (an empty block keeps their data loading), and each one still
/// took a 16 pt gap, so hidden cards left 32–48 pt holes. `.homeSlot()` gives a card its gap only while it shows.
enum HomeSpace {
    nonisolated static let edge: CGFloat = 16
    nonisolated static let cardGap: CGFloat = 16
    nonisolated static let cardPadding: CGFloat = 16
    nonisolated static let gridGap: CGFloat = 12
    nonisolated static let attached: CGFloat = 12
}

private struct HomeSlotModifier: ViewModifier {
    var gap: CGFloat = HomeSpace.cardGap
    @State private var empty = true
    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: Bool.self) { $0.size.height < 2 } action: { empty = $0 }
            .padding(.bottom, empty ? 0 : gap)
    }
}

extension View {
    /// One Home card: 16 pt below it while it shows, nothing while it is hidden.
    func homeSlot(gap: CGFloat = HomeSpace.cardGap) -> some View { modifier(HomeSlotModifier(gap: gap)) }
}

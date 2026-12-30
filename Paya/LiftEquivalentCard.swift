import SwiftUI

// MARK: - Lift Equivalent
//
// End-of-session motivation: translate the session's total volume (sets ×
// reps × kg, already dual-dumbbell-corrected by TrainViewModel) into
// something tangible — "you lifted 1.4 elephants" — plus a "next up"
// teaser so there's always a concrete number to chase.
//
// Reference weights are rounded, commonly cited averages (not measured
// specimens), which is why the card carries an "approximate" footnote.
// The ladder is deliberately dense at the low end (typical sessions are
// ~2,000–12,000 kg of volume) so most sessions land on a relatable object
// rather than always hitting the elephant.

enum LiftEquivalentEngine {

    struct Reference {
        let singular: String   // includes article: "an elephant"
        let plural: String     // "elephants"
        let emoji: String
        let weightKg: Double

        /// Asset-catalog illustration, e.g. "a T. rex" -> "Lift_t_rex".
        var imageName: String {
            "Lift_" + singular.split(separator: " ").dropFirst().joined(separator: "_")
                .lowercased().replacingOccurrences(of: ".", with: "")
        }
    }

    struct Result {
        let reference: Reference
        let ratio: Double          // volume / reference weight, always >= 1
        let next: Reference?       // next rung up, nil at the top
    }

    /// Ascending by weight.
    static let ladder: [Reference] = [
        Reference(singular: "a Labrador", plural: "Labradors", emoji: "🐕", weightKg: 30),
        Reference(singular: "an emperor penguin", plural: "emperor penguins", emoji: "🐧", weightKg: 35),
        Reference(singular: "a kangaroo", plural: "kangaroos", emoji: "🦘", weightKg: 65),
        Reference(singular: "a grown adult", plural: "grown adults", emoji: "🧍", weightKg: 70),
        Reference(singular: "a giant panda", plural: "giant pandas", emoji: "🐼", weightKg: 100),
        Reference(singular: "a gorilla", plural: "gorillas", emoji: "🦍", weightKg: 160),
        Reference(singular: "a lion", plural: "lions", emoji: "🦁", weightKg: 190),
        Reference(singular: "a tiger", plural: "tigers", emoji: "🐅", weightKg: 220),
        Reference(singular: "a motorcycle", plural: "motorcycles", emoji: "🏍️", weightKg: 250),
        Reference(singular: "a brown bear", plural: "brown bears", emoji: "🐻", weightKg: 300),
        Reference(singular: "a crocodile", plural: "crocodiles", emoji: "🐊", weightKg: 400),
        Reference(singular: "a grand piano", plural: "grand pianos", emoji: "🎹", weightKg: 450),
        Reference(singular: "a camel", plural: "camels", emoji: "🐪", weightKg: 500),
        Reference(singular: "a cow", plural: "cows", emoji: "🐄", weightKg: 700),
        Reference(singular: "a bison", plural: "bison", emoji: "🦬", weightKg: 800),
        Reference(singular: "a walrus", plural: "walruses", emoji: "🦭", weightKg: 1_000),
        Reference(singular: "a small car", plural: "small cars", emoji: "🚗", weightKg: 1_200),
        Reference(singular: "a giraffe", plural: "giraffes", emoji: "🦒", weightKg: 1_200),
        Reference(singular: "a hippo", plural: "hippos", emoji: "🦛", weightKg: 1_500),
        Reference(singular: "a white rhino", plural: "white rhinos", emoji: "🦏", weightKg: 2_300),
        Reference(singular: "an orca", plural: "orcas", emoji: "🐬", weightKg: 4_000),
        Reference(singular: "a tractor", plural: "tractors", emoji: "🚜", weightKg: 5_000),
        Reference(singular: "an elephant", plural: "elephants", emoji: "🐘", weightKg: 6_000),
        Reference(singular: "a T. rex", plural: "T. rexes", emoji: "🦖", weightKg: 8_000),
        Reference(singular: "a school bus", plural: "school buses", emoji: "🚌", weightKg: 11_000),
        Reference(singular: "a fire truck", plural: "fire trucks", emoji: "🚒", weightKg: 18_000),
        Reference(singular: "a humpback whale", plural: "humpback whales", emoji: "🐋", weightKg: 30_000),
        Reference(singular: "an airliner", plural: "airliners", emoji: "✈️", weightKg: 41_000),
        Reference(singular: "a space shuttle", plural: "space shuttles", emoji: "🚀", weightKg: 75_000),
        Reference(singular: "a blue whale", plural: "blue whales", emoji: "🐳", weightKg: 100_000),
    ]

    /// Localized one-line headline, shared by the finish screen and the share image.
    static func headline(for r: Result) -> String {
        if r.ratio < 1.25 { return Tr.f("You lifted %@", Tr.t(r.reference.singular)) }
        let count = r.ratio >= 10 ? String(format: "%.0f", r.ratio) : num1(r.ratio)
        return Tr.f("You lifted %@ %@", count, Tr.t(r.reference.plural))
    }

    private static let picksKey = "paya_lift_picks"       // sessionId -> object
    private static let unlockedKey = "paya_lift_unlocked" // collection album

    static var unlocked: Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: unlockedKey) ?? [])
    }

    /// A different object each session: any one that fits 1–15 times into the volume and
    /// was not shown recently, preferring ones not yet collected. The choice is saved per
    /// session so re-opening a summary shows the same picture. Nil under 30 kg.
    static func equivalent(forVolumeKg volume: Double, sessionId: UUID?) -> Result? {
        let fitting = ladder.filter { $0.weightKg <= volume }
        guard let heaviest = fitting.last else { return nil }
        let defaults = UserDefaults.standard
        var picks = defaults.dictionary(forKey: picksKey) as? [String: String] ?? [:]
        var order = defaults.stringArray(forKey: picksKey + "_order") ?? []

        let key = sessionId?.uuidString
        var chosen = key.flatMap { picks[$0] }.flatMap { name in fitting.first { $0.singular == name } }
        if chosen == nil {
            let recent = Set(order.suffix(6).compactMap { picks[$0] })
            var pool = fitting.filter { volume / $0.weightKg <= 15 && !recent.contains($0.singular) }
            let fresh = pool.filter { !unlocked.contains($0.singular) }
            if !fresh.isEmpty { pool = fresh }
            chosen = pool.randomElement() ?? heaviest
            if let key, let chosen {
                picks[key] = chosen.singular
                order.append(key)
                defaults.set(picks, forKey: picksKey)
                defaults.set(order, forKey: picksKey + "_order")
                defaults.set(Array(unlocked.union([chosen.singular])), forKey: unlockedKey)
            }
        }
        guard let ref = chosen else { return nil }
        return Result(reference: ref, ratio: volume / ref.weightKg,
                      next: ladder.first { $0.weightKg > volume })
    }
}

/// Everything "lifted" so far; the rest stay hidden until earned.
struct LiftCollectionSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let have = LiftEquivalentEngine.unlocked
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: HomeSpace.gridGap)], spacing: HomeSpace.gridGap) {
                    ForEach(LiftEquivalentEngine.ladder, id: \.singular) { item in
                        let got = have.contains(item.singular)
                        VStack(spacing: 4) {
                            Image(decorative: item.imageName)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 80, height: 80)
                                // Not collected yet: dimmed, colourless.
                                .grayscale(got ? 0 : 1)
                                .opacity(got ? 1 : 0.35)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                            Text(verbatim: got ? Tr.t(item.singular) : "\(Int(item.weightKg).formatted()) kg")
                                .font(.pulse(.caption))
                                .foregroundColor(got ? Pulse.textPrimary : Pulse.textTertiary)
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                        }
                        .padding(.vertical, 8)
                        .padding(.horizontal, 4)
                        .frame(maxWidth: .infinity, minHeight: 128, alignment: .top)
                        .background(Pulse.surfaceFallback)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(16)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(Tr.f("Collection %lld of %lld", have.count, LiftEquivalentEngine.ladder.count))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(Tr.t("Close")) { dismiss() } } }
        }
    }
}

struct LiftEquivalentCard: View {
    let volumeKg: Double
    let prefersLbs: Bool
    var sessionId: UUID? = nil

    @State private var appeared = false
    @State private var showCollection = false

    private var result: LiftEquivalentEngine.Result? {
        LiftEquivalentEngine.equivalent(forVolumeKg: volumeKg, sessionId: sessionId)
    }

    /// Object names are looked up through `Tr` (key = the English phrase) and sentence
    /// templates carry no articles/plurals of their own, so the Azerbaijani reads
    /// naturally: numerals take a singular noun ("2,3 fil qədər"), "bir" replaces the
    /// English article, and "qədər" governs the bare noun.
    private func headline(_ r: LiftEquivalentEngine.Result) -> String {
        LiftEquivalentEngine.headline(for: r)
    }

    private func weightText(_ kg: Double) -> String {
        let value = prefersLbs ? kg * WeightUnit.lbPerKg : kg
        return "\(Int(value.rounded()).formatted()) \(WeightUnit.label(prefersLbs))"
    }

    var body: some View {
        if let r = result {
            VStack(spacing: 10) {
                Image(decorative: r.reference.imageName)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                    .frame(maxWidth: 260, maxHeight: 260)
                    .scaleEffect(appeared ? 1 : 0.4)
                    .rotationEffect(.degrees(appeared ? 0 : -12))

                VStack(spacing: 4) {
                    Text(headline(r))
                        .font(.pulse(size: 16, weight: .bold, design: .rounded))
                        .foregroundColor(Pulse.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(Tr.f("%@ moved this session", weightText(volumeKg)))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let next = r.next {
                        HStack(spacing: 8) {
                            Image(decorative: next.imageName)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 36, height: 36)
                                .grayscale(1)
                                .opacity(0.5)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                            // The second slot of this localized format used to hold an emoji;
                            // the silhouette replaces it, so collapse the leftover space.
                            Text(Tr.f("Next up: %@ %@ — %@ to go",
                                      Tr.t(next.singular), "",
                                      weightText(max(0, next.weightKg - volumeKg)))
                                    .replacingOccurrences(of: "  ", with: " "))
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.aiText)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        // Progress toward the next object (this session's volume vs its weight).
                        ProgressView(value: min(1, max(0, volumeKg / next.weightKg)))
                            .tint(Pulse.ai)
                            .frame(maxWidth: 200)
                        Text(verbatim: "\(Int((min(1, volumeKg / next.weightKg) * 100).rounded()))%")
                            .font(.pulse(size: 13, weight: .bold, design: .rounded))
                            .foregroundColor(Pulse.aiText)
                    } else {
                        Text(Tr.t("Top of the scale — nothing heavier left to compare to 🏆"))
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.aiText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Button { showCollection = true } label: {
                        Text(verbatim: Tr.f("Collection %lld of %lld", LiftEquivalentEngine.unlocked.count, LiftEquivalentEngine.ladder.count))
                            .font(.pulse(size: 13, weight: .bold))
                            .foregroundColor(Pulse.aiText)
                            .frame(minHeight: 44)
                    }
                    Text("Approximate average weights, for fun")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .payaCard(padding: 14)
            .sheet(isPresented: $showCollection) { LiftCollectionSheet() }
            .onAppear {
                if UIAccessibility.isReduceMotionEnabled {
                    appeared = true
                } else {
                    withAnimation(.spring(response: 0.5, dampingFraction: 0.55).delay(0.5)) {
                        appeared = true
                    }
                }
            }
        }
    }
}

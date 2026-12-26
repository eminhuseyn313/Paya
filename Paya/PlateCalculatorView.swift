import SwiftUI

// MARK: - Plate Calculator View
// "What do I actually load on the bar for this weight" — shown from the
// number pad while logging a set.

struct PlateCalculatorView: View {

    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var appState

    var targetWeightKg: Double
    var sessionColor: Color

    // Remembers your last bar choice across uses — most gyms only have one
    // or two bar types, re-picking it every single set is friction with no
    // payoff.
    @AppStorage("plateCalculator_barWeight") private var storedBarWeight: Double = PlateCalculator.BarWeight.olympic.rawValue
    @State private var barWeight: PlateCalculator.BarWeight = .olympic

    private var useLbs: Bool { appState.profile.prefersLbs }
    private var unit: String { WeightUnit.label(useLbs) }

    /// Everything below is in the user's own unit (kg or lb), so pound gyms get 45 / 35 / 25 plates.
    private var breakdown: PlateMath.Breakdown {
        PlateCalculator.breakdown(totalKg: targetWeightKg, bar: barWeight, useLbs: useLbs)
    }
    private var plates: [Double] { breakdown.perSide }
    private var targetDisplay: Double { WeightUnit.display(targetWeightKg, useLbs: useLbs) }
    private var achieved: Double { breakdown.achieved }
    private var barDisplay: Double { barWeight.weight(useLbs: useLbs) }

    private var isExactMatch: Bool {
        abs(achieved - targetDisplay) < (useLbs ? 0.25 : 0.05)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Picker("Bar", selection: $barWeight) {
                    ForEach(PlateCalculator.BarWeight.allCases) { bar in
                        Text(bar.label(useLbs: useLbs)).tag(bar)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.top, 12)

                Text(verbatim: "\(WeightUnit.text(targetDisplay)) \(unit) " + Tr.t("total"))
                    .font(.title2.bold())

                if !isExactMatch {
                    Text(verbatim: Tr.f("Closest with these plates: %@ %@", WeightUnit.text(achieved), unit))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.warning)
                }

                // Visual bar
                HStack(spacing: 3) {
                    ForEach(Array(plates.reversed().enumerated()), id: \.offset) { _, plate in
                        PlateBar(weightKg: useLbs ? WeightUnit.kg(fromLb: plate) : plate, label: WeightUnit.text(plate), color: sessionColor)
                    }
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Pulse.textTertiary)
                        .frame(width: 50, height: 14)
                }
                .frame(height: 140, alignment: .center)
                .frame(maxWidth: .infinity)

                Text("Per side — mirror on the other end")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)

                if plates.isEmpty {
                    Text(targetDisplay < barDisplay
                         ? Tr.t("Target is lighter than the bar itself.")
                         : Tr.t("No plates needed — bar weight only."))
                        .font(.pulse(.bodySm))
                        .foregroundColor(Pulse.textTertiary)
                        .padding(.top, 8)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(Dictionary(grouping: plates, by: { $0 }).sorted { $0.key > $1.key }), id: \.key) { weight, group in
                            HStack {
                                Text("\(group.count) ×")
                                    .font(.pulse(size: 15, weight: .semibold))
                                    .foregroundColor(Pulse.textTertiary)
                                Text(verbatim: "\(WeightUnit.text(weight)) \(unit) " + Tr.t(group.count > 1 ? "plates" : "plate"))
                                    .font(.pulse(size: 15, weight: .semibold))
                                Spacer()
                            }
                        }
                    }
                    .payaCard(padding: 14)
                    .padding(.horizontal, 20)
                }

                Spacer()
            }
            .padding(.bottom, 20)
            .navigationTitle("Plate Calculator")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Close")) { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .onAppear {
            barWeight = PlateCalculator.BarWeight(rawValue: storedBarWeight) ?? .olympic
        }
        .onChange(of: barWeight) { _, newValue in
            storedBarWeight = newValue.rawValue
        }
        .presentationDetents([.medium, .large])
    }
}

private struct PlateBar: View {
    var weightKg: Double
    var label: String
    var color: Color

    /// Taller/wider plates for heavier weight, roughly matching real
    /// commercial plate proportions (bumper-plate-style uniform diameter
    /// isn't universal, but relative sizing communicates "big vs small"
    /// plate at a glance, which is the point here).
    private var height: CGFloat {
        // weightKg is the plate's kilogram size (a 45 lb plate is about 20.4 kg).
        switch weightKg {
        case 22...: return 140
        case 17..<22: return 120
        case 12..<17: return 105
        case 8..<12: return 90
        case 4..<8: return 70
        case 2..<4: return 55
        default: return 45
        }
    }
    private var width: CGFloat {
        weightKg >= 10 ? 18 : 12
    }

    var body: some View {
        VStack(spacing: 2) {
            RoundedRectangle(cornerRadius: 4)
                .fill(color.opacity(weightKg >= 10 ? 0.85 : 0.5))
                .frame(width: width, height: height)
            Text(verbatim: label)
                .font(.pulse(size: 13, weight: .bold))
                .foregroundColor(Pulse.textTertiary)
        }
    }
}

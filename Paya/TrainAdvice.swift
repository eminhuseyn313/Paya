import SwiftUI

// MARK: - Dec 31 (Emin's pick 1B "Bir məsləhət düyməsi")
//
// The "Daha yüngül gün tövsiyə olunur · 2 səbəb" banner and the separate "Qısa variant · Qısa et" card
// became one small button inside the Məşq card. Tapping it opens a sheet with the reasons,
// "What do these mean?" (glossary) and "Qısa et · 20 dəq". Every piece is still there.

struct TrainAdviceButton: View {
    let adjustment: RecoveryAdjuster.Adjustment
    let action: () -> Void

    static func line(_ a: RecoveryAdjuster.Adjustment) -> String {
        let pct = abs(Int(((a.multiplier - 1.0) * 100).rounded()))
        if a.multiplier > 1.0 { return NCopy.f("Today a bit more · %lld%%", "Bu gün bir az çox · %lld%%", pct) }
        if a.severity == .deload { return NCopy.f("Today easy · %lld%% less", "Bu gün asan · %lld%% az", pct) }
        return NCopy.f("Today lighter · %lld%% less", "Bu gün yüngül · %lld%% az", pct)
    }

    var body: some View {
        Button { Haptics.light(); action() } label: {
            HStack(spacing: 8) {
                Image(systemName: adjustment.multiplier > 1.0 ? "arrow.up.circle.fill" : "lightbulb.fill")
                    .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.energyText)
                Text(verbatim: Self.line(adjustment))
                    .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    .lineLimit(1).minimumScaleFactor(0.85)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.energyText)
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Pulse.energy.opacity(0.12)))
            .contentShape(Rectangle())
        }
        .buttonStyle(PulsePress())
        .accessibilityHint(Text(NCopy.t("Shows the reasons and the shorter option", "Səbəbləri və qısa variantı göstərir")))
    }
}

struct TrainAdviceSheet: View {
    let adjustment: RecoveryAdjuster.Adjustment
    let canShorten: Bool
    let onShorten: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var showGlossary = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(verbatim: PulseRecoveryBadge.headline(adjustment))
                        .font(.pulse(size: 20, weight: .bold)).foregroundColor(Pulse.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(adjustment.reasons) { reason in
                            HStack(alignment: .top, spacing: 12) {
                                Image(systemName: reason.icon).font(.pulse(size: 15, weight: .semibold))
                                    .foregroundColor(Pulse.energyText).frame(width: 24)
                                Text(Tr.t(reason.text)).font(.pulse(size: 15)).foregroundColor(Pulse.textPrimary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .pulseSurface(radius: 16, padding: 16)
                    Button { showGlossary = true } label: {
                        Label(Tr.t("What do these mean?"), systemImage: "questionmark.circle")
                            .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.aiText)
                            .frame(minHeight: 44)
                    }
                    if canShorten {
                        Button {
                            Haptics.light(); onShorten(); dismiss()
                        } label: {
                            Label(NCopy.t("Use shorter · 20 min", "Qısa et · 20 dəq"), systemImage: "bolt.fill")
                                .font(.pulse(size: 17, weight: .bold)).foregroundColor(Pulse.onFill)
                                .frame(maxWidth: .infinity, minHeight: 52)
                                .background(Capsule().fill(Pulse.energy))
                        }
                        .buttonStyle(PulsePress())
                        Text(NCopy.t("Big lifts only", "Yalnız böyük hərəkətlər"))
                            .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(16)
            }
            .navigationTitle(NCopy.t("Today's advice", "Bugünkü məsləhət"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(Tr.t("Done")) { dismiss() } } }
            .sheet(isPresented: $showGlossary) { GlossarySheet() }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Dec 31 (Emin's pick 2B "Şəkilli 2 sütun"): today's moves before the workout as photo tiles, 2 a row.
// Tap opens the move's page (same as the old row). Number, name, plan and last result all stay.

struct TrainExerciseTile: View {
    let number: Int
    let exercise: ExerciseDefinition
    let color: Color
    var lastText: String? = nil
    let onTap: () -> Void

    var body: some View {
        let lib = ExerciseLibraryMatcher.match(name: exercise.name)
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .topLeading) {
                    Color.clear
                        .frame(height: 104)
                        .overlay {
                            CachedAsyncImage(url: lib?.thumbnailURL ?? lib?.imageURLs.first, contentMode: .fill,
                                             targetSize: CGSize(width: 240, height: 210),
                                             localAssetName: lib?.localIllustrationAssetName)
                        }
                        .background(Pulse.ink.opacity(0.06))
                        .clipped()
                    Text(verbatim: "\(number)")
                        .font(.pulse(size: 13, weight: .bold, design: .rounded)).foregroundColor(.white)
                        .padding(.horizontal, 8).frame(height: 22)
                        .background(Capsule().fill(Color.black.opacity(0.55)))
                        .padding(8)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: Tr.exercise(exercise.name))
                        .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                        .lineLimit(1).minimumScaleFactor(0.85)
                    Text(verbatim: "\(exercise.sets) × \(exercise.repRange.display)")
                        .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).lineLimit(1)
                    Text(verbatim: lastText ?? "–")
                        .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.recovery)
                        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
                }
                .padding(.horizontal, 10).padding(.top, 8).padding(.bottom, 10)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Pulse.surfaceFallback)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(PulsePress())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: Tr.exercise(exercise.name) + ", \(exercise.sets) × \(exercise.repRange.display)"
                                 + (lastText.map { ", " + Tr.t("Last time") + " " + $0 } ?? "")))
    }
}

import SwiftUI
import SwiftData

// MARK: - Behavior Tag Picker
//
// Tappable behavior tag grid used in both the morning check-in
// and as a standalone dashboard card. Each tag feeds the
// BehaviorRecoveryEngine which correlates behaviors with
// next-day recovery (see BehaviorTag.swift).

struct BehaviorTagPicker: View {

    @Environment(\.modelContext) private var modelContext
    @State private var activeTags: Set<String> = []

    /// If true, shows as an inline section (for check-in).
    /// If false, shows as a standalone .payaCard.
    var inline: Bool = false

    var body: some View {
        let content = VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "tag.fill")
                    .foregroundColor(Pulse.ai)
                    .font(.pulse(.caption))
                Text("Today's behaviors")
                    .font(.pulse(size: 15, weight: .semibold))
                Spacer()
                if !activeTags.isEmpty {
                    Text(verbatim: Tr.f("%lld tagged", activeTags.count))
                        .font(.pulse(size: 13))
                        .foregroundColor(Pulse.textSecondary)
                }
            }

            Text("Tag what you did today — Paya correlates these with your recovery.")
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)

            ForEach(BehaviorCategory.allCases) { category in
                let tags = BehaviorTags.all.filter { $0.category == category }
                VStack(alignment: .leading, spacing: 6) {
                    Text(category.displayName.uppercased())
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(Pulse.textTertiary)

                    FlowLayout(spacing: 6) {
                        ForEach(tags) { tag in
                            let isOn = activeTags.contains(tag.id)
                            Button {
                                withAnimation(.spring(response: 0.25)) {
                                    if isOn {
                                        activeTags.remove(tag.id)
                                    } else {
                                        activeTags.insert(tag.id)
                                    }
                                    BehaviorStore.toggleTag(tag.id, context: modelContext)
                                }
                                Haptics.light()
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: tag.icon)
                                        .font(.pulse(.caption))
                                    Text(tag.label)
                                        .font(.pulse(.caption))
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(isOn ? Color(hex: tag.colorHex).opacity(0.2) : Pulse.surfaceElevatedFallback)
                                .foregroundStyle(isOn ? Color(hex: tag.colorHex) : .primary)
                                .clipShape(Capsule())
                                .overlay(
                                    Capsule()
                                        .strokeBorder(isOn ? Color(hex: tag.colorHex).opacity(0.5) : .clear, lineWidth: 1)
                                )

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
                            .buttonStyle(PulsePress())
                        }
                    }
                }
            }
        }

        Group {
            if inline {
                content
            } else {
                content.payaCard(padding: 14)
            }
        }
        .onAppear { loadExisting() }   // Dec 27: today's tags were never read back, so they looked untagged
    }

    func loadExisting() {
        if let log = BehaviorStore.todaysLog(context: modelContext) {
            activeTags = Set(log.tagIds)
        }
    }
}

// MARK: - Behavior ↔ Recovery Map Card
//
// Dashboard card that surfaces the strongest behavior ↔ recovery
// correlations. Whoop charges $30/month for this via "Behavior
// Trends". Paya does it free, on-device.
//
// Research basis: Whoop's published population data shows alcohol
// suppresses next-day HRV by ~15%, cold exposure improves it ~8%,
// stretching improves it ~5%. Our engine uses the user's own data.

struct BehaviorRecoveryCard: View {

    @Environment(\.modelContext) private var modelContext
    @State private var insights: [BehaviorRecoveryEngine.BehaviorInsight] = []
    @State private var isLoading = true
    @State private var showAllInsights = false
    /// Dec 27 (Emin #6, pick A): days with at least one habit logged (the engine needs about 14).
    @State private var taggedDays = 0
    @State private var showTags = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "arrow.triangle.branch")
                    .foregroundColor(Pulse.ai)
                    .font(.pulse(.caption))
                // Dec 27: plain name instead of "Davranış ↔ Bərpa".
                Text(verbatim: NCopy.t("Habits and recovery", "Vərdişlər və bərpa"))
                    .font(.pulse(size: 15, weight: .semibold))
                Spacer()
                if !insights.isEmpty {
                    Text("\(insights.count) patterns")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.aiText)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Pulse.ai.opacity(0.1))
                        .clipShape(Capsule())
                }
            }

            if isLoading {
                HStack(spacing: 6) {
                    ProgressView()
                        .scaleEffect(0.7)
                    Text("Analyzing patterns…")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.vertical, 8)
            } else if insights.isEmpty {
                // Dec 27 (Emin #6 "too bad for UI", pick A): a ring that fills toward 14 logged days and
                // one button to log today, instead of a paragraph.
                let goal = 14
                let done = min(goal, taggedDays)
                VStack(spacing: 8) {
                    ZStack {
                        Circle().stroke(Pulse.track, lineWidth: 8)
                        Circle().trim(from: 0, to: CGFloat(done) / CGFloat(goal))
                            .stroke(Pulse.ai, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Text(verbatim: "\(done)/\(goal)")
                            .font(.pulse(size: 17, weight: .bold, design: .rounded)).monospacedDigit()
                            .foregroundColor(Pulse.textPrimary)
                    }
                    .frame(width: 76, height: 76)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(NCopy.f("%lld of %lld days logged", "%lld/%lld gün qeyd edildi", done, goal))
                    // Dec 30: "2/14" meant nothing on its own; say what the 14 days are for.
                    Text(verbatim: NCopy.f("%lld days to your first result", "Nəticəyə %lld gün qalıb", goal - done))
                        .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                    Button { showTags = true; Haptics.select() } label: {
                        Text(verbatim: NCopy.t("Log today", "Bu günü qeyd et"))
                            .font(.pulse(size: 16, weight: .bold))
                            .foregroundColor(Pulse.onFill)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(RoundedRectangle(cornerRadius: 14).fill(Pulse.ai))
                    }
                    .buttonStyle(PulsePress())
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
            } else {
                let displayInsights = showAllInsights ? insights : Array(insights.prefix(3))
                ForEach(displayInsights) { insight in
                    insightRow(insight)
                }

                if insights.count > 3 {
                    Button {
                        withAnimation { showAllInsights.toggle() }
                    } label: {
                        Text(verbatim: showAllInsights ? Tr.t("Show less") : Tr.f("See all %lld patterns", insights.count))
                            .font(.pulse(size: 13, weight: .semibold))
                            .foregroundColor(Pulse.aiText)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
                }
            }

            // Footer: only once there are patterns to read (Dec 30, Emin: extra text on Sağlamlıq).
            if !insights.isEmpty {
                HStack(spacing: 4) {
                    Image(systemName: "info.circle")
                        .font(.pulse(.caption))
                    Text("Correlation, not causation. Based on your data only.")
                        .font(.pulse(.caption))
                }
                .foregroundColor(Pulse.textTertiary)
            }
        }
        .payaCard(padding: 14)
        .task {
            countTaggedDays()
            insights = await BehaviorRecoveryEngine.computeInsights(context: modelContext)
            isLoading = false
        }
        .sheet(isPresented: $showTags, onDismiss: countTaggedDays) {
            NavigationStack {
                ScrollView { BehaviorTagPicker(inline: true).padding(16) }
                    .background(Pulse.canvasFallback.ignoresSafeArea())
                    .navigationTitle(NCopy.t("Today's habits", "Bu günün vərdişləri"))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button(NCopy.t("Done", "Hazır")) { showTags = false } } }
            }
            .presentationDetents([.large])
        }
    }

    private func countTaggedDays() {
        let pid = ActiveProfile.id
        let from = Calendar.current.date(byAdding: .day, value: -60, to: .now) ?? .distantPast
        let d = FetchDescriptor<BehaviorLog>(predicate: #Predicate { $0.profileId == pid && $0.date >= from })
        taggedDays = ((try? modelContext.fetch(d)) ?? []).filter { !$0.tagIds.isEmpty }.count
    }

    @ViewBuilder
    private func insightRow(_ insight: BehaviorRecoveryEngine.BehaviorInsight) -> some View {
        HStack(spacing: 10) {
            // Icon
            ZStack {
                Circle()
                    .fill(Color(hex: insight.tag.colorHex).opacity(0.15))
                    .frame(width: 32, height: 32)
                Image(systemName: insight.tag.icon)
                    .font(.pulse(.caption))
                    .foregroundColor(Color(hex: insight.tag.colorHex))
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(insight.tag.label)
                    .font(.pulse(size: 13, weight: .semibold))
                Text(insight.text)
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()

            // Delta badge
            VStack(spacing: 1) {
                Image(systemName: insight.isPositive ? "arrow.up.right" : "arrow.down.right")
                    .font(.pulse(size: 13, weight: .bold))
                Text("\(Int(abs(insight.delta)))%")
                    .font(.pulse(size: 13, weight: .bold))
            }
            .foregroundColor(insight.isPositive ? Pulse.positive : Pulse.warning)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                (insight.isPositive ? Pulse.positive : Pulse.warning).opacity(0.1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .padding(.vertical, 4)
    }
}

import SwiftUI

// MARK: - Narrative Card
//
// Displays a DailyNarrativeEngine.Narrative — the ONE headline finding for
// today, with everything else as ranked supporting points instead of
// separate cards. Sits at the top of the Health tab's Insights section,
// ahead of the individual per-domain cards it draws from — those still
// exist below for anyone who wants the full detail behind any one signal;
// this is the "read this first" layer.

struct NarrativeCard: View {

    var narrative: DailyNarrativeEngine.Narrative?
    var isLoading: Bool
    @State private var expanded = false

    var body: some View {
        if isLoading {
            loadingState
        } else if let narrative {
            content(narrative)
        }
        // Nothing to show and not loading → render nothing rather than an
        // empty-state card; a day with no signal worth surfacing shouldn't
        // occupy space at the top of the section.
    }

    /// Wellness signals are never red (design decision 5): the engine's red becomes amber.
    private func calm(_ hex: String) -> Color {
        hex.uppercased() == "DC2626" ? Pulse.warning : Color(hex: hex)
    }

    private var loadingState: some View {
        HStack(spacing: 10) {
            ProgressView()
                .tint(Pulse.ai)
            Text("Reading today's signals…")
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textSecondary)
            Spacer()
        }
        .payaCard(padding: 14)
    }

    private func content(_ narrative: DailyNarrativeEngine.Narrative) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                if !narrative.supporting.isEmpty {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                        expanded.toggle()
                    }
                }
            } label: {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.ai)
                        Text("Today's story")
                            .font(.pulse(size: 13, weight: .bold))
                            .foregroundColor(Pulse.textTertiary)
                            .textCase(.uppercase)
                        Spacer()
                        if narrative.sourceCount > 1 {
                            Text(verbatim: Tr.f("from %lld signals", narrative.sourceCount))
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                        }
                    }

                    HStack(alignment: .top, spacing: 12) {
                        ZStack {
                            Circle()
                                .fill(calm(narrative.headline.colorHex).opacity(0.15))
                                .frame(width: 36, height: 36)
                            Image(systemName: narrative.headline.icon)
                                .font(.pulse(size: 15, weight: .semibold))
                                .foregroundColor(calm(narrative.headline.colorHex))
                        }

                        VStack(alignment: .leading, spacing: 3) {
                            Text(verbatim: Tr.t(narrative.headline.source))
                                .font(.pulse(size: 13, weight: .bold))
                                .foregroundColor(calm(narrative.headline.colorHex))
                                .textCase(.uppercase)
                            Text(verbatim: Tr.t(narrative.headline.text))
                                .font(.pulse(size: 14, weight: .semibold))
                                .foregroundColor(Pulse.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        Spacer(minLength: 0)

                        if !narrative.supporting.isEmpty {
                            Image(systemName: expanded ? "chevron.up" : "chevron.down")
                                .font(.pulse(size: 13, weight: .bold))
                                .foregroundColor(Pulse.textTertiary)
                                .padding(.top, 2)
                        }
                    }
                }
            }
            .buttonStyle(.plain)

            if expanded && !narrative.supporting.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Divider().padding(.top, 12).padding(.bottom, 2)
                    ForEach(narrative.supporting) { point in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: point.icon)
                                .font(.pulse(.caption))
                                .foregroundColor(calm(point.colorHex))
                                .frame(width: 20)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: Tr.t(point.source))
                                    .font(.pulse(size: 13, weight: .bold))
                                    .foregroundColor(Pulse.textTertiary)
                                    .textCase(.uppercase)
                                Text(verbatim: Tr.t(point.text))
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            } else if !narrative.supporting.isEmpty {
                Text(verbatim: narrative.supporting.count == 1
                     ? Tr.t("+1 more signal · tap to expand")
                     : Tr.f("+%lld more signals · tap to expand", narrative.supporting.count))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
                    .padding(.top, 8)
            }
        }
        .payaCard(padding: 14)
    }
}

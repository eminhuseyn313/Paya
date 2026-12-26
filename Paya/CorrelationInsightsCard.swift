import SwiftUI
import SwiftData
import Charts

struct CorrelationInsightsCard: View {

    @Environment(\.modelContext) private var modelContext
    @State private var insights: [CorrelationEngine.Insight] = []
    @State private var laggedInsights: [CorrelationEngine.LaggedInsight] = []
    @State private var days: [CorrelationEngine.DailyMetrics] = []
    @State private var isLoading = true
    @State private var sampleDays = 0
    @State private var showDetail = false

    var body: some View {
        Button { showDetail = true } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(Pulse.ai.opacity(0.15))
                            .frame(width: 36, height: 36)
                        Image(systemName: "point.3.connected.trianglepath.dotted")
                            .font(.pulse(.bodySm))
                            .foregroundColor(Pulse.ai)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Correlations")
                            .font(.pulse(size: 15, weight: .semibold))
                            .foregroundColor(Pulse.textPrimary)
                        Text("\(sampleDays) days tracked · \(insights.count + laggedInsights.count) patterns found")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }

                if isLoading {
                    HStack {
                        Spacer()
                        ProgressView()
                            .padding(.vertical, 8)
                        Spacer()
                    }
                } else if insights.isEmpty {
                    Text(sampleDays < 8
                         ? Tr.t("Keep logging — need 8+ overlapping days to find patterns.")
                         : Tr.t("No strong correlations yet. Normal result — check back as more data builds up."))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                } else {
                    if let top = insights.first {
                        topInsightPreview(top)
                    }
                    if insights.count > 1 {
                        Text(verbatim: Tr.f("+%lld more patterns", insights.count - 1))
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                    }
                }
            }
            .payaCard(padding: 14)

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
        .buttonStyle(PulsePress())
        .task {
            days = await CorrelationEngine.gatherDailyMetrics(context: modelContext)
            sampleDays = days.count
            // Only strong, well-supported findings reach the screen (|r| >= 0.5, 14+ days).
            insights = CorrelationEngine.discoverInsights(from: days).filter { abs($0.r) >= 0.5 && $0.sampleSize >= 14 }
            laggedInsights = CorrelationEngine.discoverLaggedInsights(from: days).filter { abs($0.r) >= 0.5 && $0.sampleSize >= 14 }
            isLoading = false
        }
        .sheet(isPresented: $showDetail) {
            CorrelationDetailView(
                insights: insights,
                laggedInsights: laggedInsights,
                days: days,
                sampleDays: sampleDays
            )
        }
    }

    @ViewBuilder
    private func topInsightPreview(_ insight: CorrelationEngine.Insight) -> some View {
        let advice = CorrelationAdvice.generate(for: insight)
        VStack(alignment: .leading, spacing: 6) {
            Text(advice.headline)
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Text(advice.actionTip)
                .font(.pulse(.caption))
                .foregroundColor(Pulse.positive)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func strengthColor(_ r: Double) -> Color {
        switch abs(r) {
        case 0.6...: return Pulse.ai
        case 0.45..<0.6: return Pulse.recovery
        case 0.35..<0.45: return Pulse.positive
        default: return .secondary
        }
    }
}

// MARK: - Correlation Detail View

struct CorrelationDetailView: View {

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let insights: [CorrelationEngine.Insight]
    let laggedInsights: [CorrelationEngine.LaggedInsight]
    let days: [CorrelationEngine.DailyMetrics]
    let sampleDays: Int

    @State private var selectedInsight: CorrelationEngine.Insight?
    @State private var showBuilder = false
    @State private var builderMetricA: String = ""
    @State private var builderMetricB: String = ""

    private let accentPurple = Pulse.ai
    private let accentTeal = Pulse.recovery

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    headerSection
                    if !insights.isEmpty {
                        whatToTrySection
                        topInsightsSection
                        strengthMatrixSection
                    } else {
                        emptyStateSection
                    }
                    if !laggedInsights.isEmpty {
                        delayedEffectsSection
                    }
                    builderSection
                    methodologySection
                }
                .padding(16)
            }
            .navigationTitle("Correlations")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Close")) { dismiss() }
                }
            }
            .sheet(isPresented: $showBuilder) {
                CorrelationBuilderView(
                    initialMetricA: builderMetricA,
                    initialMetricB: builderMetricB
                )
            }
        }
    }

    // MARK: - Header

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(accentPurple.opacity(0.15))
                        .frame(width: 52, height: 52)
                    Image(systemName: "point.3.connected.trianglepath.dotted")
                        .font(.pulse(size: 20, weight: .semibold))
                        .foregroundColor(accentPurple)
                }
                VStack(alignment: .leading, spacing: 4) {
                    HeroNumberText(
                        value: "\(insights.count + laggedInsights.count)",
                        size: 28,
                        color: accentPurple
                    )
                    Text(verbatim: Tr.f("patterns discovered across %lld days", sampleDays))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
                Spacer()
            }

            if !insights.isEmpty || !laggedInsights.isEmpty {
                let strongCount = insights.filter { abs($0.r) >= 0.5 }.count
                let moderateCount = insights.filter { abs($0.r) >= 0.35 && abs($0.r) < 0.5 }.count
                HStack(spacing: 12) {
                    strengthPill("Strong", count: strongCount, color: accentPurple)
                    strengthPill("Moderate", count: moderateCount, color: accentTeal)
                    if !laggedInsights.isEmpty {
                        strengthPill("Delayed", count: laggedInsights.count, color: Pulse.warning)
                    }
                }
            }
        }
        .payaCard(padding: 16)
    }

    private func strengthPill(_ label: String, count: Int, color: Color) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text("\(count) \(label)")
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(color.opacity(0.08))
        .clipShape(Capsule())
    }

    // MARK: - Strength Matrix

    private var strengthMatrixSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("CORRELATION STRENGTH")
                .font(.pulse(size: 13, weight: .bold))
                .foregroundColor(Pulse.textTertiary)

            let sorted = insights.sorted { abs($0.r) > abs($1.r) }
            VStack(spacing: 2) {
                ForEach(sorted) { insight in
                    Button {
                        withAnimation(.spring(response: 0.3)) {
                            selectedInsight = selectedInsight?.id == insight.id ? nil : insight
                        }
                    } label: {
                        HStack(spacing: 0) {
                            RoundedRectangle(cornerRadius: 0)
                                .fill(barColor(insight.r))
                                .frame(
                                    width: max(20, CGFloat(abs(insight.r)) * 200),
                                    height: 32
                                )
                                .overlay(alignment: .leading) {
                                    Text(String(format: "%.2f", insight.r))
                                        .font(.pulse(size: 13, weight: .bold, design: .monospaced))
                                        .foregroundColor(Pulse.ink)
                                        .padding(.leading, 6)
                                }

                            Text("\(Tr.t(insight.metricA.label)) × \(Tr.t(insight.metricB.label))")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textPrimary)
                                .lineLimit(1)
                                .padding(.leading, 8)

                            Spacer()

                            Image(systemName: insight.r > 0 ? "arrow.up.right" : "arrow.down.right")
                                .font(.pulse(.caption))
                                .foregroundColor(insight.r > 0 ? Pulse.positive : Pulse.hydrationText)
                        }
                        .padding(.vertical, 2)

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
                    .buttonStyle(PulsePress())

                    if selectedInsight?.id == insight.id {
                        insightDetailExpanded(insight)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
            }
        }
    }

    private func barColor(_ r: Double) -> Color {
        let absR = abs(r)
        if absR >= 0.6 { return accentPurple }
        if absR >= 0.45 { return accentTeal }
        return Pulse.positive
    }

    // MARK: - Expanded Insight Detail

    private func insightDetailExpanded(_ insight: CorrelationEngine.Insight) -> some View {
        let pairs = days.compactMap { day -> (x: Double, y: Double, date: Date)? in
            guard let x = insight.metricA.keyPath(day),
                  let y = insight.metricB.keyPath(day) else { return nil }
            return (x, y, day.date)
        }

        return VStack(alignment: .leading, spacing: 10) {
            if pairs.count >= 3 {
                Chart(pairs, id: \.date) { point in
                    PointMark(
                        x: .value(insight.metricA.label, point.x),
                        y: .value(insight.metricB.label, point.y)
                    )
                    .foregroundStyle(barColor(insight.r).opacity(0.7))
                    .symbolSize(24)
                }
                .frame(height: 140)
                .chartXAxisLabel(insight.metricA.label + " (\(insight.metricA.unit))")
                .chartYAxisLabel(insight.metricB.label + " (\(insight.metricB.unit))")
                .chartXAxis {
                    AxisMarks(position: .bottom) { _ in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.3))
                        AxisValueLabel()
                            .font(.pulse(.caption))
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { _ in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.3))
                        AxisValueLabel()
                            .font(.pulse(.caption))
                    }
                }
            }

            Text(verbatim: plainFinding(insight.text))
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 16) {
                Label("\(insight.sampleSize) days", systemImage: "calendar")
                Label(strengthLabel(insight.r), systemImage: "gauge.with.dots.needle.33percent")
                Label(Tr.t(insight.r > 0 ? "Positive" : "Inverse"), systemImage: insight.r > 0 ? "arrow.up.right" : "arrow.down.right")
            }
            .font(.pulse(.caption))
            .foregroundColor(Pulse.textTertiary)

            Button {
                builderMetricA = insight.metricA.id
                builderMetricB = insight.metricB.id
                showBuilder = true
            } label: {
                Text("Explore this pair")
                    .font(.pulse(.caption))
                    .foregroundColor(accentPurple)
            }
        }
        .padding(12)
        .background(Pulse.surfaceElevatedFallback)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - What to try

    private var whatToTrySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "lightbulb.fill")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.nutrition)
                Text("WHAT TO TRY THIS WEEK")
                    .font(.pulse(size: 13, weight: .bold))
                    .foregroundColor(Pulse.textTertiary)
            }

            // Emin Dec 25: no repeated sentence; each tip once.
            let tips: [CorrelationAdvice.Advice] = {
                var seen = Set<String>(); var out: [CorrelationAdvice.Advice] = []
                for i in insights { let a = CorrelationAdvice.generate(for: i); if seen.insert(a.actionTip).inserted { out.append(a) }; if out.count == 3 { break } }
                return out
            }()
            ForEach(Array(tips.enumerated()), id: \.offset) { _, advice in
                HStack(alignment: .top, spacing: 10) {
                    Circle()
                        .fill(Pulse.positive)
                        .frame(width: 6, height: 6)
                        .padding(.top, 5)
                    Text(advice.actionTip)
                        .font(.pulse(.bodySm))
                        .foregroundColor(Pulse.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .payaCard(padding: 14)
    }

    // MARK: - Top Insights

    private var topInsightsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("KEY FINDINGS")
                .font(.pulse(size: 13, weight: .bold))
                .foregroundColor(Pulse.textTertiary)

            let actionable = generateActionableInsights()
            ForEach(Array(actionable.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: item.icon)
                        .font(.pulse(.caption))
                        .foregroundColor(item.color)
                        .frame(width: 24)
                        .padding(.top, 2)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.title)
                            .font(.pulse(size: 15, weight: .semibold))
                        Text(item.body)
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .payaCard(padding: 12)
            }
        }
    }

    private struct ActionableInsight {
        let icon: String
        let color: Color
        let title: String
        let body: String
    }

    private func generateActionableInsights() -> [ActionableInsight] {
        insights.prefix(6).map { insight in
            let advice = CorrelationAdvice.generate(for: insight)
            let absR = abs(insight.r)
            let icon: String
            let color: Color
            switch advice.category {
            case .sleep: icon = "moon.fill"; color = Pulse.ai
            case .training: icon = "figure.strengthtraining.traditional"; color = Pulse.positive
            case .nutrition: icon = "fork.knife"; color = Pulse.warning
            case .recovery: icon = "heart.fill"; color = Pulse.vitals
            case .environment: icon = "sun.max.fill"; color = Pulse.nutrition
            case .general: icon = absR >= 0.5 ? "exclamationmark.circle.fill" : "info.circle.fill"; color = accentTeal
            }
            return ActionableInsight(
                icon: icon,
                color: color,
                title: advice.headline,
                body: advice.actionTip + " " + NCopy.t("(\(insight.sampleSize) days · \(abs(insight.r) >= 0.7 ? "strong" : "clear") link)", "(\(insight.sampleSize) gün · \(abs(insight.r) >= 0.7 ? "güclü" : "aydın") əlaqə)")
            )
        }
    }

    // MARK: - Empty State

    private var emptyStateSection: some View {
        VStack(spacing: 14) {
            Image(systemName: "chart.dots.scatter")
                .font(.pulse(size: 40))
                .foregroundColor(.secondary.opacity(0.4))
            Text("No patterns found yet")
                .font(.pulse(.headline))
            Text(sampleDays < 8
                 ? Tr.t("Log training, nutrition, sleep, water, and check-ins across at least 8 days so the engine has enough overlapping data points to test every pair.")
                 : NCopy.t("\(sampleDays) days of data, and no clear link yet between what you do and how your body responds. Paya needs about 3 weeks of data to say something it can stand behind.", "\(sampleDays) günlük məlumat var, amma etdiklərinlə bədənin arasında hələ aydın əlaqə yoxdur. Paya-ya etibarlı nəticə üçün təxminən 3 həftəlik məlumat lazımdır."))
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }

    // MARK: - Delayed Effects (Lagged Correlations)
    //
    // "What I did today → what I measured tomorrow" — the cross-domain insight
    // no competitor surfaces. Grounded in Shivappa et al. 2014 (Dietary
    // Inflammatory Index, 65 studies) and St-Onge et al. 2016 (meal timing →
    // sleep architecture, AJCN).

    private var delayedEffectsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "clock.arrow.2.circlepath")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.warning)
                Text("DELAYED EFFECTS")
                    .font(.pulse(size: 13, weight: .bold))
                    .foregroundColor(Pulse.textTertiary)
            }

            Text("How today's choices affect tomorrow's biometrics.")
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)

            ForEach(laggedInsights.prefix(6)) { lagged in
                laggedInsightRow(lagged)
            }

            if laggedInsights.count > 6 {
                Text(verbatim: Tr.f("+%lld more delayed patterns", laggedInsights.count - 6))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
                    .padding(.top, 2)
            }
        }
        .payaCard(padding: 14)
    }

    private func laggedInsightRow(_ lagged: CorrelationEngine.LaggedInsight) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                // Cause → Effect arrow badge
                HStack(spacing: 4) {
                    Text(lagged.cause.label)
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textPrimary)
                    Image(systemName: "arrow.right")
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(Pulse.warning)
                    Text(lagged.effect.label)
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textPrimary)
                }

                Spacer()

                // Lag badge
                Text("+\(lagged.lagDays)d")
                    .font(.pulse(size: 13, weight: .bold, design: .rounded))
                    .foregroundColor(Pulse.warning)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Pulse.warning.opacity(0.12))
                    .clipShape(Capsule())

                // R-value
                Text(verbatim: abs(lagged.r) >= 0.7 ? NCopy.t("strong", "güclü") : NCopy.t("clear", "aydın"))
                    .font(.pulse(size: 13, weight: .bold, design: .monospaced))
                    .foregroundColor(barColor(lagged.r))
            }

            Text(verbatim: plainFinding(lagged.text))
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .background(Pulse.surfaceElevatedFallback)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    // MARK: - Builder

    private var builderSection: some View {
        Button {
            builderMetricA = CorrelationEngine.metrics[0].id
            builderMetricB = CorrelationEngine.metrics[1].id
            showBuilder = true
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(accentTeal.opacity(0.15))
                        .frame(width: 36, height: 36)
                    Image(systemName: "chart.xyaxis.line")
                        .font(.pulse(.bodySm))
                        .foregroundColor(accentTeal)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Build your own")
                        .font(.pulse(size: 15, weight: .semibold))
                        .foregroundColor(Pulse.textPrimary)
                    Text(verbatim: Tr.f("Pick any two of %lld metrics and see the scatter plot", CorrelationEngine.metrics.count))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }
            .payaCard(padding: 14)

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
        .buttonStyle(PulsePress())
    }

    // MARK: - Methodology

    private var methodologySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("HOW THIS WORKS")
                .font(.pulse(size: 13, weight: .bold))
                .foregroundColor(Pulse.textTertiary)

            VStack(alignment: .leading, spacing: 6) {
                methodologyRow("chart.bar.fill", Tr.t("Pearson correlation coefficient (r) measures linear association between -1 and +1"))
                methodologyRow("line.horizontal.3.decrease", Tr.t("Only pairs with |r| >= 0.35 shown — Cohen's moderate effect-size band (Cohen J., 1988)"))
                methodologyRow("calendar", Tr.t("Minimum 8 overlapping days required — below that, coefficients are too noisy"))
                methodologyRow("clock.arrow.2.circlepath", Tr.t("Delayed effects test today's behavior against tomorrow's biometrics — dietary inflammation takes 12–36 h to surface (Shivappa 2014)"))
                methodologyRow("exclamationmark.triangle.fill", Tr.t("Correlation ≠ causation — two things moving together doesn't prove one causes the other"))
            }
        }
        .padding(14)
        .background(Pulse.surfaceElevatedFallback.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: PayaRadius.card))
    }

    private func methodologyRow(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
                .frame(width: 14)
                .padding(.top, 2)
            Text(text)
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func strengthLabel(_ r: Double) -> String {
        switch abs(r) {
        case 0.5...: return Tr.t("Strong")
        case 0.35..<0.5: return Tr.t("Moderate")
        default: return Tr.t("Weak")
        }
    }
}


/// Removes "(r=0.62, 14 days)" style statistics from a finding; they live under "How it works".
func plainFinding(_ text: String) -> String {
    text.replacingOccurrences(of: #"\s*\([^)]*\br\s?=[^)]*\)"#, with: "", options: .regularExpression)
}

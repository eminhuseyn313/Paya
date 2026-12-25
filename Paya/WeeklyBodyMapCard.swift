import SwiftUI
import SwiftData

// MARK: - Weekly Body Map
//
// The per-session Muscle Map (BodyHeatmapCard) shows one workout's effort.
// This is the same body silhouette driven by a different, complementary
// signal: VolumeLandmarkEngine's weekly hard-sets-per-muscle against
// published MEV/MAV/MRV landmarks — so instead of "how hard did I push
// today," this answers "what's been neglected or overdone across the whole
// week," the two questions a real training log should answer together.
// Also overlays the most recent Mobility Check-In and today's logged joint
// pain as small warning dots — genuinely correlating three systems that
// existed separately (volume tracking, mobility screening, symptom
// logging) onto one picture instead of three disconnected screens.

struct WeeklyBodyMapCard: View {
    var sessions: [TrainingSession]

    @Environment(\.modelContext) private var modelContext
    @State private var latestMobility: MobilityCheckIn? = nil
    @State private var todaysPain: Int? = nil

    private var volumes: [VolumeLandmarkEngine.MuscleVolume] {
        VolumeLandmarkEngine.weeklyVolume(sessions: sessions)
    }

    private var regionColors: [BodyRegion: Color] {
        var result: [BodyRegion: Color] = [:]
        for mv in volumes {
            for region in MuscleActivationEngine.regions(for: mv.muscleGroup) {
                result[region] = Color(hex: mv.zone.colorHex)
            }
        }
        return result
    }

    /// 0...1 per muscle group for MuscleMapPro: sets against the top of the growth range.
    private var proIntensity: [String: Double] {
        var out: [String: Double] = [:]
        for mv in volumes {
            out[mv.muscleGroup] = min(1, max(0.15, Double(mv.sets) / Double(max(1, mv.landmark.mavHigh))))
        }
        return out
    }

    private var proLastTrained: [String: Date] {
        var out: [String: Date] = [:]
        let weekAgo = Calendar.current.date(byAdding: .day, value: -7, to: .now) ?? .now
        for session in sessions where session.isCompleted && session.date >= weekAgo {
            let worked = Set(MuscleWork.sets(for: session).keys)
            for mv in volumes {
                let regions = Set(MuscleActivationEngine.regions(for: mv.muscleGroup))
                if !regions.isDisjoint(with: worked) {
                    if let d = out[mv.muscleGroup] { out[mv.muscleGroup] = max(d, session.date) }
                    else { out[mv.muscleGroup] = session.date }
                }
            }
        }
        return out
    }

    /// Regions to flag with a warning dot — a mobility score of 1 (tight)
    /// on shoulders/hips, or logged joint pain today. Deliberately narrow:
    /// this is a nudge to look closer, not a diagnosis.
    private var flaggedRegions: Set<BodyRegion> {
        var flagged: Set<BodyRegion> = []
        if let mobility = latestMobility {
            if mobility.shoulderScore == 1 { flagged.formUnion([.frontDelts, .rearDelts]) }
            if mobility.hipScore == 1 { flagged.formUnion([.glutes, .hamstrings]) }
        }
        if let pain = todaysPain, pain >= 6 {
            flagged.formUnion([.frontDelts, .rearDelts])
        }
        return flagged
    }

    var body: some View {
        if !volumes.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "figure.strengthtraining.traditional")
                        .foregroundColor(Pulse.hydration)
                    Text(Tr.t("Weekly Body Map"))
                        .font(.pulse(size: 15, weight: .semibold))
                        .foregroundColor(Pulse.textPrimary)
                    CardInfoButton(
                        title: "Weekly Body Map",
                        explanation: "Sets from the last 7 days: 1 for a movement's main muscles, half for helpers. Darker violet means more sets compared with a typical weekly range (Renaissance Periodization). Tap a muscle or a chip for details. Warning dots mark areas flagged by your mobility check-in or joint pain log, not a diagnosis."
                    )
                    Spacer()
                }

                MuscleMapPro(
                    intensity: proIntensity,
                    mode: .week,
                    sets: Dictionary(volumes.map { ($0.muscleGroup, $0.sets) }, uniquingKeysWith: { a, b in a + b }),
                    lastTrained: proLastTrained,
                    figureOverlay: { isFront in AnyView(warningOverlay(isFront: isFront)) }
                )

                if !flaggedRegions.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.warning)
                        Text(Tr.t("Flagged by your mobility check-in or today's joint pain log — worth an easier day for that area."))
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .payaCard(padding: 14)
            .onAppear { load() }
        }
    }

    @ViewBuilder
    private func warningOverlay(isFront: Bool) -> some View {
        // The map shows the person's own picture when they have one (564 x 1008 space), else the artwork (160 x 340).
        let own = BodyArt.ownAvailable
        let positions: [(BodyRegion, CGPoint)] = own
            ? (isFront
                ? [(.frontDelts, CGPoint(x: 160, y: 262)), (.frontDelts, CGPoint(x: 404, y: 262))]
                : [(.rearDelts, CGPoint(x: 168, y: 262)), (.rearDelts, CGPoint(x: 396, y: 262)),
                   (.glutes, CGPoint(x: 282, y: 505)), (.hamstrings, CGPoint(x: 240, y: 630)), (.hamstrings, CGPoint(x: 324, y: 630))])
            : (isFront
                ? [(.frontDelts, CGPoint(x: 48, y: 56)), (.frontDelts, CGPoint(x: 112, y: 56))]
                : [(.rearDelts, CGPoint(x: 48, y: 56)), (.rearDelts, CGPoint(x: 112, y: 56)),
                   (.glutes, CGPoint(x: 80, y: 148)), (.hamstrings, CGPoint(x: 62, y: 190)), (.hamstrings, CGPoint(x: 98, y: 190))])

        GeometryReader { geo in
            let sx = geo.size.width / (own ? BodyArt.ownSize.width : 160)
            let sy = geo.size.height / (own ? BodyArt.ownSize.height : 340)
            ForEach(Array(positions.enumerated()), id: \.offset) { _, pair in
                // Dec 25: on the own picture the dot follows the muscle onto this person (same fit as the shapes).
                let spot = own ? BodyFit.shared.map(pair.1, region: pair.0, front: isFront) : pair.1
                if flaggedRegions.contains(pair.0) {
                    Circle()
                        .fill(Pulse.warning)
                        .frame(width: 8, height: 8)
                        .overlay(Circle().stroke(.white, lineWidth: 1))
                        .position(x: spot.x * sx, y: spot.y * sy)
                }
            }
        }
    }

    private func legendDot(_ hex: String, _ label: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(Color(hex: hex)).frame(width: 6, height: 6)
            Text(Tr.t(label)).font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
        }
    }

    private func load() {
        latestMobility = MobilityStore.recent(daysBack: 3, context: modelContext).last
        let pid = ActiveProfile.id
        let startOfDay = Calendar.current.startOfDay(for: .now)
        let predicate = #Predicate<HealthLog> { $0.date >= startOfDay && $0.profileId == pid }
        let descriptor = FetchDescriptor<HealthLog>(predicate: predicate)
        let logs = (try? modelContext.fetch(descriptor)) ?? []
        todaysPain = logs.first?.jointPainLevel
    }
}

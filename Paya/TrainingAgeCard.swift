import SwiftUI
import SwiftData
import HealthKit

// MARK: - Backlog wave 3 · 3B: training age as a timeline
//
// "Training age" = how long you've really trained, counted in consistent weeks (weeks with
// at least one gym workout), not calendar time since your first session. A line from
// Start to 2 years with milestones at 3, 6, 12 and 24 months, your picture at today's
// spot, and one line on what strength gain is normal at this age.

struct TrainingAge {
    let weeks: Int
    var months: Int { Int((Double(weeks) / 4.345).rounded(.down)) }

    static func from(_ sessions: [TrainingSession]) -> TrainingAge {
        let weeks = Set(sessions.filter { GymWeek.isGym($0) }.map { GymWeek.start(of: $0.date) })
        return TrainingAge(weeks: weeks.count)
    }

    /// Dec 25 (QA, "Məşq yaşın 4 ay okdu?"): the old number only counted weeks logged in Paya, and Apple Health
    /// workouts are imported for the last 14 days only, so a year of lifting before Paya counted as nothing.
    /// Now the best evidence wins:
    ///   1. training weeks = Paya gym weeks ∪ Apple Health strength-workout weeks (last 3 years, no double count)
    ///   2. the onboarding answer as a floor: "1–3 years" = at least 12 months, "3+ years" = at least 36 months
    ///   3. "I started lifting" date the person sets on the card (calendar time since then)
    /// Long breaks stay out of (1) because only weeks with a workout count.
    static func best(sessions: [TrainingSession], healthWeeks: Set<Date>, stated: ExperienceLevel?, startedOn: Date?) -> Evidence {
        let paya = Set(sessions.filter { GymWeek.isGym($0) }.map { GymWeek.start(of: $0.date) })
        let logged = paya.union(healthWeeks).count
        let statedWeeks: Int = {
            switch stated {
            case .intermediate: return 52
            case .advanced: return 156
            default: return 0
            }
        }()
        let sinceWeeks = startedOn.map { max(0, Int(Date().timeIntervalSince($0) / (7 * 86_400))) } ?? 0
        return Evidence(payaWeeks: paya.count, healthOnlyWeeks: healthWeeks.subtracting(paya).count,
                        loggedWeeks: logged, statedWeeks: statedWeeks, startedWeeks: sinceWeeks,
                        age: TrainingAge(weeks: max(logged, statedWeeks, sinceWeeks)))
    }

    struct Evidence {
        let payaWeeks: Int, healthOnlyWeeks: Int, loggedWeeks: Int, statedWeeks: Int, startedWeeks: Int
        let age: TrainingAge
    }

    /// Start of each week (Monday) with a strength workout in Apple Health from another app or the Watch, last 3 years.
    @MainActor static func healthStrengthWeeks() async -> Set<Date> {
        let all = await HealthKitManager.shared.fetchRecentExternalWorkouts(daysBack: 3 * 365)
        let strength: Set<HKWorkoutActivityType> = [.traditionalStrengthTraining, .functionalStrengthTraining]
        return Set(all.filter { strength.contains($0.workoutActivityType) }.map { GymWeek.start(of: $0.startDate) })
    }

    /// The date the person set with "I started lifting" (per profile), or nil.
    static var startedOn: Date? {
        get { UserDefaults.standard.object(forKey: "paya_lifting_since_\(ActiveProfile.id?.uuidString ?? "main")") as? Date }
        set {
            let k = "paya_lifting_since_\(ActiveProfile.id?.uuidString ?? "main")"
            if let newValue { UserDefaults.standard.set(newValue, forKey: k) } else { UserDefaults.standard.removeObject(forKey: k) }
        }
    }

    /// Usual monthly strength gain for a lifter at this training age (rule of thumb).
    var expectedGain: String {
        // Decimal comma and % position follow the app language (Turkish writes %3).
        switch months {
        case ..<6: return DeepL10n.t("+3–5%", az: "+3–5%", tr: "+%3–5", ru: "+3–5%")
        case ..<12: return DeepL10n.t("+2–3%", az: "+2–3%", tr: "+%2–3", ru: "+2–3%")
        case ..<24: return DeepL10n.t("+1–2%", az: "+1–2%", tr: "+%1–2", ru: "+1–2%")
        default: return DeepL10n.t("+0.5–1%", az: "+0,5–1%", tr: "+%0,5–1", ru: "+0,5–1%")
        }
    }

    var level: String {
        switch months {
        case ..<6: return W3.t("New")
        case ..<24: return W3.t("Intermediate")
        default: return W3.t("Experienced")
        }
    }
}

struct TrainingAgeCard: View {
    let sessions: [TrainingSession]
    var onOpen: (() -> Void)? = nil
    @Environment(\.modelContext) private var modelContext
    @State private var picture: UIImage?
    @State private var healthWeeks: Set<Date> = []          // Dec 25 (QA): Apple Health strength weeks before Paya
    @State private var startedOn: Date? = TrainingAge.startedOn
    @State private var showSources = false

    private struct Milestone: Identifiable { let months: Int; let key: String; var id: Int { months } }
    private let milestones = [Milestone(months: 0, key: "Start"), Milestone(months: 3, key: "3 mo"), Milestone(months: 6, key: "6 mo"),
                              Milestone(months: 12, key: "1 yr"), Milestone(months: 24, key: "2 yr")]

    /// 0, 3, 6, 12, 24 months sit at 0, ¼, ½, ¾ and the end; in between is linear.
    static func place(_ m: Double) -> Double {
        let stops: [(Double, Double)] = [(0, 0), (3, 0.25), (6, 0.5), (12, 0.75), (24, 1)]
        if m >= 24 { return 1 }
        for i in 1..<stops.count where m <= stops[i].0 {
            let a = stops[i - 1], b = stops[i]
            return a.1 + (m - a.0) / (b.0 - a.0) * (b.1 - a.1)
        }
        return 1
    }

    private var evidence: TrainingAge.Evidence {
        TrainingAge.best(sessions: sessions, healthWeeks: healthWeeks,
                         stated: ProfileStore.current(context: modelContext)?.experienceLevel, startedOn: startedOn)
    }

    var body: some View {
        let ev = evidence
        let age = ev.age
        let pos = Self.place(Double(age.months))   // Dec 25: milestones evenly spaced, so labels never overlap
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(W3.t("Training age").uppercased())
                    .font(.pulse(size: 13, weight: .semibold))
                    .foregroundColor(Pulse.textSecondary)
                Spacer()
                Text(verbatim: W3.f("%lld mo", age.months))
                    .font(.pulse(size: 22, weight: .bold))
                    .monospacedDigit()
                    .foregroundColor(Pulse.textPrimary)
            }
            GeometryReader { g in
                let w = g.size.width
                ZStack(alignment: .topLeading) {
                    Capsule().fill(Pulse.textTertiary.opacity(0.25)).frame(height: 6).offset(y: 34)
                    Capsule().fill(Pulse.positive).frame(width: max(6, w * pos), height: 6).offset(y: 34)
                    ForEach(milestones) { m in
                        let x = w * Self.place(Double(m.months))
                        VStack(spacing: 6) {
                            Circle()
                                .fill(age.months >= m.months ? Pulse.positive : Pulse.textTertiary.opacity(0.4))
                                .frame(width: 16, height: 16)
                            Text(verbatim: W3.t(m.key))
                                .font(.pulse(size: 13))
                                .foregroundColor(Pulse.textSecondary)
                                .fixedSize()
                        }
                        .frame(width: 60)
                        .offset(x: min(max(x - 30, -8), w - 52), y: 29)
                    }
                    face
                        .offset(x: min(max(0, w * pos - 14), w - 28), y: 0)
                }
            }
            .frame(height: 76)
            .padding(.horizontal, 8)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: W3.f("%lld mo", age.months) + ", " + age.level))

            HStack(spacing: 10) {
                Text(verbatim: age.expectedGain)
                    .font(.pulse(size: 17, weight: .bold))
                    .foregroundColor(Pulse.positive)
                Text(W3.t("strength gain a month is normal at this age"))
                    .font(.pulse(size: 13))
                    .foregroundColor(Pulse.textSecondary)
                    .lineLimit(2)
            }
        }
        .pulseSurface(radius: 24, padding: 16)
        .contentShape(Rectangle())
        // Dec 30 (Emin's pick 9 A): tap opens the Məşq yaşı screen (pushed by the İrəliləyiş stack, because a
        // destination inside its lazy list would be ignored); that screen's "Necə hesablanır ›" opens the sources sheet.
        .onTapGesture { if let onOpen { onOpen() } else { showSources = true } }
        .accessibilityAddTraits(.isButton)
        .sheet(isPresented: $showSources) { TrainingAgeSourcesSheet(evidence: ev, startedOn: $startedOn) }
        .onAppear { startedOn = TrainingAge.startedOn }   // a date set on the Məşq yaşı screen
        .task { picture = myCrewPicture(modelContext).flatMap { CrewPhotoStore.portrait($0) } ?? myCrewPicture(modelContext) }   // latest front progress photo, else the own body picture (when shown in Gym Duo)
        .task { healthWeeks = await TrainingAge.healthStrengthWeeks() }
    }

    private var face: some View {
        Group {
            if let img = picture {
                CrewFill(image: img)   // face crop, not the torso
                    .frame(width: 28, height: 28)
                    .clipShape(Circle())
            } else {
                Image(systemName: "person.crop.circle.fill")
                    .font(.pulse(size: 26, weight: .regular))
                    .foregroundColor(Pulse.energy)
            }
        }
        .overlay(Circle().stroke(Pulse.positive, lineWidth: 2))
        .frame(width: 28, height: 28)
    }
}

// MARK: - Dec 25 (QA): where the training age comes from

/// One small sheet: the three sources and the biggest one used, plus "I started lifting" for time before any log.
struct TrainingAgeSourcesSheet: View {
    let evidence: TrainingAge.Evidence
    @Binding var startedOn: Date?
    @Environment(\.dismiss) private var dismiss
    @State private var useDate = false
    @State private var date = Calendar.current.date(byAdding: .year, value: -1, to: .now) ?? .now

    private func months(_ weeks: Int) -> String { W3.f("%lld mo", Int((Double(weeks) / 4.345).rounded(.down))) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    row(NCopy.t("Logged in Paya", "Paya-da qeyd"), months(evidence.payaWeeks))
                    row(NCopy.t("Apple Health strength", "Apple Health güc məşqi"), "+" + months(evidence.healthOnlyWeeks))
                    row(NCopy.t("Your onboarding answer", "İlk sorğudakı cavabın"), months(evidence.statedWeeks))
                } footer: {
                    Text(NCopy.t("Only weeks with a workout count. The biggest number is used.",
                                 "Yalnız məşq olan həftələr sayılır. Ən böyük rəqəm götürülür."))
                }
                Section {
                    Toggle(NCopy.t("I started lifting", "Məşqə başladığım tarix"), isOn: $useDate)
                    if useDate {
                        DatePicker(NCopy.t("Date", "Tarix"), selection: $date, in: ...Date(), displayedComponents: .date)
                    }
                }
            }
            .navigationTitle(W3.t("Training age"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Save")) {
                        startedOn = useDate ? date : nil
                        TrainingAge.startedOn = startedOn
                        dismiss()
                    }.fontWeight(.semibold)
                }
            }
            .onAppear {
                if let s = startedOn { useDate = true; date = s }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(verbatim: value).monospacedDigit().foregroundColor(Pulse.textSecondary)
        }
    }
}

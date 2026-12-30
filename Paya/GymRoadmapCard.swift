import SwiftUI
import SwiftData

// MARK: - Gym roadmap card
//
// "Where you are", wins, 3 priorities for the next 2 weeks, a 4 to 12 week roadmap with
// milestones, and one "Today in the gym" note tied to today's recovery (wristband signals
// included). v1 is ADVICE ONLY: nothing changes in the program by itself; each priority says
// exactly what to change (add a set, swap an exercise, change the rep range, rest).
//
// The rule-based roadmap (GymRoadmapTemplates) is always computed on the phone, so the card
// works with AI off, offline or out of allowance. AI runs once a week on its own only for Pro
// people who allowed AI in the explainer (and have the consultant on). Refresh goes through
// the shared send sheet (AISendSheet) and AIQuota.

enum GymRoadmapStore {
    private struct Stored: Codable { var stamp: String; var message: GymRoadmapMessage }
    private static var pid: String { ActiveProfile.id?.uuidString ?? "none" }
    private static var key: String { "gymRoadmap_\(pid)" }

    /// Week + app build, so old wording is dropped after an update.
    private static var stamp: String {
        DailyCoachStore.weekStamp() + "|" + ((Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String) ?? "")
    }

    /// This week's AI roadmap, if any.
    static func load() -> GymRoadmapMessage? {
        guard let s = UserDefaults.standard.string(forKey: key), let data = s.data(using: .utf8),
              let st = try? JSONDecoder().decode(Stored.self, from: data), st.stamp == Self.stamp else { return nil }
        return st.message
    }
    static func save(_ m: GymRoadmapMessage) {
        guard let data = try? JSONEncoder().encode(Stored(stamp: Self.stamp, message: m)),
              let s = String(data: data, encoding: .utf8) else { return }
        UserDefaults.standard.set(s, forKey: key)
    }
    static var autoTriedThisWeek: Bool { UserDefaults.standard.string(forKey: "gymRoadmapTried_\(pid)") == DailyCoachStore.weekStamp() }
    static func markAutoTried() { UserDefaults.standard.set(DailyCoachStore.weekStamp(), forKey: "gymRoadmapTried_\(pid)") }
}

@MainActor
enum GymRoadmapService {
    static func buildSummary(context: ModelContext, appState: AppState) async -> RoadmapSummary {
        let (band, wearable) = await DailyCoachService.localSignals(context: context)
        let raw = RoadmapGather.raw(
            context: context,
            profile: ProfileStore.current(context: context),
            goal: appState.profile.goal,
            wearable: wearable,
            recoveryBand: band)
        return RoadmapSummary.build(from: raw)
    }
}

struct GymRoadmapCard: View {
    /// true inside GymRoadmapSheet (the sheet gives the title and background); false as a card in a list.
    var inSheet: Bool = false

    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var model = DailyConsultant.shared
    @State private var message: GymRoadmapMessage?
    @State private var rules: GymRoadmapMessage?
    @State private var numbers: RoadmapSummary?
    @State private var loading = false
    @State private var failure: AIFailure?
    @State private var showPhases = false
    @State private var selectedPhase: Int?
    @State private var showWhere = false
    @State private var openPriority: Int?
    @State private var showSend = false
    @State private var showShares = false
    @State private var showExplainer = false
    @State private var appliedNote: String? = nil
    @State private var appliedKey: String? = UserDefaults.standard.string(forKey: GymRoadmapCard.appliedKeyStore)
    @State private var undoAvailable: Bool = RoadmapApply.hasUndo

    /// Which priority the last "Apply to my plan" changed (RoadmapApply keeps only one undo step).
    static let appliedKeyStore = "roadmap_apply_key_v1"

    /// Week of the roadmap, counted from the day it started (saved per profile). When the last phase
    /// is over, a new round starts at week 1.
    private var currentWeek: Int { RoadmapStart.week(lastWeek: message?.phases.last?.toWeek ?? 12) }

    private var aiOn: Bool { model.roadmapOn && model.aiActive(consent: appState.hasConsentedToExternalAI) }

    var body: some View {
        Group {
            if inSheet {
                content
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    Label("Gym roadmap", systemImage: "map")
                        .font(.pulse(size: 13, weight: .semibold))
                        .foregroundColor(Pulse.aiText)
                        .textCase(.uppercase)
                    content
                }
                .pulseCard(tint: Pulse.ai, radius: 24, padding: 16)
            }
        }
        .accessibilityElement(children: .contain)
        .aiQuotaPaywall()
        .aiSendSheet(
            isPresented: $showSend,
            detail: Tr.t("Only rounded training totals are sent: gym days, sets per muscle, estimated best lifts of standard exercises, deload status, recovery level. No names, dates or notes.")
        ) { Task { await fetchAI() } }
        .sheet(isPresented: $showShares) { DailyCoachSharesSheet() }
        .sheet(isPresented: $showExplainer) { DailyConsultantExplainerSheet() }
        .task { await load() }
    }

    @ViewBuilder private var content: some View {
        if let m = message {
            VStack(alignment: .leading, spacing: 12) {
                road(m)
                numberTiles(m)
                priorities(m)
                todayBox
                aiFooter
            }
        } else {
            HStack(spacing: 10) {
                ProgressView()
                Text("Reading your training…").font(.pulse(.bodySm)).foregroundColor(Pulse.textSecondary)
            }
            .frame(minHeight: 44)
        }
    }

    // MARK: Road (phases as dots; tap a dot for its milestone; "Your roadmap" lists all)

    private var currentPhase: Int {
        guard let m = message else { return 0 }
        return m.phases.firstIndex { $0.fromWeek <= currentWeek && currentWeek <= $0.toWeek } ?? 0
    }

    private func road(_ m: GymRoadmapMessage) -> some View {
        let phases = m.phases
        let shown = min(selectedPhase ?? currentPhase, max(0, phases.count - 1))
        return VStack(alignment: .leading, spacing: 10) {
            if !phases.isEmpty {
                GeometryReader { geo in
                    let rect = CGRect(x: 0, y: 10, width: geo.size.width, height: 50)
                    let cur = RoadGeo.t(currentPhase, of: phases.count)
                    ZStack(alignment: .topLeading) {
                        RoadPath(rect: rect)
                            .stroke(HS.chip, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        RoadPath(rect: rect)
                            .trim(from: 0, to: cur)
                            .stroke(HS.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        ForEach(phases.indices, id: \.self) { i in
                            let pt = RoadGeo.point(RoadGeo.t(i, of: phases.count), in: rect)
                            roadDot(i, phase: phases[i], selected: i == shown)
                                .position(pt)
                            Text(verbatim: shortWeeks(phases[i]))
                                .font(.pulse(size: 13, weight: i == shown ? .bold : .semibold))
                                .foregroundColor(i == shown ? Pulse.textPrimary : HS.tx3)
                                .monospacedDigit()
                                .position(x: pt.x, y: rect.maxY + 16)
                                .accessibilityHidden(true)
                        }
                    }
                }
                .frame(height: 86)

                HStack {
                    Text(verbatim: String(format: DeepL10n.t("You are here · week %lld", az: "Sən buradasan · həftə %lld", tr: "Buradasın · hafta %lld", ru: "Ты здесь · неделя %lld"), currentWeek))
                        .font(.pulse(size: 13, weight: .semibold)).foregroundColor(HS.accent)
                    Spacer(minLength: 8)
                    if let last = phases.last {
                        Text(verbatim: weeksLabel(last)).font(.pulse(size: 13)).foregroundColor(HS.tx2)
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: weeksLabel(phases[shown]))
                        .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.aiText)
                    Text(verbatim: phases[shown].milestone)
                        .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(HS.card))
                .accessibilityElement(children: .combine)
            }
            phasesGroup(m)
        }
    }

    private func roadDot(_ i: Int, phase: GymRoadmapPhase, selected: Bool) -> some View {
        let isNow = i == currentPhase
        let size: CGFloat = isNow ? 18 : 11
        return Button {
            withAnimation(reduceMotion ? nil : Pulse.Motion.standard) { selectedPhase = i }
            Haptics.select()
        } label: {
            ZStack {
                if selected {
                    Circle().stroke(HS.accent, lineWidth: 2).frame(width: size + 10, height: size + 10)
                }
                Circle().fill(isNow ? HS.accent : Pulse.textPrimary).frame(width: size, height: size)
            }
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(weeksLabel(phase) + ". " + phase.milestone)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// The old expandable "Your roadmap": every phase with its milestone.
    private func phasesGroup(_ m: GymRoadmapMessage) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation(reduceMotion ? nil : Pulse.Motion.standard) { showPhases.toggle() }
                Haptics.select()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "flag.checkered").font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.aiText)
                    Text("Your roadmap").font(.pulse(size: 13, weight: .semibold)).foregroundColor(HS.tx2)
                    Spacer()
                    Image(systemName: "chevron.down").font(.pulse(size: 12, weight: .bold)).foregroundColor(HS.tx3)
                        .rotationEffect(.degrees(showPhases ? 180 : 0))
                }
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(showPhases ? Tr.t("Expanded") : Tr.t("Collapsed"))
            if showPhases {
                ForEach(Array(m.phases.enumerated()), id: \.offset) { _, ph in
                    HStack(alignment: .top, spacing: 10) {
                        Text(verbatim: weeksLabel(ph))
                            .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.aiText)
                            .frame(width: 84, alignment: .leading)
                        Text(verbatim: ph.milestone).font(.pulse(.bodySm)).foregroundColor(Pulse.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    // MARK: Three numbers (same numbers as the "Where you are" sentence and the wins)

    @ViewBuilder private func numberTiles(_ m: GymRoadmapMessage) -> some View {
        if let s = numbers, s.isEmpty {
            HStack(spacing: 12) {
                Image(systemName: "figure.strengthtraining.traditional")
                    .font(.pulse(size: 16, weight: .semibold)).foregroundColor(HS.accent)
                    .frame(width: 38, height: 38)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(HS.chip))
                Text(verbatim: DeepL10n.t("Log a few sessions to start", az: "Bir neçə məşq qeyd et, başlayaq", tr: "Birkaç antrenman kaydet, başlayalım", ru: "Запиши пару тренировок, и начнём"))
                    .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(HS.card))
            .accessibilityElement(children: .combine)
            .accessibilityHint(m.whereYouAre)
        } else if let s = numbers {
            let avg = s.avgGymDays4 ?? Double(s.gymDaysLast7)
            let up = s.lifts.filter { ($0.changePct ?? 0) > 0 }.count
            let prs = s.lifts.reduce(0) { $0 + $1.prs }
            VStack(alignment: .leading, spacing: 8) {
                Button {
                    withAnimation(reduceMotion ? nil : Pulse.Motion.standard) { showWhere.toggle() }
                    Haptics.select()
                } label: {
                    HStack(spacing: 10) {
                        tile(HS.num(avg, digits: 1),
                             DeepL10n.t("days / week", az: "gün / həftə", tr: "gün / hafta", ru: "дн. / нед."),
                             DeepL10n.t("last 4 weeks", az: "son 4 həftə", tr: "son 4 hafta", ru: "за 4 нед."))
                        tile("\(up)/\(s.lifts.count)",
                             NCopy.t("main lifts getting heavier", "əsas hərəkətdə çəki artıb"),
                             DeepL10n.t("last 4 weeks", az: "son 4 həftə", tr: "son 4 hafta", ru: "за 4 нед."))
                        tile(HS.num(prs),
                             DeepL10n.t("records", az: "rekord", tr: "rekor", ru: "рекордов"),
                             DeepL10n.t("last 8 weeks", az: "son 8 həftə", tr: "son 8 hafta", ru: "за 8 нед."))
                    }
                }
                .buttonStyle(PulsePress())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(m.whereYouAre)
                .accessibilityValue(showWhere ? Tr.t("Expanded") : Tr.t("Collapsed"))
                if showWhere {
                    Text(verbatim: m.whereYouAre).font(.pulse(.bodySm)).foregroundColor(Pulse.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 4)
                }
                ForEach(m.wins, id: \.self) { w in
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "checkmark.circle.fill").foregroundColor(HS.good).font(.pulse(size: 13, weight: .semibold))
                        Text(verbatim: w).font(.pulse(size: 13)).foregroundColor(HS.tx2)
                            .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 4)
                }
            }
        } else {
            // Numbers not read yet: the sentence as before.
            Text(verbatim: m.whereYouAre).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func tile(_ value: String, _ word: String, _ sub: String) -> some View {
        VStack(spacing: 3) {
            Text(verbatim: value)
                .font(.pulse(size: 26, weight: .heavy, design: .rounded)).foregroundColor(Pulse.textPrimary)
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            Text(verbatim: word).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                .lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.85)
            Text(verbatim: sub).font(.pulse(size: 13)).foregroundColor(HS.tx2)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 6).padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 92)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(HS.card))
    }

    // MARK: Priorities as a checklist (tap a row for its sentence; one open at a time)

    /// A "lighter week" priority never sits next to a "train as planned" verdict.
    private func visiblePriorities(_ m: GymRoadmapMessage) -> [GymRoadmapPriority] {
        let t = appState.todayState
        let upbeat = t.call == .push || t.call == .asPlanned
        return m.priorities.filter { !($0.kind == "rest" && upbeat && !t.deloadDue && !t.deloadActive) }
    }

    private static func key(_ p: GymRoadmapPriority) -> String { p.kind + "|" + (p.target ?? "") }

    private func isApplied(_ p: GymRoadmapPriority) -> Bool {
        // Dec 30: each suggestion has its own applied state, so applying a second one keeps the first.
        undoAvailable && RoadmapApply.canApply(p) && RoadmapApply.isApplied(p)
    }

    private func priorities(_ m: GymRoadmapMessage) -> some View {
        let list = visiblePriorities(m)
        let orphanUndo = undoAvailable && !list.contains { isApplied($0) }
        return VStack(alignment: .leading, spacing: 6) {
            HSLabel(DeepL10n.t("Next 2 weeks", az: "Növbəti 2 həftə", tr: "Önümüzdeki 2 hafta", ru: "Ближайшие 2 недели"))
            VStack(spacing: 0) {
                ForEach(Array(list.enumerated()), id: \.offset) { i, p in
                    if i > 0 { HSDivider() }
                    priorityRow(p, index: i)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(HS.card))
            if orphanUndo {
                Button { undoLast() } label: {
                    Label(DeepL10n.t("Undo last change", az: "Son dəyişikliyi geri al", tr: "Son değişikliği geri al", ru: "Отменить последнее изменение"),
                          systemImage: "arrow.uturn.backward")
                        .font(.pulse(size: 13, weight: .semibold)).foregroundColor(HS.accent)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .padding(.leading, 4)
            }
            if let n = appliedNote {
                Text(verbatim: n).font(.pulse(size: 13)).foregroundColor(HS.tx2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 4)
            }
        }
    }

    private func priorityRow(_ p: GymRoadmapPriority, index i: Int) -> some View {
        let applied = isApplied(p)
        let canApply = RoadmapApply.canApply(p)
        let open = openPriority == i
        let number = numberLine(p)
        let appliedWord = DeepL10n.t("Applied", az: "Tətbiq olunub", tr: "Uygulandı", ru: "Применено")
        let sub: String? = applied ? (number.map { appliedWord + " · " + $0 } ?? appliedWord) : number
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Button {
                    withAnimation(reduceMotion ? nil : Pulse.Motion.standard) { openPriority = open ? nil : i }
                    Haptics.select()
                } label: {
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(applied ? HS.good : HS.chip)
                            Image(systemName: applied ? "checkmark" : icon(p.kind))
                                .font(.pulse(size: 16, weight: applied ? .bold : .semibold))
                                .foregroundColor(applied ? Pulse.onFill : HS.accent)
                        }
                        .frame(width: 38, height: 38)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: p.title)
                                .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                                .lineLimit(2).minimumScaleFactor(0.85).multilineTextAlignment(.leading)
                            if let sub, !sub.isEmpty {
                                Text(verbatim: sub).font(.pulse(size: 13)).foregroundColor(applied ? HS.good : HS.tx2)
                                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.75)
                            }
                        }
                        Spacer(minLength: 4)
                        if !canApply {
                            Image(systemName: "chevron.down").font(.pulse(size: 12, weight: .bold)).foregroundColor(HS.tx3)
                                .rotationEffect(.degrees(open ? 180 : 0))
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(open ? Tr.t("Expanded") : Tr.t("Collapsed"))
                if applied {
                    pill(Tr.t("Undo"), filled: false) { undoOne(p) }
                        .accessibilityLabel(Tr.t("Undo"))
                } else if canApply {
                    pill(DeepL10n.t("Apply", az: "Tətbiq et", tr: "Uygula", ru: "Применить"), filled: true) { apply(p) }
                        .accessibilityLabel(Tr.t("Apply to my plan"))
                }
            }
            .frame(minHeight: 60)
            if open {
                Text(verbatim: p.detail).font(.pulse(.bodySm)).foregroundColor(Pulse.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 50).padding(.bottom, 10)
            }
        }
    }

    private func pill(_ title: String, filled: Bool, action: @escaping () -> Void) -> some View {
        Button { action() } label: {
            Text(verbatim: title)
                .font(.pulse(size: 13, weight: .bold))
                .foregroundColor(filled ? Color(hex: "1A0E08") : HS.accent)
                .lineLimit(1)
                .padding(.horizontal, 12).frame(height: 30)
                .background(Capsule().fill(filled ? HS.accent : HS.chip))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func apply(_ p: GymRoadmapPriority) {
        if let r = RoadmapApply.apply(p, context: modelContext) {
            UserDefaults.standard.set(Self.key(p), forKey: Self.appliedKeyStore)
            appliedKey = Self.key(p)
            appliedNote = Tr.f("Applied to: %@", r.summary); Haptics.light()
        } else { appliedNote = Tr.t("Nothing to change in your plan") }
        undoAvailable = RoadmapApply.hasUndo
    }

    private func undoOne(_ p: GymRoadmapPriority) {
        RoadmapApply.undo(p, context: modelContext)
        undoAvailable = RoadmapApply.hasUndo
        appliedNote = Tr.t("Undone")
        Haptics.select()
    }

    private func undoLast() {
        RoadmapApply.undo(context: modelContext)
        UserDefaults.standard.removeObject(forKey: Self.appliedKeyStore)
        appliedKey = nil
        undoAvailable = RoadmapApply.hasUndo
        appliedNote = Tr.t("Undone")
        Haptics.select()
    }

    // MARK: The number under each priority (read from the same summary the rules used)

    private func numberLine(_ p: GymRoadmapPriority) -> String? {
        guard let s = numbers else { return nil }
        switch p.kind {
        case "add_set", "remove_set":
            guard let m = muscle(for: p, in: s) else { return nil }
            return String(format: DeepL10n.t("%lld / %lld–%lld sets a week", az: "həftədə %lld / %lld–%lld set", tr: "haftada %lld / %lld–%lld set", ru: "%lld / %lld–%lld подходов в неделю"), m.sets, m.low, m.high)
        case "rep_range", "swap_exercise":
            guard let l = lift(for: p, in: s) else { return nil }
            // The user's unit (kg or lb), like every other weight in the app.
            let lbs = appState.profile.prefersLbs
            let shown = WeightUnit.display(l.e1rmKg, useLbs: lbs)
            let weight = HS.num(shown, digits: lbs || shown.truncatingRemainder(dividingBy: 1) == 0 ? 0 : 1)
                + " " + (lbs ? DeepL10n.t("lb", az: "lb", tr: "lb", ru: "фунт.") : DeepL10n.t("kg", az: "kq", tr: "kg", ru: "кг"))
            // Dec 30 (screenshot: "≈35 kq · 4 həftədə 0%" was unclear): say it is the estimated 1-rep max, and
            // "no change" in words instead of "0%".
            guard let c = l.changePct else { return NCopy.f("Est. 1-rep max ≈ %@", "Təxmini maks ≈ %@", weight) }
            if abs(c) < 0.5 {
                return NCopy.f("Est. 1-rep max ≈ %@ · same as 4 weeks ago", "Təxmini maks ≈ %@ · 4 həftədir eynidir", weight)
            }
            let pct = (c > 0 ? "+" : "") + HS.num(c) + "%"
            return NCopy.f("Est. 1-rep max ≈ %@ · %@ in 4 weeks", "Təxmini maks ≈ %@ · 4 həftədə %@", weight, pct)
        case "frequency":
            let avg = s.avgGymDays4 ?? Double(s.gymDaysLast7)
            return String(format: DeepL10n.t("%@ / %lld days a week", az: "həftədə %@ / %lld gün", tr: "haftada %@ / %lld gün", ru: "%@ / %lld дн. в неделю"), HS.num(avg, digits: 1), s.plannedDays)
        case "rest":
            if s.deloadActive { return DeepL10n.t("Lighter week now", az: "İndi yüngül həftədir", tr: "Şu an hafif hafta", ru: "Сейчас лёгкая неделя") }
            if s.deloadDue { return String(format: DeepL10n.t("%lld weeks in a row", az: "%lld həftə ardıcıl", tr: "%lld hafta üst üste", ru: "%lld нед. подряд"), s.weeksInBlock) }
            if s.recoveryBand == "low" { return DeepL10n.t("Recovery: low", az: "Bərpa: aşağı", tr: "Toparlanma: düşük", ru: "Восстановление: низкое") }
            return nil
        default:
            return DeepL10n.t("Habit", az: "Vərdiş", tr: "Alışkanlık", ru: "Привычка")
        }
    }

    private func muscle(for p: GymRoadmapPriority, in s: RoadmapSummary) -> RoadmapSummary.Muscle? {
        if let t = p.target, let m = s.muscles.first(where: { $0.group == t }) { return m }
        return s.muscles.first { p.title.localizedCaseInsensitiveContains(GymRoadmapTemplates.muscleLabel($0.group, Tr.t)) }
    }

    private func lift(for p: GymRoadmapPriority, in s: RoadmapSummary) -> RoadmapSummary.Lift? {
        if let t = p.target, let l = s.lifts.first(where: { $0.localName == t || $0.name == t }) { return l }
        if let l = s.lifts.first(where: { p.title.localizedCaseInsensitiveContains(GymRoadmapTemplates.liftName($0, Tr.t)) }) { return l }
        return p.kind == "swap_exercise" ? s.lifts.first { $0.stalled } : nil
    }

    // MARK: Today

    private var todayBox: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Today in the gym").font(.pulse(size: 13, weight: .semibold)).foregroundColor(HS.tx2)
            Text(verbatim: appState.todayState.call.sentence).font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(HS.card))
        .accessibilityElement(children: .combine)
    }

    // MARK: AI button, status, failure, advice line

    private var aiFooter: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { heroTapped() } label: {
                HStack(spacing: 8) {
                    if loading { ProgressView().tint(Pulse.textPrimary) }
                    else { Image(systemName: "sparkles").foregroundColor(Pulse.aiText) }
                    Text(verbatim: heroTitle)
                }
                .font(.pulse(size: 16, weight: .bold))
                .foregroundColor(Pulse.textPrimary)
                .frame(maxWidth: .infinity).frame(height: 50)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(HS.chip))
            }
            .buttonStyle(PulsePress())
            .disabled(loading)
            HStack(spacing: 6) {
                Image(systemName: aiOn ? "sparkles" : "lock.fill").font(.pulse(size: 11, weight: .semibold)).foregroundColor(HS.tx3)
                Text(verbatim: statusText).font(.pulse(size: 12)).foregroundColor(HS.tx2)
                    .lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                if aiOn {
                    Button { showShares = true } label: {
                        Text("What Paya shares").font(.pulse(size: 12, weight: .semibold)).foregroundColor(Pulse.aiText).frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(minHeight: 32)
            if let failure { AIFailureBox(failure: failure) }
            Text("Advice only. You decide what to change. Estimate, not medical.")
                .font(.pulse(size: 12)).foregroundColor(HS.tx3)
                .frame(maxWidth: .infinity, alignment: .center)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var heroTitle: String {
        if loading { return Tr.t("Asking your experts…") }
        if !aiOn { return Tr.t("Turn on AI feedback") }
        return message?.source == "ai" ? Tr.t("Refresh AI roadmap") : Tr.t("Get AI roadmap now")
    }

    private var statusText: String {
        guard aiOn else { return Tr.t("Rule-based (private, offline)") }
        return Tr.t("Apple Intelligence · on this iPhone")
    }

    private func heroTapped() {
        Haptics.select()
        failure = nil
        guard aiOn else { showExplainer = true; return }
        Task { await fetchAI() }
    }

    private func weeksLabel(_ p: GymRoadmapPhase) -> String {
        p.fromWeek == p.toWeek ? Tr.f("Week %lld", p.fromWeek) : Tr.f("Weeks %lld-%lld", p.fromWeek, p.toWeek)
    }

    /// "1–2", "7": the number under a dot on the road.
    private func shortWeeks(_ p: GymRoadmapPhase) -> String {
        // Dec 30 (screenshot: "1–4" said nothing): the dot now says it is weeks.
        p.fromWeek == p.toWeek ? NCopy.f("Wk %lld", "Həftə %lld", p.fromWeek)
                               : NCopy.f("Wk %lld–%lld", "%lld–%lld həftə", p.fromWeek, p.toWeek)
    }

    private func icon(_ kind: String) -> String {
        switch kind {
        case "add_set": return "plus.circle"
        case "remove_set": return "minus.circle"
        case "swap_exercise": return "arrow.triangle.2.circlepath"
        case "rep_range": return "number.circle"
        case "rest": return "bed.double"
        case "frequency": return "calendar"
        default: return "checkmark.circle"
        }
    }

    // MARK: Loading

    private func load() async {
        RoadmapStart.backfill(context: modelContext, goal: appState.profile.goalRaw)   // week N fix
        let s = await GymRoadmapService.buildSummary(context: modelContext, appState: appState)
        let r = GymRoadmapTemplates.build(s, tr: Tr.t)
        rules = r
        numbers = s
        undoAvailable = RoadmapApply.hasUndo
        appliedKey = UserDefaults.standard.string(forKey: Self.appliedKeyStore)
        // Dec 27 (Emin: "eng issue, it should be aze"): Apple's on-device model can't write Azerbaijani, so its
        // roadmap came out in English ("Add 1 set to Goblet Squat"). In a language it can't write, the roadmap
        // stays on Paya's own built-in text (same numbers, same priorities, in the app's language).
        if aiOn, aiWritesAppLanguage, var cached = GymRoadmapStore.load() {
            // "Harada olduğunuz" counts (days a week, lifts going up) always come from today's data, so the
            // cached weekly AI text never shows an older 4/8 next to Məşq's fresh 3/8.
            cached.whereYouAre = r.whereYouAre
            message = cached
        } else { message = r }
        // Once a week, on its own: only when the automatic switch is on, for Pro people, signed in.
        if message?.source != "ai", aiOn, aiWritesAppLanguage, model.autoDaily, !s.isEmpty, !GymRoadmapStore.autoTriedThisWeek {
            GymRoadmapStore.markAutoTried()
            await fetchAI()
        }
    }

    private var aiWritesAppLanguage: Bool { OnDeviceCoach.canWrite(OnDeviceCoach.currentLanguage) }

    private func fetchAI() async {
        guard aiOn else { return }          // switch off or AI withdrawn: no call
        guard aiWritesAppLanguage else { message = rules; return }   // Dec 27: no English roadmap in Azerbaijani
        let s = await GymRoadmapService.buildSummary(context: modelContext, appState: appState)
        numbers = s
        guard !s.isEmpty else { failure = AIFailureMapper.map(status: 400, detail: "", tr: Tr.t); return }
        loading = true; failure = nil
        defer { loading = false }
        do {
            let text = try await AIQuota.shared.askCoach(summary: s.payload())
            if let m = GymRoadmapMessage.fromServerJSON(text, fill: rules) {
                message = m
                GymRoadmapStore.save(m)
            } else { failure = AIFailureMapper.unreadable(tr: Tr.t) }
        } catch is AIQuota.QuotaError {
            failure = AIFailure(kind: .quota, text: AIQuota.shared.calmMessage, code: "quota")
        } catch {
            failure = AICoachFailure.describe(error)
        }
    }
}

// MARK: - The road drawn at the top (one curve, dots spread along it)

private enum RoadGeo {
    static func controls(_ r: CGRect) -> [CGPoint] {
        [CGPoint(x: r.minX + 16, y: r.minY + r.height * 0.8),
         CGPoint(x: r.minX + r.width * 0.38, y: r.minY + r.height * 1.05),
         CGPoint(x: r.minX + r.width * 0.56, y: r.minY - r.height * 0.15),
         CGPoint(x: r.maxX - 16, y: r.minY + r.height * 0.2)]
    }

    /// Where dot i of n sits along the curve (0...1).
    static func t(_ i: Int, of n: Int) -> CGFloat {
        guard n > 1 else { return 0.5 }
        return 0.04 + 0.92 * CGFloat(i) / CGFloat(n - 1)
    }

    static func point(_ t: CGFloat, in r: CGRect) -> CGPoint {
        let c = controls(r)
        let u = 1 - t
        let a = u * u * u
        let b = 3 * u * u * t
        let d = 3 * u * t * t
        let e = t * t * t
        let x = a * c[0].x + b * c[1].x + d * c[2].x + e * c[3].x
        let y = a * c[0].y + b * c[1].y + d * c[2].y + e * c[3].y
        return CGPoint(x: x, y: y)
    }
}

private struct RoadPath: Shape {
    let rect: CGRect
    func path(in _: CGRect) -> Path {
        let c = RoadGeo.controls(rect)
        var p = Path()
        p.move(to: c[0])
        p.addCurve(to: c[3], control1: c[1], control2: c[2])
        return p
    }
}

// MARK: - Train tab: a sheet with the roadmap (approved mock: docs/mocks/next6.html, roadmap option B)

struct GymRoadmapSheet: View {
    var body: some View {
        HSSheet(title: Tr.t("Gym roadmap")) {
            GymRoadmapCard(inSheet: true)
        }
    }
}


/// When the current roadmap round started, so "You are here · week N" counts up.
/// When the current roadmap round started, so "Sən buradasan · həftə N" counts up.
/// Fix (Emin, 24 Dec "Fix week N too"): the old version saved the day you first OPENED the card, so everyone
/// who already trained showed week 1. Now the start is your first finished workout (backfilled once from
/// your history), rounds repeat every `lastWeek` weeks, and a new goal starts a new round from that day.
@MainActor
enum RoadmapStart {
    private static var pid: String { ActiveProfile.id?.uuidString ?? "none" }
    private static var key: String { "roadmap_start_v2_" + pid }
    private static var goalKey: String { "roadmap_goal_v2_" + pid }
    private static var oldKey: String { "roadmap_start_v1_" + pid }

    /// Week of the current round, 1...lastWeek. 1 until `backfill` has run.
    static func week(lastWeek: Int, now: Date = .now) -> Int {
        guard let start = UserDefaults.standard.object(forKey: key) as? Date else { return 1 }
        let cal = Calendar.current
        let days = max(0, cal.dateComponents([.day], from: cal.startOfDay(for: start), to: cal.startOfDay(for: now)).day ?? 0)
        return (days / 7) % max(1, lastWeek) + 1
    }

    /// Sets the start once from your first finished workout, and restarts it when your goal changes.
    static func backfill(context: ModelContext, goal: String) {
        let d = UserDefaults.standard
        if let saved = d.string(forKey: goalKey), saved != goal, d.object(forKey: key) != nil {
            d.set(Date(), forKey: key)            // new goal → new round from today
            d.set(goal, forKey: goalKey)
            return
        }
        d.set(goal, forKey: goalKey)
        guard d.object(forKey: key) == nil else { return }
        let id = ActiveProfile.id
        var fd = FetchDescriptor<TrainingSession>(predicate: #Predicate { $0.isCompleted && $0.profileId == id },
                                                  sortBy: [SortDescriptor(\.date)])
        fd.fetchLimit = 1
        let first = (try? context.fetch(fd))?.first?.date
        d.set(first ?? (d.object(forKey: oldKey) as? Date) ?? Date(), forKey: key)
    }
}

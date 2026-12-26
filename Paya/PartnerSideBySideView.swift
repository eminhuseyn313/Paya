import SwiftUI
import SwiftData

// MARK: - Backlog wave 3 · 1B: partner on one phone, side by side
//
// Two columns on one phone: "Sən" and the partner. Same exercise, each with own kg / reps
// and a log button; one shared rest timer. Emin's rule (Dec 22): no second profile, each
// person has their own account. So at the end your sets save to your account, and the
// partner's sets go to their phone by QR (paya://partner/import), saved in their account.

struct PartnerWorkout: Codable {
    struct Ex: Codable {
        var n: String          // exercise name
        var m: String          // muscle group
        var s: [[Double]]      // sets: [kg, reps]
    }
    var from: String           // who logged it (first name)
    var date: Date
    var min: Int               // minutes
    var ex: [Ex]

    var setCount: Int { ex.reduce(0) { $0 + $1.s.count } }
}

struct PartnerSideBySideView: View {
    let plan: [ExerciseDefinition]

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState

    private struct Logged: Identifiable { let id = UUID(); let kg: Double; let reps: Int }
    private struct Side {
        var kg: Double = 20
        var reps: Int = 10
        var sets: [Int: [Logged]] = [:]     // exercise index → sets
    }

    @State private var started = false
    @State private var partnerName = ""
    @State private var exercises: [ExerciseDefinition] = []
    @State private var index = 0
    @State private var me = Side()
    @State private var partner = Side()
    @State private var restEnd: Date?
    @State private var restTotal: Double = 90
    @State private var startedAt = Date.now
    @State private var finished: PartnerWorkout?
    @State private var savedMine = false
    @State private var confirmLeave = false
    /// Your last working set per exercise (lowercased name → kg, reps), so "You" starts at your
    /// real weight instead of the program's start weight.
    @State private var lastMine: [String: (kg: Double, reps: Int)] = [:]

    private var useLbs: Bool { appState.profile.prefersLbs }
    private var step: Double { useLbs ? WeightUnit.kg(fromLb: 5) : 2.5 }
    private var name: String { partnerName.trimmingCharacters(in: .whitespaces).isEmpty ? W3.t("Partner") : partnerName.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        NavigationStack {
            Group {
                if let done = finished { finishView(done) }
                else if started { workoutView }
                else { setupView }
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(W3.t("Side by side"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(finished == nil ? L.cancel : Tr.t("Close")) {
                        // Logged sets are only saved by Finish: ask before throwing them away.
                        if finished == nil && totalSets(me) + totalSets(partner) > 0 { confirmLeave = true } else { dismiss() }
                    }
                }
            }
            .confirmationDialog(L.leaveTitle, isPresented: $confirmLeave, titleVisibility: .visible) {
                Button(L.leave, role: .destructive) { dismiss() }
                Button(L.keepGoing, role: .cancel) {}
            }
        }
        .onAppear {
            if exercises.isEmpty { exercises = plan }
            if lastMine.isEmpty { loadHistory() }
        }
    }

    /// Text added in review (not in BacklogWave1.xcstrings).
    private enum L {
        static var cancel: String { DeepL10n.t("Cancel", az: "Ləğv et", tr: "İptal", ru: "Отмена") }
        static var leaveTitle: String { DeepL10n.t("Leave without saving?", az: "Yadda saxlamadan çıxırsan?", tr: "Kaydetmeden çıkılsın mı?", ru: "Выйти без сохранения?") }
        static var leave: String { DeepL10n.t("Leave", az: "Çıx", tr: "Çık", ru: "Выйти") }
        static var keepGoing: String { DeepL10n.t("Keep training", az: "Davam et", tr: "Devam et", ru: "Продолжить") }
    }

    // MARK: Setup

    private var setupView: some View {
        VStack(spacing: 20) {
            HStack(spacing: 18) {
                avatar(W3.t("You"), Pulse.energy)
                Image(systemName: "plus").font(.pulse(size: 18, weight: .bold)).foregroundColor(Pulse.textTertiary)
                avatar(name, Color(hex: "60A5FA"))
            }
            .padding(.top, 24)
            TextField(W3.t("Partner's name"), text: $partnerName)
                .font(.pulse(size: 17))
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 14).fill(Pulse.surfaceFallback))
                .textInputAutocapitalization(.words)
            Text(W3.t("Each person's sets go to their own account"))
                .font(.pulse(size: 13))
                .foregroundColor(Pulse.textSecondary)
            if exercises.isEmpty {
                Text(W3.t("No exercises planned today"))
                    .font(.pulse(size: 14))
                    .foregroundColor(Pulse.textSecondary)
            } else {
                Text(W3.f("%lld exercises from today's plan", exercises.count))
                    .font(.pulse(size: 14, weight: .semibold))
                    .foregroundColor(Pulse.textPrimary)
            }
            Spacer()
            Button {
                Haptics.success()
                startedAt = .now
                started = true
                applyDefaults(for: index)
            } label: {
                Text(W3.t("Start together"))
                    .font(.pulse(size: 17, weight: .bold))
                    .frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(.borderedProminent)
            .tint(Pulse.energy)
            .disabled(exercises.isEmpty)
        }
        .padding(16)
    }

    private func avatar(_ text: String, _ color: Color) -> some View {
        VStack(spacing: 6) {
            Circle().fill(color.opacity(0.18))
                .overlay(Text(verbatim: String(text.prefix(1)).uppercased()).font(.pulse(size: 26, weight: .bold)).foregroundColor(color))
                .frame(width: 64, height: 64)
            Text(verbatim: text).font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.textPrimary).lineLimit(1)
        }
    }

    // MARK: Workout

    private var current: ExerciseDefinition? { exercises.indices.contains(index) ? exercises[index] : nil }

    private var workoutView: some View {
        VStack(spacing: 14) {
            exerciseHeader
            HStack(alignment: .top, spacing: 10) {
                column(title: W3.t("You"), color: Pulse.energy, side: $me)
                column(title: name, color: Color(hex: "60A5FA"), side: $partner)
            }
            restBar
            Spacer(minLength: 0)
            Button {
                Haptics.success()
                finish()
            } label: {
                Text(W3.t("Finish"))
                    .font(.pulse(size: 17, weight: .bold))
                    .frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(.bordered)
            .tint(Pulse.textPrimary)
            .disabled(totalSets(me) + totalSets(partner) == 0)
        }
        .padding(16)
    }

    private var exerciseHeader: some View {
        HStack(spacing: 8) {
            Button { move(-1) } label: {
                Image(systemName: "chevron.left").font(.pulse(size: 17, weight: .bold)).frame(width: 44, height: 44)
            }
            .disabled(index == 0)
            VStack(spacing: 2) {
                Text(verbatim: current.map { Tr.exercise($0.name) } ?? "—")
                    .font(.pulse(size: 18, weight: .bold))
                    .foregroundColor(Pulse.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(verbatim: "\(index + 1) / \(max(1, exercises.count))")
                    .font(.pulse(size: 13))
                    .foregroundColor(Pulse.textSecondary)
                    .monospacedDigit()
            }
            .frame(maxWidth: .infinity)
            Button { move(1) } label: {
                Image(systemName: "chevron.right").font(.pulse(size: 17, weight: .bold)).frame(width: 44, height: 44)
            }
            .disabled(index >= exercises.count - 1)
        }
        .foregroundColor(Pulse.textPrimary)
    }

    private func column(title: String, color: Color, side: Binding<Side>) -> some View {
        let sets = side.wrappedValue.sets[index] ?? []
        return VStack(spacing: 10) {
            Text(verbatim: title)
                .font(.pulse(size: 15, weight: .bold))
                .foregroundColor(color)
                .lineLimit(1)
            stepper(WeightUnit.text(kg: side.wrappedValue.kg, useLbs: useLbs), WeightUnit.label(useLbs),
                    minus: { side.wrappedValue.kg = max(0, side.wrappedValue.kg - step) },
                    plus: { side.wrappedValue.kg += step })
            stepper("\(side.wrappedValue.reps)", W3.t("reps"),
                    minus: { side.wrappedValue.reps = max(1, side.wrappedValue.reps - 1) },
                    plus: { side.wrappedValue.reps += 1 })
            Button {
                Haptics.success()
                var s = side.wrappedValue
                s.sets[index, default: []].append(Logged(kg: s.kg, reps: s.reps))
                side.wrappedValue = s
                startRest()
            } label: {
                Label(W3.t("Log"), systemImage: "checkmark")
                    .font(.pulse(size: 16, weight: .bold))
                    .frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(.borderedProminent)
            .tint(color)
            VStack(spacing: 4) {
                ForEach(Array(sets.enumerated()), id: \.element.id) { i, s in
                    Text(verbatim: "\(i + 1) · \(WeightUnit.text(kg: s.kg, useLbs: useLbs)) × \(s.reps)")
                        .font(.pulse(size: 13))
                        .foregroundColor(Pulse.textSecondary)
                        .monospacedDigit()
                }
                if sets.isEmpty {
                    Text(W3.t("Sets show here")).font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 60, alignment: .top)
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 18).fill(Pulse.surfaceFallback))
    }

    private func stepper(_ value: String, _ unit: String, minus: @escaping () -> Void, plus: @escaping () -> Void) -> some View {
        HStack(spacing: 4) {
            Button { Haptics.light(); minus() } label: {
                Image(systemName: "minus").font(.pulse(size: 15, weight: .bold)).frame(width: 44, height: 44)
            }
            VStack(spacing: 0) {
                Text(verbatim: value).font(.pulse(size: 20, weight: .bold)).monospacedDigit().foregroundColor(Pulse.textPrimary)
                Text(verbatim: unit).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
            }
            .frame(maxWidth: .infinity)
            Button { Haptics.light(); plus() } label: {
                Image(systemName: "plus").font(.pulse(size: 15, weight: .bold)).frame(width: 44, height: 44)
            }
        }
        .foregroundColor(Pulse.textPrimary)
        .background(RoundedRectangle(cornerRadius: 12).fill(Pulse.canvasFallback.opacity(0.6)))
    }

    private var restBar: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let left = max(0, (restEnd?.timeIntervalSince(ctx.date) ?? 0))
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(W3.t("Rest is shared")).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                    Spacer()
                    Text(verbatim: left > 0 ? String(format: "%d:%02d", Int(left) / 60, Int(left) % 60) : "—")
                        .font(.pulse(size: 17, weight: .bold)).monospacedDigit().foregroundColor(Pulse.textPrimary)
                }
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Pulse.textTertiary.opacity(0.25))
                        Capsule().fill(Pulse.positive).frame(width: g.size.width * CGFloat(restTotal > 0 ? left / restTotal : 0))
                    }
                }
                .frame(height: 8)
                HStack(spacing: 8) {
                    Button(W3.t("+30 s")) { addRest(30) }.buttonStyle(.bordered).frame(minHeight: 44)
                    Button(W3.t("Skip")) { restEnd = nil }.buttonStyle(.bordered).frame(minHeight: 44)
                }
                .font(.pulse(size: 14, weight: .semibold))
                .tint(Pulse.textPrimary)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 16).fill(Pulse.surfaceFallback))
        }
    }

    // MARK: Finish

    private func finishView(_ w: PartnerWorkout) -> some View {
        ScrollView {
            VStack(spacing: 18) {
                HStack(spacing: 10) {
                    Image(systemName: savedMine ? "checkmark.circle.fill" : "exclamationmark.circle")
                        .foregroundColor(savedMine ? Pulse.positive : Pulse.warning)
                    Text(verbatim: savedMine ? W3.f("Your %lld sets are saved", totalSets(me)) : W3.t("You logged no sets"))
                        .font(.pulse(size: 16, weight: .semibold))
                        .foregroundColor(Pulse.textPrimary)
                }
                .padding(.top, 12)
                if w.setCount > 0, let payload = W3Payload.encode(w), let url = W3Payload.url(host: "partner", payload: payload) {
                    Text(verbatim: W3.f("%@'s sets", name))
                        .font(.pulse(size: 20, weight: .bold))
                        .foregroundColor(Pulse.textPrimary)
                    W3QRCard(url: url, caption: W3.f("%@ scans this, the sets go to their account", name))
                } else {
                    Text(W3.t("Nothing to send")).font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
                }
            }
            .padding(16)
        }
    }

    // MARK: Logic

    /// Starting kg / reps when you land on an exercise: what you already logged here wins, then
    /// your own last working set from history, then the program's start weight.
    private func applyDefaults(for n: Int) {
        guard exercises.indices.contains(n) else { return }
        let ex = exercises[n]
        if let last = me.sets[n]?.last {
            me.kg = last.kg; me.reps = last.reps
        } else if let h = lastMine[ex.name.lowercased()] {
            me.kg = h.kg; me.reps = h.reps
        } else {
            me.kg = ex.startWeightKg > 0 ? ex.startWeightKg : 20
            me.reps = ex.repRange.min > 0 ? ex.repRange.min : 10
        }
        // The partner's history isn't on this phone: start them at your numbers.
        if let last = partner.sets[n]?.last {
            partner.kg = last.kg; partner.reps = last.reps
        } else {
            partner.kg = me.kg; partner.reps = me.reps
        }
    }

    private func move(_ by: Int) {
        let n = index + by
        guard exercises.indices.contains(n) else { return }
        Haptics.light()
        index = n
        applyDefaults(for: n)
    }

    private func loadHistory() {
        let pid = ActiveProfile.id
        var d = FetchDescriptor<TrainingSession>(
            predicate: #Predicate { $0.profileId == pid && $0.isCompleted == true },
            sortBy: [SortDescriptor(\.date, order: .reverse)])
        d.fetchLimit = 60
        var out: [String: (kg: Double, reps: Int)] = [:]
        for s in (try? modelContext.fetch(d)) ?? [] {
            for log in s.exercises {
                let key = log.exerciseName.lowercased()
                guard out[key] == nil,
                      let set = log.sets.filter({ $0.isCompleted && !$0.isWarmUp && $0.weightKg > 0 })
                        .max(by: { $0.setNumber < $1.setNumber }) else { continue }
                out[key] = (set.weightKg, set.reps)
            }
        }
        lastMine = out
    }

    private func startRest() {
        restTotal = 90
        restEnd = Date.now.addingTimeInterval(restTotal)
    }

    private func addRest(_ s: Double) {
        Haptics.light()
        let base = max(Date.now, restEnd ?? .now)
        restEnd = base.addingTimeInterval(s)
        restTotal = max(restTotal, restEnd!.timeIntervalSinceNow)
    }

    private func totalSets(_ s: Side) -> Int { s.sets.values.reduce(0) { $0 + $1.count } }

    private func finish() {
        let minutes = max(1, Int(Date.now.timeIntervalSince(startedAt) / 60))
        savedMine = saveMine(minutes: minutes)
        var out: [PartnerWorkout.Ex] = []
        for (i, ex) in exercises.enumerated() {
            guard let sets = partner.sets[i], !sets.isEmpty else { continue }
            out.append(.init(n: ex.name, m: ex.muscleGroup, s: sets.map { [WeightUnit.tidy($0.kg), Double($0.reps)] }))
        }
        let first = appState.profile.name.split(separator: " ").first.map(String.init) ?? ""
        finished = PartnerWorkout(from: first, date: startedAt, min: minutes, ex: out)
    }

    /// Your own sets, saved like any other finished workout in your account.
    private func saveMine(minutes: Int) -> Bool {
        guard totalSets(me) > 0 else { return false }
        let code = TrainingDayStore.today(context: modelContext)?.code ?? "A"
        let s = TrainingSession(sessionType: code, date: startedAt, durationMinutes: minutes, isCompleted: true,
                                notes: W3.f("With %@", name))
        s.profileId = ActiveProfile.id
        modelContext.insert(s)
        var order = 0
        for (i, ex) in exercises.enumerated() {
            guard let sets = me.sets[i], !sets.isEmpty else { continue }
            let log = ExerciseLog(exerciseId: ex.id, exerciseName: ex.name, orderIndex: order, muscleGroup: ex.muscleGroup)
            order += 1
            modelContext.insert(log)
            s.exercises.append(log)
            for (j, st) in sets.enumerated() {
                let set = SetLog(setNumber: j + 1, weightKg: st.kg, reps: st.reps, isCompleted: true)
                modelContext.insert(set)
                log.sets.append(set)
            }
        }
        try? modelContext.save()
        appState.dataRefreshTrigger = UUID()
        return true
    }
}

// MARK: - Partner's phone: import the sets into their own account

struct PartnerImportSheet: View {
    let payload: String
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    /// Optional: this sheet is shown from the app root, where AppState may not be in the environment.
    @Environment(AppState.self) private var appState: AppState?
    @State private var saved = false

    private var workout: PartnerWorkout? { W3Payload.decode(PartnerWorkout.self, from: payload) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                if let w = workout {
                    Image(systemName: saved ? "checkmark.circle.fill" : "person.2.fill")
                        .font(.pulse(size: 44, weight: .bold))
                        .foregroundColor(saved ? Pulse.positive : Pulse.energy)
                        .padding(.top, 24)
                    Text(verbatim: W3.f("%lld sets · %lld exercises", w.setCount, w.ex.count))
                        .font(.pulse(size: 22, weight: .bold))
                        .foregroundColor(Pulse.textPrimary)
                    Text(verbatim: w.from.isEmpty ? W3.t("From your training partner") : W3.f("Logged by %@", w.from))
                        .font(.pulse(size: 14))
                        .foregroundColor(Pulse.textSecondary)
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(w.ex.enumerated()), id: \.offset) { _, e in
                            HStack {
                                Text(verbatim: Tr.exercise(e.n)).font(.pulse(size: 15)).foregroundColor(Pulse.textPrimary).lineLimit(1)
                                Spacer()
                                Text(verbatim: "\(e.s.count)").font(.pulse(size: 15, weight: .semibold)).monospacedDigit().foregroundColor(Pulse.textSecondary)
                            }
                        }
                    }
                    .pulseSurface(radius: 16, padding: 14)
                    Spacer()
                    Button {
                        if saved { dismiss() } else { save(w) }
                    } label: {
                        Text(saved ? Tr.t("Done") : W3.t("Add to my account"))
                            .font(.pulse(size: 17, weight: .bold))
                            .frame(maxWidth: .infinity, minHeight: 52)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Pulse.energy)
                } else {
                    Spacer()
                    Text(W3.t("This link can't be read")).font(.pulse(size: 16)).foregroundColor(Pulse.textSecondary)
                    Spacer()
                }
            }
            .padding(16)
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(W3.t("Workout together"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button(saved ? Tr.t("Close") : L.cancel) { dismiss() } } }
        }
    }

    private func save(_ w: PartnerWorkout) {
        // Same link opened twice: don't add the workout a second time.
        let key = "partner:\(Int(w.date.timeIntervalSince1970))|\(w.from)"
        let optionalKey: String? = key        // #Predicate compares String? with String? only
        let pid = ActiveProfile.id
        let dupes = (try? modelContext.fetch(FetchDescriptor<TrainingSession>(
            predicate: #Predicate { $0.externalWorkoutId == optionalKey && $0.profileId == pid }))) ?? []
        guard dupes.isEmpty else { saved = true; return }
        let library = ExerciseDatabase.shared.exercises
        let s = TrainingSession(sessionType: TrainingDayStore.today(context: modelContext)?.code ?? "A",
                                date: w.date, durationMinutes: w.min, isCompleted: true,
                                notes: w.from.isEmpty ? "" : W3.f("With %@", w.from))
        s.profileId = pid
        s.externalWorkoutId = key
        modelContext.insert(s)
        for (i, e) in w.ex.enumerated() {
            let match = library.first { $0.name.compare(e.n, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
            let log = ExerciseLog(exerciseId: match?.id ?? "custom-" + e.n.lowercased().replacingOccurrences(of: " ", with: "-"),
                                  exerciseName: match?.name ?? e.n, orderIndex: i, muscleGroup: e.m)
            modelContext.insert(log)
            s.exercises.append(log)
            for (j, st) in e.s.enumerated() where st.count == 2 {
                let set = SetLog(setNumber: j + 1, weightKg: st[0], reps: Int(st[1]), isCompleted: true)
                modelContext.insert(set)
                log.sets.append(set)
            }
        }
        try? modelContext.save()
        appState?.dataRefreshTrigger = UUID()
        Haptics.success()
        saved = true
    }

    private enum L {
        static var cancel: String { DeepL10n.t("Cancel", az: "Ləğv et", tr: "İptal", ru: "Отмена") }
    }
}

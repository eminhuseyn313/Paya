import SwiftUI
import SwiftData

// MARK: - Backlog wave 3 · 6A: copy a friend's plan by link and QR
//
// Share: your training days (name, focus, exercises with sets / reps / rest) as one link and
// QR code. Your weights stay on your phone. Import: the friend's days are ADDED next to your
// own as new, unscheduled days ("Tural · Push"). Your plan is never replaced or changed;
// you pick a weekday for a new day in Manage Training Days if you want it.

struct SharedPlan: Codable {
    struct Ex: Codable {
        var id: String
        var n: String      // name
        var m: String      // muscle group
        var s: Int         // sets
        var r: Int         // reps (target)
        var rest: Int
    }
    struct Day: Codable {
        var n: String      // day name
        var f: String      // focus
        var ex: [Ex]
    }
    var from: String
    var days: [Day]

    var exerciseCount: Int { days.reduce(0) { $0 + $1.ex.count } }

    @MainActor
    static func mine(context: ModelContext, from name: String) -> SharedPlan {
        let days = TrainingDayStore.all(context: context).map { cfg -> Day in
            let custom = CustomSessionStore.fetch(code: cfg.code, context: context)?.sortedExercises
            let ex: [Ex]
            if let custom, !custom.isEmpty {
                ex = custom.map { Ex(id: $0.exerciseId, n: $0.exerciseName, m: $0.muscleGroup, s: $0.sets, r: $0.repMax, rest: $0.restSeconds) }
            } else {
                ex = CustomSessionStore.effectiveExercises(forCode: cfg.code, context: context)
                    .map { Ex(id: $0.id, n: $0.name, m: $0.muscleGroup, s: $0.sets, r: $0.repRange.max, rest: 90) }
            }
            return Day(n: cfg.name, f: cfg.focus, ex: ex)
        }
        return SharedPlan(from: name, days: days.filter { !$0.ex.isEmpty })
    }
}

private struct PlanDayRow: View {
    let name: String
    let focus: String
    let count: Int
    let muscles: [String]

    var body: some View {
        let kind = SplitKind.from(muscles: muscles) ?? SplitKind.from(focus: focus) ?? .full
        HStack(spacing: 12) {
            Image(systemName: kind.icon)
                .font(.pulse(size: 15, weight: .bold))
                .foregroundColor(kind.color)
                .frame(width: 36, height: 36)
                .background(Circle().fill(kind.color.opacity(0.18)))
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: name).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary).lineLimit(1)
                Text(verbatim: kind.title).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
            }
            Spacer()
            Text(verbatim: "\(count)").font(.pulse(size: 15, weight: .semibold)).monospacedDigit().foregroundColor(Pulse.textSecondary)
        }
        .frame(minHeight: 44)
    }
}

// MARK: Share

struct PlanShareSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState
    @State private var plan: SharedPlan?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let plan {
                        Text(verbatim: W3.f("My plan · %lld days", plan.days.count))
                            .font(.pulse(size: 20, weight: .bold))
                            .foregroundColor(Pulse.textPrimary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        VStack(spacing: 4) {
                            ForEach(Array(plan.days.enumerated()), id: \.offset) { _, d in
                                PlanDayRow(name: d.n, focus: d.f, count: d.ex.count, muscles: d.ex.map(\.m))
                            }
                        }
                        .pulseSurface(radius: 18, padding: 12)
                        if plan.days.isEmpty {
                            Text(W3.t("Your plan has no exercises yet")).font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
                        } else if let payload = W3Payload.encode(plan), let url = W3Payload.url(host: "plan", payload: payload) {
                            W3QRCard(url: url, caption: W3.t("Your weights stay on your phone"))
                        }
                    } else {
                        ProgressView().padding(.top, 40)
                    }
                }
                .padding(16)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(W3.t("Share my plan"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button(Tr.t("Close")) { dismiss() } } }
        }
        .task {
            let first = appState.profile.name.split(separator: " ").first.map(String.init) ?? ""
            plan = SharedPlan.mine(context: modelContext, from: first)
        }
    }
}

// MARK: Import (friend's side)

struct PlanImportSheet: View {
    let payload: String
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var added = false

    private var plan: SharedPlan? { W3Payload.decode(SharedPlan.self, from: payload) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let p = plan {
                        Text(verbatim: p.from.isEmpty ? W3.t("A friend's plan") : W3.f("%@'s plan", p.from))
                            .font(.pulse(size: 22, weight: .bold))
                            .foregroundColor(Pulse.textPrimary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        VStack(spacing: 4) {
                            ForEach(Array(p.days.enumerated()), id: \.offset) { _, d in
                                PlanDayRow(name: d.n, focus: d.f, count: d.ex.count, muscles: d.ex.map(\.m))
                            }
                        }
                        .pulseSurface(radius: 18, padding: 12)
                        Label(W3.t("Your plan stays as it is"), systemImage: "checkmark.shield")
                            .font(.pulse(size: 13))
                            .foregroundColor(Pulse.textSecondary)
                        Button {
                            if added { dismiss() } else { add(p) }
                        } label: {
                            Text(added ? Tr.t("Done") : W3.f("Add %lld days", p.days.count))
                                .font(.pulse(size: 17, weight: .bold))
                                .frame(maxWidth: .infinity, minHeight: 52)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Pulse.energy)
                        .disabled(p.days.isEmpty)
                        if added {
                            Text(W3.t("Added as new days. Pick their weekdays in Manage Training Days."))
                                .font(.pulse(size: 13))
                                .foregroundColor(Pulse.positive)
                                .multilineTextAlignment(.center)
                        }
                    } else {
                        Text(W3.t("This link can't be read")).font(.pulse(size: 16)).foregroundColor(Pulse.textSecondary).padding(.top, 40)
                    }
                }
                .padding(16)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(W3.t("Copy a plan"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button(Tr.t("Cancel")) { dismiss() } } }
        }
    }

    /// Adds each shared day as a new, unscheduled day (weekday 0) with its own exercise list.
    private func add(_ p: SharedPlan) {
        let pid = ActiveProfile.id
        for d in p.days {
            let cfg = TrainingDayStore.addDay(context: modelContext)
            cfg.name = String((p.from.isEmpty ? d.n : "\(p.from) · \(d.n)").prefix(40))
            cfg.focus = d.f
            let custom = CustomSession(sessionTypeRaw: cfg.code)
            custom.profileId = pid
            modelContext.insert(custom)
            for (i, e) in d.ex.enumerated() {
                let cse = CustomSessionExercise(
                    exerciseId: e.id, exerciseName: e.n, orderIndex: i,
                    sets: max(1, e.s), repMin: max(1, e.r), repMax: max(1, e.r),
                    restSeconds: e.rest > 0 ? e.rest : 90,
                    muscleGroup: e.m,
                    sourceRaw: CustomSessionExercise.Source.library.rawValue
                )
                modelContext.insert(cse)
                cse.session = custom
            }
        }
        try? modelContext.save()
        Haptics.success()
        added = true
    }
}

import SwiftUI
import SwiftData
import UserNotifications

// MARK: - Supplements & medicines screens (backlog wave 2 · Emin liked all 3 mocks, Dec 23)
// Lives inside Sağlamlıq (his pick). Builds on MedicationsView and SupplementsManagerView,
// which stay as they are and open from "Add". Words: BacklogWave1.xcstrings.
//   DosesTodayCard  → compact row for Sağlamlıq (ring + next dose)
//   DosesTodayView  → ring, next dose card (Skip / I took it), Add · Refill · History, today's list
//   DoseItemCardView → purpose, schedule, stock + refill, course, prescriber, protein link
//   RefillCalendarView → month calendar of run-out and course-end days, page flip between months
//   CapsulePourView → the capsule opens and pours after a dose (can be switched off)

private extension Color {
    init(doseHex hex: String) {
        var v: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&v)
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}

struct DoseCapsule: View {
    let colorHex: String
    var size: CGFloat = 40
    var body: some View {
        HStack(spacing: 0) {
            Color(doseHex: colorHex)
            Color.white.opacity(0.92)
        }
        .frame(width: size * 0.86, height: size * 0.42)
        .clipShape(Capsule())
        .rotationEffect(.degrees(-35))
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private struct DoseRing: View {
    let done: Int
    let total: Int
    var size: CGFloat = 84
    var body: some View {
        ZStack {
            Circle().stroke(Pulse.ink.opacity(0.10), lineWidth: size * 0.11)
            Circle().trim(from: 0, to: total == 0 ? 0 : CGFloat(done) / CGFloat(total))
                .stroke(Pulse.positive, style: StrokeStyle(lineWidth: size * 0.11, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(done)/\(total)").font(.pulse(size: size * 0.26, weight: .bold)).monospacedDigit()
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Tr.f(BW.t("%lld of %lld taken"), done, total))
    }
}

private func slotTimeText(_ s: DoseSlot, trained: Bool) -> String {
    switch s.state {
    case .asNeeded: return BW.t("When needed")
    default:
        if s.restDay { return "\(s.time) · \(BW.t("rest-day time"))" }   // wave 6 · 5B
        if s.when.isWorkout { return s.state == .due && s.when == .afterWorkout && trained ? BW.t("Now · after workout") : s.when.title }
        return s.time
    }
}

// MARK: - Compact card for Sağlamlıq

struct DosesTodayCard: View {
    @Environment(\.modelContext) private var modelContext
    @State private var slots: [DoseSlot] = []
    @State private var trained = false
    @State private var open = false

    var body: some View {
        let counted = slots.filter { $0.state != .asNeeded }
        let done = counted.filter { $0.state == .taken }.count
        let next = DoseStore.next(slots)
        Button { open = true } label: {
            HStack(spacing: 12) {
                DoseRing(done: done, total: counted.count, size: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(BW.t("Supplements and medicines")).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    if let next {
                        // Dec 30: say "next" for a dose that isn't due yet, so an evening dose doesn't read as due now.
                        Text(verbatim: next.state == .due
                             ? "\(next.name) · \(NCopy.t("now", "indi"))"
                             : NCopy.f("Next: %@ · %@", "Növbəti: %@ · %@", next.name, slotTimeText(next, trained: trained)))
                            .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).lineLimit(1)
                    } else {
                        Text(slots.isEmpty ? BW.t("Add your first one") : BW.t("All done for today"))
                            .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundColor(Pulse.textTertiary)
            }
            .frame(minHeight: 56)
            .pulseSurface()
        }
        .buttonStyle(.plain)
        .task { reload(); DoseLiveActivity.refresh(context: modelContext) }
        .onReceive(NotificationCenter.default.publisher(for: .payaDoseTakenFromActivity)) { _ in reload() }
        .sheet(isPresented: $open, onDismiss: reload) { DosesTodayView() }
    }

    private func reload() {
        slots = DoseStore.slots(context: modelContext)
        trained = DoseStore.workoutDoneToday(context: modelContext)
    }
}

// MARK: - Today

struct DosesTodayView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @AppStorage("dose_pour_animation") private var pourOn = true

    @State private var slots: [DoseSlot] = []
    @State private var trained = false
    @State private var streak = 0
    @State private var pour: DoseSlot? = nil
    @State private var showDone = false
    @State private var showAddChoice = false
    @State private var showAddSupplement = false
    @State private var showAddMedicine = false
    @State private var showRefill = false
    @State private var showHistory = false
    @State private var showCalendar = false
    @State private var item: DoseSlot? = nil
    @State private var toast: String? = nil

    private var counted: [DoseSlot] { slots.filter { $0.state != .asNeeded } }
    private var doneCount: Int { counted.filter { $0.state == .taken }.count }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    HStack(spacing: 14) {
                        DoseRing(done: doneCount, total: counted.count)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(doneCount == counted.count && !counted.isEmpty ? BW.t("All taken") : BW.t("taken today"))
                                .font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                            if streak > 0 {
                                Text(Tr.f(BW.t("%lld days in a row"), streak)).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                            }
                        }
                        Spacer()
                    }
                    // Dec 30 (Emin: the evening collagen still showed in the day as if due): the big card with
                    // "I took it" is only for a dose that is due now. A later one is one quiet line with its time.
                    if let next = DoseStore.next(slots) {
                        if next.state == .due { nextCard(next) } else { laterLine(next) }
                    }
                    tiles
                    list
                    SupplementTimingCard()   // Dec 24 "everything": when to take each supplement
                }
                .padding(16)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(BW.t("Supplements and medicines"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showCalendar = true } label: { Image(systemName: "calendar") }.accessibilityLabel(BW.t("Refill calendar"))
                }
                ToolbarItem(placement: .topBarTrailing) { Button(Tr.t("Close")) { dismiss() } }
            }
            .overlay(alignment: .top) {
                if let toast {
                    Text(toast).font(.pulse(size: 13, weight: .semibold)).padding(.horizontal, 14).padding(.vertical, 8)
                        .background(Pulse.surfaceElevated, in: Capsule()).padding(.top, 8)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .overlay { if let pour { CapsulePourView(slot: pour) { self.pour = nil; afterTake() } } }
            .task { reload() }
            .onReceive(NotificationCenter.default.publisher(for: .payaDoseTakenFromActivity)) { _ in reload() }
            .confirmationDialog(BW.t("Add"), isPresented: $showAddChoice) {
                Button(BW.t("Supplement")) { showAddSupplement = true }
                Button(BW.t("Medicine")) { showAddMedicine = true }
            }
            .sheet(isPresented: $showAddSupplement, onDismiss: reload) { SupplementsManagerView(onSave: { reload() }) }
            .sheet(isPresented: $showAddMedicine, onDismiss: reload) { MedicationsView() }
            .sheet(isPresented: $showRefill, onDismiss: reload) { RefillSheet() }
            .sheet(isPresented: $showHistory) { DoseHistorySheet() }
            .sheet(isPresented: $showCalendar) { RefillCalendarView() }
            .sheet(item: $item, onDismiss: reload) { s in DoseItemCardView(key: s.key, name: s.name, dose: s.dose, kind: s.kind) }
            .sheet(isPresented: $showDone) { DoneSheet(streak: streak) }
        }
    }

    private func laterLine(_ s: DoseSlot) -> some View {
        HStack(spacing: 10) {
            DoseCapsule(colorHex: s.colorHex, size: 28)
            Text(verbatim: NCopy.f("Next: %@ · %@", "Növbəti: %@ · %@", s.name, slotTimeText(s, trained: trained)))
                .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textSecondary).lineLimit(1)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 44)
        .pulseSurface()
    }

    private func nextCard(_ s: DoseSlot) -> some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                DoseCapsule(colorHex: s.colorHex, size: 52)
                VStack(alignment: .leading, spacing: 2) {
                    Text(slotTimeText(s, trained: trained)).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                    Text(s.name).font(.pulse(size: 22, weight: .bold)).foregroundColor(Pulse.textPrimary).lineLimit(1)
                    if !s.dose.isEmpty { Text(s.dose).font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary) }
                }
                Spacer()
            }
            HStack(spacing: 8) {
                Button { DoseStore.skip(s); Haptics.light(); reload() } label: {
                    Text(BW.t("Skip")).font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(Pulse.surfaceElevated, in: RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain)
                Button { take(s) } label: {
                    Text(BW.t("I took it")).font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.onFill)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(Pulse.positive, in: RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain)
            }
        }
        .pulseSurface()
    }

    private var tiles: some View {
        // Days until the first item runs out (same number and same red rule as the Refill list).
        let low = soonestDaysLeft()
        return HStack(spacing: 8) {
            tile("+", BW.t("Add")) { showAddChoice = true }
            tile(low.map { Tr.f(BW.t("%lld days"), $0) } ?? "—", BW.t("Refill"), warn: low.map { $0 <= 7 } ?? false) { showRefill = true }
            tile(onTimeText(), BW.t("History")) { showHistory = true }
        }
    }

    private func tile(_ big: String, _ label: String, warn: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                Text(big).font(.pulse(size: 20, weight: .bold)).monospacedDigit().foregroundColor(warn ? Pulse.critical : Pulse.textPrimary)
                Text(label).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
            }
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
            .padding(10)
            .background(Pulse.surface, in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }

    private var list: some View {
        VStack(spacing: 0) {
            if slots.isEmpty {
                Text(BW.t("Add a supplement or a medicine to see it here."))
                    .font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 60)
            }
            ForEach(slots) { s in
                Button { item = s } label: {
                    HStack(spacing: 10) {
                        DoseCapsule(colorHex: s.colorHex, size: 30)
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 6) {
                                Text(s.name).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary).lineLimit(1)
                                if s.kind == .medicine {
                                    Text(BW.t("Medicine")).font(.pulse(size: 11, weight: .semibold)).foregroundColor(Pulse.aiText)
                                        .padding(.horizontal, 6).padding(.vertical, 1)
                                        .background(Pulse.ai.opacity(0.18), in: Capsule())
                                }
                            }
                            Text([s.dose, s.purpose].filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.pulse(size: 12)).foregroundColor(Pulse.textSecondary).lineLimit(1)
                        }
                        Spacer()
                        stateView(s)
                    }
                    .frame(minHeight: 52)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 4)
        .background(Pulse.surface, in: RoundedRectangle(cornerRadius: 18))
    }

    @ViewBuilder private func stateView(_ s: DoseSlot) -> some View {
        switch s.state {
        case .taken: Image(systemName: "checkmark.circle.fill").font(.system(size: 20)).foregroundColor(Pulse.positive)
        case .skipped: Text(BW.t("skipped")).font(.pulse(size: 12)).foregroundColor(Pulse.textTertiary)
        case .asNeeded:
            Button { take(s) } label: {
                Text(BW.t("Take")).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.onFill)
                    .padding(.horizontal, 12).frame(minHeight: 36)
                    .background(Pulse.positive, in: Capsule())
            }.buttonStyle(.plain)
        default: Text(slotTimeText(s, trained: trained)).font(.pulse(size: 13)).monospacedDigit().foregroundColor(Pulse.textSecondary)
        }
    }

    // MARK: Actions

    private func take(_ s: DoseSlot) {
        let protein = DoseStore.meta(s.key).proteinGrams
        DoseStore.take(s, context: modelContext)
        Haptics.success()
        if protein > 0 { show(Tr.f(BW.t("+%lld g protein added to Food"), Int(protein))) }
        if pourOn && !UIAccessibility.isReduceMotionEnabled { pour = s } else { afterTake() }
    }

    private func afterTake() {
        reload()
        if !counted.isEmpty && counted.allSatisfy({ $0.state == .taken || $0.state == .skipped }) { showDone = true }
    }

    private func reload() {
        slots = DoseStore.slots(context: modelContext)
        trained = DoseStore.workoutDoneToday(context: modelContext)
        streak = DoseStore.streak(context: modelContext)
    }

    private func show(_ text: String) {
        withAnimation { toast = text }
        Task { try? await Task.sleep(for: .seconds(1.8)); withAnimation { toast = nil } }
    }

    private func soonestDaysLeft() -> Int? {
        Set(slots.map(\.key)).compactMap { DoseStore.meta($0).daysLeft }.min()
    }

    private func onTimeText() -> String {
        let h = DoseStore.history(days: 28, context: modelContext)
        guard !h.isEmpty else { return "—" }
        return "\(Int((h.map(\.rate).reduce(0, +) / Double(h.count) * 100).rounded()))%"
    }
}

// MARK: - Done (all taken)

private struct DoneSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    let streak: Int
    var body: some View {
        let week = DoseStore.history(days: 7, context: modelContext)
        VStack(spacing: 14) {
            DoseCapsule(colorHex: "4AE68A", size: 84)
            Text("\(streak)").font(.pulse(size: 48, weight: .bold)).monospacedDigit()
            Text(BW.t("days in a row")).font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
            HStack(spacing: 8) {
                ForEach(week, id: \.day) { d in
                    VStack(spacing: 4) {
                        Circle().fill(d.rate >= 0.999 ? Pulse.positive : (d.rate > 0 ? Pulse.warning : Pulse.critical.opacity(0.7)))
                            .frame(width: 24, height: 24)
                        Text(CrewDay.date(d.day)?.formatted(.dateTime.weekday(.narrow)) ?? "").font(.pulse(size: 12)).foregroundColor(Pulse.textSecondary)
                    }
                }
            }
            DoseJarShareButton(streak: streak)   // backlog wave 5 · 5A: the filling jar as a picture
            Button { dismiss() } label: {
                Text(Tr.t("Close")).font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.onFill)
                    .frame(maxWidth: .infinity, minHeight: 50).background(Pulse.positive, in: RoundedRectangle(cornerRadius: 16))
            }
            .buttonStyle(.plain)
        }
        .padding(24)
        .presentationDetents([.medium])
    }
}

// MARK: - Refill and history

private struct RefillSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    private struct Row: Identifiable { let key: String; let name: String; let meta: DoseMeta; var id: String { key } }
    @State private var rows: [Row] = []

    var body: some View {
        NavigationStack {
            List {
                if rows.isEmpty {
                    Text(BW.t("Add how many you have on an item's card to track stock.")).foregroundColor(Pulse.textSecondary)
                }
                ForEach(rows) { r in
                    HStack(spacing: 10) {
                        DoseCapsule(colorHex: DoseStore.color(for: r.key), size: 30)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(r.name).font(.pulse(size: 15, weight: .semibold))
                            Text(Tr.f(BW.t("%@ left · about %lld days"), String(format: "%.0f", r.meta.stock ?? 0), r.meta.daysLeft ?? 0))
                                .font(.pulse(size: 12)).foregroundColor((r.meta.daysLeft ?? 99) <= 7 ? Pulse.criticalText : Pulse.textSecondary)
                        }
                        Spacer()
                        Menu {
                            ForEach([30.0, 60, 90, 120], id: \.self) { n in
                                Button("+\(Int(n))") { DoseStore.refill(key: r.key, name: r.name, amount: n); load() }
                            }
                        } label: {
                            Text(BW.t("Refill")).font(.pulse(size: 14, weight: .semibold)).frame(minWidth: 64, minHeight: 36)
                        }
                    }
                    .frame(minHeight: 48)
                }
            }
            .navigationTitle(BW.t("Refill"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(Tr.t("Close")) { dismiss() } } }
            .task { load() }
        }
        .presentationDetents([.medium, .large])
    }

    private func load() {
        let items: [(String, String)] = UserSupplementStore.active(context: modelContext).map { (DoseStore.key($0), $0.name) }
            + MedicationStore.active(context: modelContext).map { (DoseStore.key($0), $0.name) }
        rows = items.map { Row(key: $0.0, name: $0.1, meta: DoseStore.meta($0.0)) }
            .filter { $0.meta.stock != nil }
            .sorted { ($0.meta.daysLeft ?? 999) < ($1.meta.daysLeft ?? 999) }
    }
}

private struct DoseHistorySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    var body: some View {
        let h = DoseStore.history(days: 28, context: modelContext)
        let avg = h.isEmpty ? 0 : h.map(\.rate).reduce(0, +) / Double(h.count)
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(Int((avg * 100).rounded()))").font(.pulse(size: 44, weight: .bold)).monospacedDigit()
                    Text(BW.t("% taken, last 4 weeks")).font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                    ForEach(h, id: \.day) { d in
                        RoundedRectangle(cornerRadius: 4)
                            .fill(d.rate >= 0.999 ? Pulse.positive.opacity(0.75) : (d.rate > 0 ? Pulse.warning.opacity(0.75) : Pulse.critical.opacity(0.6)))
                            .aspectRatio(1, contentMode: .fit)
                            .accessibilityLabel("\(d.day): \(Int((d.rate * 100).rounded()))%")
                    }
                }
                Spacer()
            }
            .padding(16)
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(BW.t("History"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(Tr.t("Close")) { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Item card (purpose, schedule, stock, course)

struct DoseItemCardView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    let key: String
    let name: String
    let dose: String
    let kind: DoseKind

    @State private var meta = DoseMeta()
    @State private var stockText = ""
    @State private var newTime = Calendar.current.date(from: DateComponents(hour: 9, minute: 0)) ?? .now
    @AppStorage(RestDayDoses.timeKey) private var restTime = "09:00"   // wave 6 · 5B, one time for all rest days
    @State private var confirmFinish = false
    @State private var closedOnPurpose = false   // Cancel or Save pressed
    @State private var notificationsOff = false

    private var purposes: [String] {
        kind == .medicine ? [BW.t("Treatment"), BW.t("Pain"), BW.t("Blood pressure"), BW.t("Sleep")]
                          : [BW.t("Strength"), BW.t("Recovery"), BW.t("Sleep"), BW.t("Health")]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    VStack(spacing: 6) {
                        DoseCapsule(colorHex: DoseStore.color(for: key), size: 84)
                        Text(name).font(.pulse(size: 24, weight: .bold))
                        Text([dose, scheduleText].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary).multilineTextAlignment(.center)
                        chips(purposes, selected: meta.purpose) { meta.purpose = meta.purpose == $0 ? "" : $0 }
                    }
                    .frame(maxWidth: .infinity).pulseSurface()

                    stockCard
                    if kind == .medicine { courseCard }
                    if kind == .medicine {
                        // Backlog U8 A: Watch keeps tapping, every 10 min, 3 times, until marked.
                        VStack(alignment: .leading, spacing: 4) {
                            Toggle(isOn: $meta.important) {
                                Text(verbatim: NCopy.t("Important: keep reminding", "Vacib: israrla xatırlat"))
                                    .font(.pulse(size: 15, weight: .semibold))
                            }
                            .tint(Pulse.energy)
                            .frame(minHeight: 44)
                            Text(verbatim: NCopy.t("Every 10 min, 3 times, also on your Watch", "Hər 10 dəq, 3 dəfə, saatda da"))
                                .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                        }
                        .pulseSurface()
                    }
                    scheduleCard
                    if kind == .supplement { proteinCard }
                    if kind == .medicine {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(BW.t("Prescribed by (optional)")).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                            TextField(BW.t("Doctor's name"), text: $meta.prescriber).font(.pulse(size: 16))
                        }
                        .pulseSurface()
                    }
                    Text(BW.t("Paya does not give dosing advice. Follow your doctor or the label."))
                        .font(.pulse(size: 12)).foregroundColor(Pulse.textTertiary).frame(maxWidth: .infinity)
                }
                .padding(16)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(kind == .medicine ? BW.t("Medicine") : BW.t("Supplement"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button(Tr.t("Cancel")) { closedOnPurpose = true; dismiss() } }
                ToolbarItem(placement: .topBarTrailing) { Button(Tr.t("Save")) { save() }.fontWeight(.semibold) }
            }
            .onAppear {
                meta = DoseStore.meta(key, context: modelContext)   // same times the today list shows
                stockText = meta.stock.map { String(format: "%.0f", $0) } ?? ""
            }
            .task {
                let st = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
                notificationsOff = st == .denied
            }
            // Emin Dec 25: swiping the card down used to throw the schedule away. It now saves, like Save.
            .onDisappear { if !closedOnPurpose { persist() } }
            .confirmationDialog(BW.t("Finish this course?"), isPresented: $confirmFinish, titleVisibility: .visible) {
                Button(BW.t("Finish course")) { meta.courseDone = true; save() }
            }
        }
    }

    private var frequencySummary: String {
        let perWeek = meta.weekdays.isEmpty ? 7 : meta.weekdays.count
        let days = meta.weekdays.isEmpty ? NCopy.t("every day", "hər gün")
                                         : meta.weekdays.map { Self.dayLetter($0) }.joined(separator: ", ")
        var s = String(format: NCopy.t("%lld times a week", "həftədə %lld dəfə"), perWeek) + " · " + days
        if meta.dosesPerDay > 1 { s += " · " + String(format: NCopy.t("%lld doses a day", "gündə %lld doza"), meta.dosesPerDay) }
        return s
    }

    private var scheduleText: String {
        meta.when == .customTimes ? meta.doseTimes.joined(separator: ", ") : meta.when.title
    }

    private var stockCard: some View {
        let low = (meta.daysLeft ?? 99) <= 7
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(meta.stock.map { String(format: "%.0f", $0) } ?? "—")
                        .font(.pulse(size: 40, weight: .bold)).monospacedDigit().foregroundColor(low ? Pulse.critical : Pulse.textPrimary)
                    Text(meta.daysLeft.map { Tr.f(BW.t("left · about %lld days"), $0) } ?? BW.t("Stock not set"))
                        .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                }
                Spacer()
                Menu {
                    ForEach([30.0, 60, 90, 120], id: \.self) { n in
                        Button("+\(Int(n))") { meta.stock = (meta.stock ?? 0) + n; stockText = String(format: "%.0f", meta.stock ?? 0) }
                    }
                } label: {
                    Text(BW.t("Refill")).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.onFill)
                        .padding(.horizontal, 18).frame(minHeight: 44)
                        .background(Pulse.energy, in: Capsule())
                }
            }
            HStack(spacing: 8) {
                labeled(BW.t("Have now")) {
                    TextField("0", text: $stockText).keyboardType(.numberPad)
                        .onChange(of: stockText) { _, v in meta.stock = Double(v) }
                }
                labeled(BW.t("Per dose")) {
                    Stepper(String(format: "%g", meta.perDose), value: $meta.perDose, in: 0.5...20, step: 0.5)
                }
            }
            labeled(BW.t("Unit")) {
                chips([BW.t("capsule"), BW.t("tablet"), BW.t("scoop"), BW.t("drop")], selected: meta.unit) { meta.unit = $0 }
            }
        }
        .pulseSurface()
    }

    private var courseCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let day = meta.courseDay, let total = meta.courseDays {
                HStack {
                    Text(Tr.f(BW.t("Day %lld of %lld"), day, total)).font(.pulse(size: 16, weight: .semibold))
                    Spacer()
                    Text(Tr.f(BW.t("%lld days left"), total - day)).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                }
                ProgressView(value: Double(day), total: Double(total)).tint(Pulse.ai)
                Button { confirmFinish = true } label: {
                    Text(BW.t("Finish course")).font(.pulse(size: 15, weight: .semibold)).frame(maxWidth: .infinity, minHeight: 44)
                        .background(Pulse.surfaceElevated, in: RoundedRectangle(cornerRadius: 12))
                }.buttonStyle(.plain)
            } else {
                Text(meta.courseDone ? BW.t("Course finished") : BW.t("Course (optional)"))
                    .font(.pulse(size: 15, weight: .semibold))
                Stepper(meta.courseDays.map { Tr.f(BW.t("%lld days"), $0) } ?? BW.t("No end date"),
                        onIncrement: { meta.courseDays = (meta.courseDays ?? 0) + 1; if meta.courseStart == nil { meta.courseStart = .now }; meta.courseDone = false },
                        onDecrement: { if let d = meta.courseDays { meta.courseDays = d > 1 ? d - 1 : nil } })
            }
        }
        .pulseSurface()
    }

    private var restTimeDate: Binding<Date> {
        Binding(get: { DoseStore.date(of: restTime, on: .now) ?? .now },
                set: { d in
                    let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "HH:mm"
                    restTime = f.string(from: d)
                    DoseReminders.syncAll(context: SharedModelContainer.shared.mainContext)
                })
    }

    private var scheduleCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            if notificationsOff {
                Button {
                    if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
                } label: {
                    Label(NCopy.t("Notifications are off for Paya. Turn them on for reminders.",
                                  "Paya üçün bildirişlər bağlıdır. Xatırlatma üçün aç."), systemImage: "bell.slash")
                        .font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.warning)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                .buttonStyle(.plain)
            }
            Text(BW.t("When")).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
            chips(DoseWhen.allCases.map(\.title), selected: meta.when.title) { t in
                if let w = DoseWhen.allCases.first(where: { $0.title == t }) {
                    let before = meta.doseTimes
                    meta.when = w
                    // Start the list with the time used before, so "At set times" never shows a time it doesn't keep.
                    if w == .customTimes && meta.times.isEmpty { meta.times = before }
                }
            }
            // Emin Dec 25: pick the days of the week (none ticked = every day).
            Text(NCopy.t("Days", "Günlər")).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).padding(.top, 4)
            HStack(spacing: 6) {
                ForEach(1...7, id: \.self) { d in
                    let on = meta.weekdays.isEmpty || meta.weekdays.contains(d)
                    Button {
                        var set = Set(meta.weekdays.isEmpty ? Array(1...7) : meta.weekdays)
                        if set.contains(d) { if set.count > 1 { set.remove(d) } } else { set.insert(d) }
                        meta.weekdays = set.count == 7 ? [] : set.sorted()
                        Haptics.light()
                    } label: {
                        Text(verbatim: Self.dayLetter(d))
                            .font(.pulse(size: 14, weight: .semibold))
                            .foregroundColor(on ? Pulse.onFill : Pulse.textSecondary)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(on ? Pulse.energy : Pulse.surfaceElevated, in: RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            // How often, in plain words: "3 times a week · Mo, We, Fr · 2 doses a day".
            Text(verbatim: frequencySummary)
                .font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.energyText)
                .frame(maxWidth: .infinity, alignment: .leading)
            // Emin Dec 25: start date ("begin on 1 January"). Off = from today.
            Toggle(isOn: Binding(get: { meta.startDate != nil },
                                 set: { meta.startDate = $0 ? Calendar.current.startOfDay(for: .now) : nil })) {
                Text(NCopy.t("Start on a date", "Başlama tarixi")).font(.pulse(size: 15, weight: .semibold))
            }
            .tint(Pulse.positive)
            .frame(minHeight: 44)
            if let _ = meta.startDate {
                DatePicker(NCopy.t("Starts", "Başlayır"),
                           selection: Binding(get: { meta.startDate ?? .now }, set: { meta.startDate = $0 }),
                           displayedComponents: .date)
                    .frame(minHeight: 44)
            }
            if meta.when.isWorkout {
                // Emin Dec 25: "creatine after the gym only" → switch rest days off and the dose never shows
                // or reminds on a day without a workout.
                Toggle(isOn: $meta.onRestDays) {
                    Text(NCopy.t("Also on rest days", "İstirahət günü də")).font(.pulse(size: 15, weight: .semibold))
                }
                .tint(Pulse.positive)
                .frame(minHeight: 44)
            }
            if meta.when.isWorkout && meta.onRestDays {
                // Rest days have no workout: the dose shows at this morning time with a reminder (5B).
                HStack {
                    Text(BW.t("On rest days")).font(.pulse(size: 15, weight: .semibold))
                    Spacer()
                    DatePicker("", selection: restTimeDate, displayedComponents: .hourAndMinute).labelsHidden()
                }
                .frame(minHeight: 44)
            }
            if meta.when == .customTimes {
                ForEach(meta.doseTimes, id: \.self) { t in
                    HStack {
                        Text(t).font(.pulse(size: 16, weight: .semibold)).monospacedDigit()
                        Spacer()
                        Button(role: .destructive) { meta.times.removeAll { $0 == t } } label: { Image(systemName: "minus.circle") }
                            .frame(width: 44, height: 44).accessibilityLabel(BW.t("Remove time"))
                            .disabled(meta.doseTimes.count <= 1)   // keep at least one time
                    }
                }
                HStack {
                    DatePicker("", selection: $newTime, displayedComponents: .hourAndMinute).labelsHidden()
                    Spacer()
                    Button(BW.t("Add time")) {
                        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "HH:mm"
                        let t = f.string(from: newTime)
                        if !meta.times.contains(t) { meta.times.append(t) }
                    }
                    .frame(minHeight: 44)
                }
            }
            if meta.when.isWorkout {
                Text(meta.when == .afterWorkout ? BW.t("Shows as due as soon as you finish a workout.") : BW.t("Shows on training days."))
                    .font(.pulse(size: 12)).foregroundColor(Pulse.textTertiary)
            }
        }
        .pulseSurface()
    }

    /// B Ç Ç C C Ş B (az) or M T W T F S S (en), Monday first.
    static func dayLetter(_ d: Int) -> String {
        let az = ["B.e", "Ç.a", "Ç", "C.a", "C", "Ş", "B"], en = ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
        return NCopy.t(en[d - 1], az[d - 1])
    }

    private var proteinCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Stepper(meta.proteinGrams > 0 ? Tr.f(BW.t("Adds %lld g protein to Food"), Int(meta.proteinGrams)) : BW.t("No protein"),
                    value: $meta.proteinGrams, in: 0...80, step: 5)
                .font(.pulse(size: 15))
            Text(BW.t("For protein shakes: each dose counts toward your protein ring."))
                .font(.pulse(size: 12)).foregroundColor(Pulse.textTertiary)
        }
        .pulseSurface()
    }

    private func labeled<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.pulse(size: 12)).foregroundColor(Pulse.textSecondary)
            content().font(.pulse(size: 16))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func chips(_ items: [String], selected: String, tap: @escaping (String) -> Void) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(items, id: \.self) { t in
                    Button { tap(t) } label: {
                        Text(t).font(.pulse(size: 13, weight: .semibold))
                            .foregroundColor(selected == t ? Pulse.onFill : Pulse.textSecondary)
                            .padding(.horizontal, 12).frame(minHeight: 36)
                            .background(selected == t ? Pulse.energy : Pulse.surfaceElevated, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func save() {
        closedOnPurpose = true
        persist()
        dismiss()
    }

    private func persist() {
        if meta.courseDays != nil && meta.courseStart == nil { meta.courseStart = .now }
        DoseStore.setMeta(meta, for: key, name: name)
        // Reminders need notification permission; ask once here (nothing was asking before).
        Task {
            let c = UNUserNotificationCenter.current()
            if await c.notificationSettings().authorizationStatus == .notDetermined {
                _ = try? await c.requestAuthorization(options: [.alert, .sound, .badge])
                DoseReminders.syncAll(context: SharedModelContainer.shared.mainContext)
            }
        }
    }
}

// MARK: - Refill calendar (page flip between months)

struct RefillCalendarView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var offset = 0
    @State private var marks: [DoseStore.CalendarMark] = []
    @State private var flipForward = true

    private var month: Date {
        let start = Calendar.current.dateInterval(of: .month, for: .now)?.start ?? .now
        return Calendar.current.date(byAdding: .month, value: offset, to: start) ?? start
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    HStack {
                        Button { flipForward = false; withAnimation(.easeOut(duration: 0.45)) { offset -= 1 } } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }
                            .disabled(offset <= 0).accessibilityLabel(BW.t("Previous month"))
                        Spacer()
                        Text(month.formatted(.dateTime.month(.wide).year())).font(.pulse(size: 17, weight: .semibold))
                        Spacer()
                        Button { flipForward = true; withAnimation(.easeOut(duration: 0.45)) { offset += 1 } } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }
                            .disabled(offset >= 5).accessibilityLabel(BW.t("Next month"))
                    }
                    grid
                        .id(offset)
                        .transition(UIAccessibility.isReduceMotionEnabled ? .opacity : .asymmetric(
                            insertion: .modifier(active: PageFlip(angle: flipForward ? -80 : 80), identity: PageFlip(angle: 0)),
                            removal: .opacity))
                    VStack(spacing: 0) {
                        let inMonth = marks.filter { m in CrewDay.date(m.day).map { Calendar.current.isDate($0, equalTo: month, toGranularity: .month) } ?? false }
                            .sorted { $0.day < $1.day }
                        if inMonth.isEmpty {
                            Text(BW.t("Nothing runs out this month")).font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary).frame(minHeight: 48)
                        }
                        ForEach(inMonth, id: \.self) { m in
                            HStack(spacing: 10) {
                                badge(m)
                                Text(m.isCourseEnd ? Tr.f(BW.t("%@ course ends"), m.name) : Tr.f(BW.t("%@ runs out"), m.name))
                                    .font(.pulse(size: 15)).foregroundColor(Pulse.textPrimary)
                                Spacer()
                                Text(CrewDay.date(m.day)?.formatted(.dateTime.day().month(.abbreviated)) ?? "").font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                            }
                            .frame(minHeight: 44)
                        }
                    }
                    .padding(.horizontal, 12)
                    .background(Pulse.surface, in: RoundedRectangle(cornerRadius: 18))
                }
                .padding(16)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(BW.t("Refill calendar"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(Tr.t("Close")) { dismiss() } } }
            .task { marks = DoseStore.calendarMarks(context: modelContext) }
        }
    }

    private var grid: some View {
        let cal = Calendar.current
        let days = cal.range(of: .day, in: .month, for: month)?.count ?? 30
        let firstWeekday = (cal.component(.weekday, from: month) + 5) % 7   // Monday first
        let cells: [Int?] = Array(repeating: nil, count: firstWeekday) + (1...days).map { Optional($0) }
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
            ForEach(0..<cells.count, id: \.self) { i in
                if let d = cells[i], let date = cal.date(byAdding: .day, value: d - 1, to: month) {
                    let key = CrewDay.key(date)
                    let here = marks.filter { $0.day == key }
                    VStack(spacing: 2) {
                        Text("\(d)").font(.pulse(size: 13, weight: cal.isDateInToday(date) ? .bold : .regular))
                            .foregroundColor(cal.isDateInToday(date) ? Pulse.energy : Pulse.textSecondary)
                        HStack(spacing: 2) { ForEach(here, id: \.self) { badge($0, size: 16) } }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(here.isEmpty ? Color.clear : Pulse.surfaceElevated, in: RoundedRectangle(cornerRadius: 10))
                } else {
                    Color.clear.frame(minHeight: 44)
                }
            }
        }
        .padding(10)
        .background(Pulse.surface, in: RoundedRectangle(cornerRadius: 18))
    }

    private func badge(_ m: DoseStore.CalendarMark, size: CGFloat = 24) -> some View {
        Text(String(m.name.prefix(1)))
            .font(.pulse(size: size * 0.55, weight: .bold)).foregroundColor(Pulse.onFill)
            .frame(width: size, height: size)
            .background(Color(doseHex: m.colorHex), in: RoundedRectangle(cornerRadius: size * 0.3))
            .overlay { if m.isCourseEnd { RoundedRectangle(cornerRadius: size * 0.3).stroke(Pulse.ink, lineWidth: 1.5) } }
            .accessibilityLabel(m.name)
    }
}

private struct PageFlip: ViewModifier {
    let angle: Double
    func body(content: Content) -> some View {
        content
            .rotation3DEffect(.degrees(angle), axis: (x: 1, y: 0, z: 0), anchor: .top, perspective: 0.6)
            .opacity(abs(angle) > 60 ? 0.3 : 1)
    }
}

// MARK: - Capsule opens and pours (after "I took it")

struct CapsulePourView: View {
    let slot: DoseSlot
    var onEnd: () -> Void
    @State private var open = false
    @State private var fall = false
    @State private var showName = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea().onTapGesture { onEnd() }
            VStack(spacing: 18) {
                ZStack {
                    HStack(spacing: 0) {
                        Capsule().fill(Color(doseHex: slot.colorHex)).frame(width: 70, height: 42)
                            .rotationEffect(.degrees(open ? -35 : 0), anchor: .trailing)
                            .offset(x: open ? -14 : 0, y: open ? -10 : 0)
                        Capsule().fill(Color.white.opacity(0.92)).frame(width: 70, height: 42)
                            .rotationEffect(.degrees(open ? 35 : 0), anchor: .leading)
                            .offset(x: open ? 14 : 0, y: open ? -10 : 0)
                    }
                    ForEach(0..<18, id: \.self) { i in
                        Circle().fill(Color(doseHex: slot.colorHex))
                            .frame(width: 8, height: 8)
                            .offset(x: CGFloat((i % 6) - 3) * 12 + (fall ? 0 : CGFloat(i % 3) * 3),
                                    y: fall ? CGFloat(70 + (i / 6) * 12) : 0)
                            .opacity(open && !showName ? 1 : 0)
                    }
                }
                .frame(height: 130)
                Text(slot.name).font(.pulse(size: 32, weight: .bold)).foregroundColor(Color.white)
                    .opacity(showName ? 1 : 0)
                Text(BW.t("Taken")).font(.pulse(size: 15)).foregroundColor(Pulse.positive).opacity(showName ? 1 : 0)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Tr.f(BW.t("%@ taken"), slot.name))
        }
        .task {
            withAnimation(.spring(duration: 0.45)) { open = true }
            try? await Task.sleep(for: .milliseconds(300))
            withAnimation(.easeIn(duration: 0.6)) { fall = true }
            try? await Task.sleep(for: .milliseconds(650))
            withAnimation(.easeOut(duration: 0.4)) { showName = true }
            try? await Task.sleep(for: .seconds(1.2))
            onEnd()
        }
    }
}

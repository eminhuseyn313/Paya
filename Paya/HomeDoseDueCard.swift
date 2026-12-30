import SwiftUI
import SwiftData

// MARK: - Backlog T5 · Home A (Emin, Dec 24): a dose that is due now sits at the top of Home
// One card, one hero action ("Qəbul etdim"), a quiet 30-min snooze. Hidden when nothing is due.

struct HomeDoseDueCard: View {
    @Environment(\.modelContext) private var modelContext
    @State private var slot: DoseSlot?
    @State private var extra = 0          // other doses also due now
    @State private var justTook: String?

    var body: some View {
        VStack(spacing: 0) {
            if let s = slot {
                card(s)
                    .transition(.move(edge: .top).combined(with: .opacity))
            } else if let name = justTook {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill").foregroundColor(Pulse.positive)
                    Text(verbatim: "\(name) · " + NCopy.t("done", "qeyd olundu"))
                        .font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    Spacer()
                }
                .frame(minHeight: 44)
                .pulseSurface()
                .transition(.opacity)
            } else {
                // Keeps .task / .onReceive running while nothing is due (empty views never appear).
                Color.clear.frame(width: 1, height: 1)
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: slot?.id)
        // Dec 30 (Emin: gap under the greeting): sits with the greeting, so its space only shows when a dose is due.
        .padding(.top, (slot != nil || justTook != nil) ? 12 : 0)
        .task {
            reload()
            if await DoseAnchors.refresh() { DoseReminders.syncAll(context: modelContext) }
            reload()
            // One quiet check a minute (a Timer made inside body restarted on every redraw).
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                reload()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .payaDoseTakenFromActivity)) { _ in reload() }
    }

    private func card(_ s: DoseSlot) -> some View {
        let tint = Color(hex: s.colorHex)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(tint.opacity(0.18)).frame(width: 44, height: 44)
                    Image(systemName: s.kind == .medicine ? "cross.case.fill" : "pills.fill")
                        .font(.system(size: 19, weight: .semibold)).foregroundColor(tint)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: s.dose.isEmpty ? s.name : "\(s.name) · \(s.dose)")
                        .font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary).lineLimit(1)
                    Text(verbatim: NCopy.t("Now", "İndi") + " · " + DoseAnchors.reason(s)
                         + (extra > 0 ? "  +\(extra)" : ""))
                        .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 10) {
                Button { take(s) } label: {
                    Text(verbatim: NCopy.t("Taken", "Qəbul etdim"))
                        .font(.pulse(size: 15, weight: .semibold)).foregroundColor(.white)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Capsule().fill(Pulse.energy))
                }
                .buttonStyle(.plain)
                Button {
                    Haptics.light()
                    DoseAnchors.snooze(s)
                    reload()
                } label: {
                    Text(verbatim: NCopy.t("30 min", "30 dəq"))
                        .font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                        .frame(minWidth: 72, minHeight: 44)
                        .background(Capsule().fill(Pulse.track))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: NCopy.t("Remind me in 30 minutes", "30 dəqiqə sonra xatırlat")))
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(tint.opacity(0.10))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(tint.opacity(0.35), lineWidth: 1))
        )
    }

    private func take(_ s: DoseSlot) {
        Haptics.success()
        DoseStore.take(s, context: modelContext)
        DoseReminders.syncAll(context: modelContext)
        NotificationCenter.default.post(name: .payaDoseTakenFromActivity, object: nil)
        justTook = s.name
        reload()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            if justTook == s.name { justTook = nil }
        }
    }

    private func reload() {
        let due = DoseStore.slots(context: modelContext).filter { $0.state == .due && $0.canNudge && !DoseAnchors.snoozed($0.id) }
        // Before-workout doses only pull attention while a workout is about to start (the gym chip handles that).
        let main = due.filter { $0.when != .beforeWorkout }
        slot = main.first
        extra = max(0, main.count - 1)
    }
}

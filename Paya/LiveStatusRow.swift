import SwiftUI

// MARK: - Pinned row under the live workout's navigation bar
//
// Heart rate and "where am I" live here instead of in the nav bar, where they
// were squeezed until the digits wrapped one per line.

struct LiveStatusRow: View {
    var vm: TrainViewModel
    var visible: [ExerciseDefinition]
    var activeId: String?
    var onList: () -> Void

    private var hr: LiveHRManager { .shared }

    var body: some View {
        let index = LiveProgress.position(vm: vm, visible: visible, activeId: activeId)
        let next = LiveProgress.next(vm: vm, visible: visible, activeId: activeId)
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: "heart.fill")
                    .font(.pulse(size: 16))
                    .foregroundColor(hr.currentBPM == nil ? Pulse.textTertiary : Pulse.vitals)
                if let bpm = hr.currentBPM {
                    Text(verbatim: "\(bpm)")
                        .font(.pulse(size: 24, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(Pulse.textPrimary)
                    Text(verbatim: Tr.t("bpm"))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                    if let zone = hr.currentZone {
                        Circle().fill(zone.color).frame(width: 8, height: 8)
                        Text(verbatim: zone.shortName)
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textSecondary)
                    }
                } else {
                    Text("No heart rate")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
                Spacer(minLength: 8)
                Button(action: onList) {
                    HStack(spacing: 6) {
                        Text(verbatim: Tr.f("Exercise %d of %d", index, visible.count))
                            .font(.pulse(size: 14, weight: .semibold))
                            .monospacedDigit()
                        Image(systemName: "list.bullet").font(.pulse(.caption))
                    }
                    .foregroundColor(Pulse.textPrimary)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(Tr.t("Show all exercises"))
            }
            .lineLimit(1)
            if let next {
                Text(verbatim: Tr.f("Then: %@", Tr.exercise(next.name)))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .background(Pulse.canvasFallback)
    }
}

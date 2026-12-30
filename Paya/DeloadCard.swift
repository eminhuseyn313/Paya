import SwiftUI
import SwiftData

struct DeloadCard: View {

    @Environment(\.modelContext) private var modelContext

    var onChanged: () -> Void

    @State private var suggestion: DeloadEngine.Suggestion? = nil
    @State private var refreshTick = 0

    // Dec 26: an empty Group never fires onAppear/task, so this card never loaded and stayed hidden.
    // A zero-height placeholder shows until the first load; then the card shows or hides as before.
    @State var didAppearOnce = false

    var body: some View {
        Group {
            if !didAppearOnce { Color.clear.frame(height: 0) } else if DeloadEngine.isDeloadActive {
                activeBanner
            } else if let s = suggestion, s.isDue {
                dueBanner(s)
            }
        }
        .task { try? await Task.sleep(nanoseconds: 150_000_000); guard !Task.isCancelled else { return }; evaluate(); didAppearOnce = true }
        .id(refreshTick)
    }

    private var activeBanner: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Color(hex: "0891B2").opacity(0.15))
                    .frame(width: 40, height: 40)
                Image(systemName: "arrow.down.circle.fill")
                    .foregroundColor(Color(hex: "0891B2"))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Deload week active")
                    .font(.pulse(size: 15, weight: .bold))
                Text("Loads −35% · \(DeloadEngine.deloadDaysRemaining) days left · easy on purpose")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)
            }
            Spacer()
            Button {
                DeloadEngine.endDeloadEarly()
                refreshTick += 1
                onChanged()
                Haptics.medium()
            } label: {
                Text("End")
                    .font(.pulse(size: 13, weight: .bold))
                    .foregroundColor(Color(hex: "0891B2"))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .frame(minHeight: 44)
                    .background(Color(hex: "0891B2").opacity(0.12))
                    .clipShape(Capsule())
            }
        }
        .payaCard(padding: 14)
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(Color(hex: "0891B2").opacity(0.3), lineWidth: 1)
        )
    }

    private func dueBanner(_ s: DeloadEngine.Suggestion) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "battery.25")
                    .foregroundColor(Color(hex: "0891B2"))
                Text("Deload recommended")
                    .font(.pulse(size: 15, weight: .bold))
                Spacer()
                Text(verbatim: NCopy.f("%lld wk in a row", "%lld həftə ardıcıl", s.weeksTrained))
                    .font(.pulse(size: 13, weight: .bold))
                    .foregroundColor(Pulse.textSecondary)
            }
            Text(s.reason)
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                DeloadEngine.startDeload()
                refreshTick += 1
                onChanged()
                Haptics.success()
            } label: {
                Text("Start deload week")
                    .font(.pulse(size: 15, weight: .bold))
                    .foregroundColor(Pulse.onFill)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .frame(minHeight: 44)
                    .background(Color(hex: "0891B2"))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
        }
        .payaCard(padding: 14)
    }

    private func evaluate() {
        suggestion = DeloadEngine.evaluate(context: modelContext)
    }
}//
//  DeloadCard.swift
//  Paya
//
//  Created by Emin Huseynzade on 14.07.26.
//


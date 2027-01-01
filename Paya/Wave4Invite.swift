import SwiftUI
import SwiftData

// MARK: - Backlog wave 4 · 3A: invite reward, steps
//
// Friends who join your crew with your invite code count toward three steps:
// 1 friend → 1 week of Pro, 3 friends → 1 month, 5 friends → 3 months (a crew holds 6).
// Pro is open for everyone for now (Emin, Dec 22), so this screen counts and shows the steps
// but grants nothing yet: InviteReward.earnedDays is what a later Pro switch would read.
// Opens from Workout tools → Train together → Invite friends.

enum InviteReward {
    struct Step: Identifiable { let friends: Int; let days: Int; let key: String; var id: Int { friends } }
    static let steps = [Step(friends: 1, days: 7, key: "1 week"), Step(friends: 3, days: 30, key: "1 month"),
                        Step(friends: 5, days: 90, key: "3 months")]

    /// Days of Pro earned for this many friends (the highest step reached, not added up).
    static func earnedDays(friends: Int) -> Int { steps.last { friends >= $0.friends }?.days ?? 0 }

    /// Friends who joined with one of my invite codes (crew_invites I made ↔ crew_members.invite_code).
    @MainActor
    static func joinedCount() async -> Int {
        let api = SupabaseClient.shared
        guard api.isSignedIn, let uid = api.userId else { return 0 }
        guard let mine = try? await api.fetch(table: "crew_invites", type: CrewInviteRow.self,
                                              query: "created_by=eq.\(uid.uuidString)&select=code,crew_id,created_by"),
              !mine.isEmpty else { return 0 }
        let codes = Set(mine.map(\.code)).joined(separator: ",")
        let members = (try? await api.fetch(table: "crew_members", type: CrewMemberRow.self,
                                            query: "invite_code=in.(\(codes))")) ?? []
        return Set(members.filter { $0.userId != uid }.map(\.userId)).count
    }
}

struct InviteRewardSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState
    @State private var joined = 0
    @State private var link: URL?
    @State private var working = false
    @State private var failed = false
    @State private var failure: String? = nil   // Dec 26: the real cause, not always "check the connection"

    private let maxFriends = 5

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            Text(W3.t("Friends who joined")).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                            Spacer()
                            Text(verbatim: "\(joined)").font(.pulse(size: 22, weight: .bold)).monospacedDigit().foregroundColor(Pulse.textPrimary)
                        }
                        steps
                        HStack(spacing: 6) {
                            ForEach(0..<maxFriends, id: \.self) { i in
                                Circle()
                                    .fill(i < joined ? Color(hex: CrewService.colors[(i % 5) + 1]) : Color.clear)
                                    .overlay(Circle().strokeBorder(i < joined ? Color.clear : Pulse.textTertiary.opacity(0.5),
                                                                   style: StrokeStyle(lineWidth: 2, dash: [4, 3])))
                                    .overlay(Text(verbatim: i < joined ? "✓" : "+").font(.pulse(size: 15, weight: .bold))
                                        .foregroundColor(i < joined ? Pulse.onFill : Pulse.textTertiary))
                                    .frame(width: 34, height: 34)
                            }
                        }
                        .accessibilityHidden(true)
                    }
                    .pulseSurface(radius: 20, padding: 16)

                    if PurchaseManager.everyoneIsPro {
                        Text(W3.t("Pro is open for everyone right now"))
                            .font(.pulse(size: 13))
                            .foregroundColor(Pulse.textSecondary)
                    }

                    if let link {
                        W3QRCard(url: link, caption: W3.t("Your friend opens this to join your crew"))
                    } else {
                        Button { Task { await invite() } } label: {
                            Group {
                                if working { ProgressView() } else { Text(W3.t("Invite a friend")) }
                            }
                            .font(.pulse(size: 17, weight: .bold))
                            .frame(maxWidth: .infinity, minHeight: 52)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Pulse.energy)
                        .disabled(working || !SupabaseClient.shared.isSignedIn)
                        if !SupabaseClient.shared.isSignedIn {
                            Text(W3.t("Sign in to invite friends")).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                        }
                        if failed {
                            Text(failure ?? W3.t("Couldn't make the invite. Check the connection.")).font(.pulse(size: 13)).foregroundColor(Pulse.warning)
                        }
                    }
                }
                .padding(16)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(W3.t("Invite friends"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button(Tr.t("Close")) { dismiss() } } }
            .task { joined = await InviteReward.joinedCount() }
        }
    }

    private var steps: some View {
        GeometryReader { g in
            let w = g.size.width
            ZStack(alignment: .topLeading) {
                Capsule().fill(Pulse.textTertiary.opacity(0.25)).frame(height: 6).offset(y: 16)
                Capsule().fill(Pulse.positive)
                    .frame(width: max(6, w * min(1, CGFloat(joined) / CGFloat(maxFriends))), height: 6)
                    .offset(y: 16)
                ForEach(InviteReward.steps) { s in
                    let reached = joined >= s.friends
                    VStack(spacing: 6) {
                        Text(verbatim: "\(s.friends)")
                            .font(.pulse(size: 15, weight: .heavy))
                            .foregroundColor(reached ? Pulse.onFill : Pulse.textSecondary)
                            .frame(width: 38, height: 38)
                            .background(Circle().fill(reached ? Pulse.positive : Pulse.surfaceElevated))
                        Text(verbatim: W3.t(s.key))
                            .font(.pulse(size: 13))
                            .foregroundColor(reached ? Pulse.positive : Pulse.textSecondary)
                            .fixedSize()
                    }
                    .frame(width: 70)
                    .offset(x: min(w - 60, w * CGFloat(s.friends) / CGFloat(maxFriends) - 35))
                }
            }
        }
        .frame(height: 72)
        .padding(.horizontal, 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: W3.f("%lld friends joined", joined)))
    }

    private func invite() async {
        working = true
        failed = false
        failure = nil
        defer { working = false }
        let svc = CrewService.shared
        do {
            if svc.crew == nil { await svc.refresh(context: modelContext) }
            let code: String
            if let c = svc.crew {
                code = try await svc.newInvite(crewId: c.id)
            } else {
                code = try await svc.createCrew(myName: appState.profile.name, stake: nil)
                await svc.refresh(context: modelContext, force: true)
            }
            guard let id = svc.crew?.id else { failed = true; return }
            link = svc.inviteLink(crewId: id, code: code)
            Haptics.success()
        } catch {
            failure = ServerProblem.text(for: error, action: ("Couldn't make the invite.", "Dəvət alınmadı."))
            failed = true
        }
    }
}

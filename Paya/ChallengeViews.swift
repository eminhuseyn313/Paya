import SwiftUI
import SwiftData
import CoreImage.CIFilterBuiltins

// MARK: - Backlog GG: group challenge screens (Emin's picks, Dec 26)
//
// Home: ChallengeCarousel (11A) — the Gym Duo card stays the first page, then one card per challenge,
// then "+ New challenge". Tapping a challenge opens ChallengeDetailView:
//   2B finish line lanes · 4B team bar (teams) · 12B relay chain (relay) · 5B podium
//   6B you vs friend · 7A this week's muscles (only when shared) · 9A badges
//   8A "What I share" switch list · invite (link + QR, up to 20 people) · block / report / leave.
// One visual, one number and at most one short line per card.

private struct IDBox: Identifiable { let id: UUID }

/// Face, else a coloured initial.
struct ChallengeAvatar: View {
    let person: ChallengePerson
    var size: CGFloat = 40
    var myPicture: UIImage? = nil
    @State private var service = ChallengeService.shared

    var body: some View {
        let img = person.isMe ? myPicture : service.photos[person.id]
        Group {
            if let img {
                CrewFill(image: img)
            } else {
                Text(person.initial)
                    .font(.pulse(size: max(13, size * 0.42), weight: .bold))
                    .foregroundColor(Pulse.onFill)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(person.color)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityLabel(person.isMe ? NCopy.t("You", "Sən") : person.name)
    }
}

private func sportBadge(_ s: ChallengeSport, size: CGFloat = 40) -> some View {
    Image(systemName: s.icon)
        .font(.system(size: size * 0.48, weight: .semibold))
        .foregroundColor(s.color)
        .frame(width: size, height: size)
        .background(s.color.opacity(0.18), in: RoundedRectangle(cornerRadius: size * 0.3))
        .accessibilityHidden(true)
}

// MARK: - 11A · Home carousel

struct ChallengeCarousel: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState
    @State private var service = ChallengeService.shared
    @State private var page: Int? = 0
    @State private var open: IDBox? = nil
    @State private var showNew = false
    @State private var myPicture: UIImage? = nil
    @State private var crew = CrewService.shared
    @State private var showCrewInvite = false

    var body: some View {
        let list = service.sorted
        VStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    // Dec 30 (Emin: "Gym Duo disappeared" in the last build): Gym Duo is its own card on Home
                    // again (PulseDashboard, above this carousel), so it can never be lost inside the swipe row.
                    // Page 0 is now the first group challenge.
                    ForEach(Array(list.enumerated()), id: \.element.id) { i, c in
                        ChallengeHomeCard(challenge: c, myPicture: myPicture) { open = IDBox(id: c.id) }
                            .containerRelativeFrame(.horizontal)
                            .id(i)
                    }
                    if service.isSignedIn {
                        NewChallengeCard { showNew = true }
                            .containerRelativeFrame(.horizontal)
                            .id(list.count)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $page)
            // Dec 30 (Emin, "Məşq yoldaşı: Birləşdir"): the Gym Duo invite that waits for a friend sits here as one row.
            if !list.isEmpty && crew.crew != nil && crew.people.count < 2 {
                Button { Haptics.select(); showCrewInvite = true } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "person.badge.clock").font(.pulse(size: 15, weight: .semibold))
                            .foregroundColor(Pulse.textSecondary)
                        Text(verbatim: BW.t("Waiting for your friend to join"))
                            .font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary).lineLimit(1).minimumScaleFactor(0.85)
                        Spacer(minLength: 8)
                        Text(verbatim: NCopy.t("Invite again", "Yenidən dəvət et"))
                            .font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.energy)
                    }
                    .padding(.horizontal, 16).frame(minHeight: 44)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Pulse.surfaceFallback))
                }
                .buttonStyle(.plain)
            }
            let pages = list.count + (service.isSignedIn ? 1 : 0)
            if pages > 1 {
                HStack(spacing: 6) {
                    ForEach(0..<pages, id: \.self) { i in
                        Circle().fill(i == (page ?? 0) ? Pulse.textPrimary : Pulse.textDisabled)
                            .frame(width: 7, height: 7)
                    }
                }
                .accessibilityHidden(true)
            }
        }
        .task {
            myPicture = myCrewPicture(modelContext).map { CrewPhotoStore.portrait($0) ?? $0 }
            await service.refresh(context: modelContext)
        }
        .sheet(item: $open) { box in ChallengeDetailView(challengeId: box.id, myPicture: myPicture) }
        .sheet(isPresented: $showNew) { NewChallengeSheet(defaultName: appState.profile.name) }
        .sheet(isPresented: $showCrewInvite) { CrewInviteSheet() }
        .sheet(isPresented: Binding(get: { service.pendingJoin != nil }, set: { if !$0 { service.pendingJoin = nil } })) {
            if let p = service.pendingJoin { ChallengeJoinSheet(challengeId: p.challengeId, code: p.code, defaultName: appState.profile.name) }
        }
    }
}

struct ChallengeHomeCard: View {
    let challenge: Challenge
    var myPicture: UIImage? = nil
    let onOpen: () -> Void

    var body: some View {
        let c = challenge
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    sportBadge(c.sport, size: 36)
                    Text("\(c.sport.title) · \(c.people.count)")
                        .font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary).lineLimit(1)
                    Spacer()
                    if let me = c.me, c.kind != .relay {
                        Label("\(c.rank(of: me))/\(c.people.count)", systemImage: "trophy.fill")
                            .font(.pulse(size: 13, weight: .semibold)).foregroundColor(c.rank(of: me) == 1 ? Pulse.positive : Pulse.textSecondary)
                    }
                }
                middle(c)
                Text(c.isOver ? NCopy.t("Finished", "Bitdi") : NCopy.f("%ld days left", "%ld gün qalıb", c.daysLeft))
                    .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Pulse.Spacing.md)
            .background(LinearGradient(colors: [c.sport.color.opacity(0.22), Pulse.surface], startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: Pulse.Radius.lg))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private func middle(_ c: Challenge) -> some View {
        switch c.kind {
        case .relay:
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(c.relayLength)").font(.pulse(size: 38, weight: .bold)).foregroundColor(Pulse.textPrimary).monospacedDigit()
                Text(NCopy.t("day chain", "günlük zəncir")).font(.pulse(size: 15)).foregroundColor(Pulse.textSecondary)
            }
        case .teams:
            let a = c.teamTotal(0), b = c.teamTotal(1)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(c.metric.format(a)).foregroundColor(Pulse.energyText)
                    Spacer()
                    Text(c.metric.format(b)).foregroundColor(Pulse.hydrationText)
                }
                .font(.pulse(size: 22, weight: .bold)).monospacedDigit()
                TeamTugBar(a: a, b: b).frame(height: 10)
            }
        case .race:
            let leader = c.ranked.first
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(c.metric.format(c.me?.value(over: c.dayKeys) ?? 0)).font(.pulse(size: 32, weight: .bold)).foregroundColor(Pulse.textPrimary).monospacedDigit()
                    Text("/ \(c.metric.withUnit(c.row.target))").font(.pulse(size: 15)).foregroundColor(Pulse.textSecondary)
                }
                FinishLineMini(challenge: c, leader: leader, myPicture: myPicture).frame(height: 30)
            }
        }
    }
}

private struct NewChallengeCard: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: 10) {
                Image(systemName: "plus").font(.system(size: 26, weight: .bold)).foregroundColor(Pulse.energy)
                    .frame(width: 56, height: 56).background(Pulse.energy.opacity(0.16), in: Circle())
                Text(NCopy.t("New challenge", "Yeni yarış")).font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                Text(NCopy.t("Walking, swimming, gym and more", "Gəzinti, üzgüçülük, zal və daha çox"))
                    .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
            }
            .frame(maxWidth: .infinity, minHeight: 150)
            .pulseSurface()
        }
        .buttonStyle(.plain)
    }
}

/// One line with faces moving to the flag (the card version of 2B).
private struct FinishLineMini: View {
    let challenge: Challenge
    let leader: ChallengePerson?
    var myPicture: UIImage? = nil

    var body: some View {
        GeometryReader { geo in
            let keys = challenge.dayKeys, target = max(1, challenge.row.target)
            let show = Array(challenge.ranked.prefix(3)) + (challenge.ranked.prefix(3).contains(where: { $0.isMe }) ? [] : (challenge.me.map { [$0] } ?? []))
            ZStack(alignment: .leading) {
                Capsule().fill(Pulse.textDisabled.opacity(0.35)).frame(height: 4)
                Image(systemName: "flag.checkered").font(.system(size: 16)).foregroundColor(Pulse.textSecondary)
                    .position(x: geo.size.width - 10, y: geo.size.height / 2)
                ForEach(show.reversed()) { p in
                    let f = min(1, p.value(over: keys) / target)
                    ChallengeAvatar(person: p, size: 26, myPicture: myPicture)
                        .overlay(Circle().stroke(Pulse.surface, lineWidth: 2))
                        .position(x: 13 + f * max(1, geo.size.width - 46), y: geo.size.height / 2)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private struct TeamTugBar: View {
    let a: Double
    let b: Double
    var body: some View {
        GeometryReader { geo in
            let total = max(1, a + b), w = geo.size.width * (a + b == 0 ? 0.5 : a / total)
            HStack(spacing: 0) {
                Rectangle().fill(Pulse.energy).frame(width: w)
                Rectangle().fill(Pulse.hydration)
            }
            .clipShape(Capsule())
        }
        .accessibilityHidden(true)
    }
}

// MARK: - 1A sport tiles + 2B / 4B / 12B kind: create

struct NewChallengeSheet: View {
    let defaultName: String
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var service = ChallengeService.shared
    @State private var sport: ChallengeSport = .walk
    @State private var metric: ChallengeMetric = .steps
    @State private var kind: ChallengeKind = .race
    @State private var target: Double = ChallengeMetric.steps.defaultTarget
    @State private var length = 30
    @State private var relayDays = 14
    @State private var busy = false
    @State private var error: String? = nil
    @State private var made: (id: UUID, code: String)? = nil

    private let lengths = [7, 14, 30]

    var body: some View {
        NavigationStack {
            ScrollView {
                if let made {
                    VStack(spacing: 16) {
                        sportBadge(sport, size: 64)
                        Text(NCopy.t("Invite your friends", "Dostlarını dəvət et")).font(.pulse(size: 22, weight: .bold)).foregroundColor(Pulse.textPrimary)
                        ChallengeInviteContent(link: service.inviteLink(challengeId: made.id, code: made.code))
                    }
                    .padding(Pulse.Spacing.md)
                } else {
                    form
                }
            }
            .background(Pulse.canvas)
            .navigationTitle(NCopy.t("New challenge", "Yeni yarış"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(made == nil ? NCopy.t("Cancel", "Ləğv et") : NCopy.t("Done", "Hazır")) { dismiss() }
                }
            }
        }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 18) {
            // 1A: tiles
            Text(NCopy.t("What do we race in?", "Nədə yarışırıq?")).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textSecondary)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(ChallengeSport.allCases) { s in
                    Button {
                        sport = s
                        metric = s.metrics.first ?? .minutes
                        target = metric.defaultTarget
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: s.icon).font(.system(size: 26, weight: .semibold)).foregroundColor(s.color)
                            Text(s.title).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                                .lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity, minHeight: 84)
                        .background(Pulse.surface, in: RoundedRectangle(cornerRadius: 16))
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(sport == s ? s.color : .clear, lineWidth: 2))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(sport == s ? .isSelected : [])
                }
            }
            if sport.metrics.count > 1 {
                chips(sport.metrics.map { ($0.rawValue, $0.title) }, selected: metric.rawValue) { raw in
                    if let m = ChallengeMetric(rawValue: raw) { metric = m; target = m.defaultTarget }
                }
            }

            // 2B finish line / 4B teams / 12B relay
            Text(NCopy.t("How do we race?", "Necə yarışırıq?")).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textSecondary)
            Picker("", selection: $kind) {
                ForEach(ChallengeKind.allCases) { k in Text(k.title).tag(k) }
            }
            .pickerStyle(.segmented)
            Label(kind.line, systemImage: kind.icon).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)

            if kind == .relay {
                stepper(value: "\(relayDays)", unit: NCopy.t("days in a row", "gün ardıcıl"),
                        minus: { relayDays = max(3, relayDays - 1) }, plus: { relayDays = min(length, relayDays + 1) })
            } else {
                stepper(value: metric.format(target), unit: metric.unit,
                        minus: { target = max(metric.targetStep, target - metric.targetStep) },
                        plus: { target = min(100_000_000, target + metric.targetStep) })
            }
            chips(lengths.map { ("\($0)", NCopy.f("%ld days", "%ld gün", $0)) }, selected: "\(length)") { raw in
                length = Int(raw) ?? 30
                relayDays = min(relayDays, length)
            }

            if let error { Text(error).font(.pulse(size: 13)).foregroundColor(Pulse.criticalText) }
            Button {
                Task { await create() }
            } label: {
                Group {
                    if busy { ProgressView().tint(Pulse.onFill) }
                    else { Text(NCopy.t("Start and invite", "Başla və dəvət et")) }
                }
                .font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.onFill)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Pulse.energy, in: RoundedRectangle(cornerRadius: 16))
            }
            .buttonStyle(.plain)
            .disabled(busy)
            Text(NCopy.t("Up to 20 people · hand-typed workouts don't count", "20 nəfərə qədər · əllə yazılan məşq sayılmır"))
                .font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary).frame(maxWidth: .infinity)
        }
        .padding(Pulse.Spacing.md)
    }

    private func create() async {
        busy = true
        error = nil
        defer { busy = false }
        do {
            made = try await service.create(sport: sport, metric: metric, kind: kind,
                                            target: kind == .relay ? Double(relayDays) : target,
                                            days: length, myName: defaultName, context: modelContext)
        } catch {
            self.error = ServerProblem.text(for: error, action: ("Couldn't start it.", "Başlamadı."))
        }
    }

    private func chips(_ items: [(String, String)], selected: String, pick: @escaping (String) -> Void) -> some View {
        HStack(spacing: 8) {
            ForEach(items.indices, id: \.self) { i in
                let raw = items[i].0, title = items[i].1
                Button { pick(raw) } label: {
                    Text(title).font(.pulse(size: 14, weight: .semibold))
                        .foregroundColor(selected == raw ? Pulse.onFill : Pulse.textSecondary)
                        .padding(.horizontal, 14).frame(minHeight: 44)
                        .background(selected == raw ? Pulse.energy : Pulse.surface, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func stepper(value: String, unit: String, minus: @escaping () -> Void, plus: @escaping () -> Void) -> some View {
        HStack {
            Button(action: minus) {
                Image(systemName: "minus").font(.system(size: 20, weight: .bold)).frame(width: 52, height: 52)
                    .background(Pulse.surfaceElevated, in: RoundedRectangle(cornerRadius: 14))
            }
            .accessibilityLabel(NCopy.t("Less", "Azalt"))
            Spacer()
            VStack(spacing: 2) {
                Text(value).font(.pulse(size: 28, weight: .bold)).foregroundColor(Pulse.textPrimary).monospacedDigit()
                Text(unit).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
            }
            Spacer()
            Button(action: plus) {
                Image(systemName: "plus").font(.system(size: 20, weight: .bold)).frame(width: 52, height: 52)
                    .background(Pulse.surfaceElevated, in: RoundedRectangle(cornerRadius: 14))
            }
            .accessibilityLabel(NCopy.t("More", "Artır"))
        }
        .foregroundColor(Pulse.textPrimary)
        .padding(6)
        .background(Pulse.surface, in: RoundedRectangle(cornerRadius: 18))
    }
}

// MARK: - Invite and join

struct ChallengeInviteContent: View {
    let link: URL
    var body: some View {
        VStack(spacing: 14) {
            Text(NCopy.t("Up to 20 people · link works 7 days", "20 nəfərə qədər · link 7 gün işləyir"))
                .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
            if let qr = Self.qr(link.absoluteString) {
                Image(uiImage: qr).interpolation(.none).resizable().scaledToFit()
                    .frame(width: 180, height: 180).padding(12)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 16))
                    .accessibilityLabel(NCopy.t("Invite QR code", "Dəvət QR kodu"))
            }
            ShareLink(item: link, message: Text(NCopy.t("Join my challenge on Paya:", "Paya-da yarışıma qoşul:"))) {
                Text(NCopy.t("Share the link", "Linki paylaş")).font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.onFill)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(Pulse.energy, in: RoundedRectangle(cornerRadius: 16))
            }
        }
        .frame(maxWidth: .infinity)
    }

    static func qr(_ s: String) -> UIImage? {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(s.utf8)
        guard let out = f.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)),
              let cg = CIContext().createCGImage(out, from: out.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

struct ChallengeInviteSheet: View {
    let challenge: Challenge
    @Environment(\.dismiss) private var dismiss
    @State private var link: URL? = nil
    @State private var failure: String? = nil

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                sportBadge(challenge.sport, size: 56)
                if let link { ChallengeInviteContent(link: link) }
                else if let failure { Text(failure).font(.pulse(size: 15)).foregroundColor(Pulse.textSecondary).multilineTextAlignment(.center) }
                else { ProgressView() }
                Spacer()
            }
            .padding(Pulse.Spacing.md)
            .background(Pulse.canvas)
            .navigationTitle(NCopy.t("Invite", "Dəvət et"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(NCopy.t("Done", "Hazır")) { dismiss() } } }
        }
        .task {
            do {
                let code = try await ChallengeService.shared.newInvite(challengeId: challenge.id)
                link = ChallengeService.shared.inviteLink(challengeId: challenge.id, code: code)
            } catch {
                failure = ServerProblem.text(for: error, action: ("Couldn't make a link.", "Link alınmadı."))
            }
        }
    }
}

struct ChallengeJoinSheet: View {
    let challengeId: UUID
    let code: String
    let defaultName: String
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var busy = false
    @State private var error: String? = nil

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "flag.checkered").font(.system(size: 44, weight: .semibold)).foregroundColor(Pulse.energy)
                .frame(width: 88, height: 88).background(Pulse.energy.opacity(0.16), in: Circle())
            Text(NCopy.t("Join the challenge", "Yarışa qoşul")).font(.pulse(size: 24, weight: .bold)).foregroundColor(Pulse.textPrimary)
            Text(code).font(.system(size: 22, weight: .semibold, design: .monospaced)).foregroundColor(Pulse.textSecondary)
                .accessibilityLabel(NCopy.t("Invite code", "Dəvət kodu"))
            Text(NCopy.t("Friends see your name and score", "Dostlar adını və xalını görür"))
                .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
            if let error { Text(error).font(.pulse(size: 13)).foregroundColor(Pulse.criticalText) }
            Button {
                Task {
                    busy = true
                    defer { busy = false }
                    do {
                        try await ChallengeService.shared.join(challengeId: challengeId, code: code, myName: defaultName, context: modelContext)
                        dismiss()
                    } catch {
                        // Dec 27: say the real cause; "no longer valid" only when the server gave no other reason.
                        self.error = ServerProblem.kind(of: error) == .other
                            ? NCopy.t("This invite is no longer valid. Ask for a new link.", "Bu dəvət artıq keçərli deyil. Yeni link istə.")
                            : ServerProblem.text(for: error, action: ("Couldn't join.", "Qoşulmaq alınmadı."))
                    }
                }
            } label: {
                Group { if busy { ProgressView().tint(Pulse.onFill) } else { Text(NCopy.t("Join", "Qoşul")) } }
                    .font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.onFill)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Pulse.energy, in: RoundedRectangle(cornerRadius: 16))
            }
            .buttonStyle(.plain)
            .disabled(busy)
            Button(NCopy.t("Not now", "İndi yox")) { dismiss() }.font(.pulse(size: 15)).frame(minHeight: 44)
        }
        .padding(24)
        .presentationDetents([.medium])
    }
}

// MARK: - Detail

struct ChallengeDetailView: View {
    let challengeId: UUID
    var myPicture: UIImage? = nil
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var service = ChallengeService.shared
    @State private var badges = ChallengeBadges.shared
    @State private var friendId: UUID? = nil
    @State private var showInvite = false
    @State private var showShare = false
    @State private var showBadges = false
    @State private var confirmLeave = false
    @State private var toBlock: ChallengePerson? = nil
    @State private var toast: String? = nil

    var body: some View {
        NavigationStack {
            ScrollView {
                if let c = service.challenge(challengeId) {
                    VStack(spacing: 14) {
                        header(c)
                        switch c.kind {
                        case .race: FinishLineCard(challenge: c, myPicture: myPicture)
                        case .teams: TeamCard(challenge: c, myPicture: myPicture) { t in Task { await service.setTeam(c, team: t, context: modelContext) } }
                        case .relay: RelayCard(challenge: c, myPicture: myPicture) { Task { await takeBaton(c) } }
                        }
                        PodiumCard(challenge: c, myPicture: myPicture,
                                   onClap: { p in Task { await service.clap(c, p) } },
                                   onBlock: { p in toBlock = p },
                                   onReport: { p in Task { await service.report(p, reason: nil); flash(NCopy.t("Report sent", "Şikayət göndərildi")) } })
                        if c.people.count > 1 {
                            VersusCard(challenge: c, friendId: $friendId, myPicture: myPicture) { p in
                                Task { await service.clap(c, p); flash(NCopy.t("Clap sent", "Alqış göndərildi")) }
                            }
                            MusclesCard(challenge: c, friendId: friendId ?? c.people.first(where: { !$0.isMe })?.id)
                        }
                        actions(c)
                    }
                    .padding(Pulse.Spacing.md)
                } else if service.loading {
                    ProgressView().padding(40)
                } else {
                    Text(service.lastError ?? NCopy.t("This challenge is gone.", "Bu yarış artıq yoxdur."))
                        .font(.pulse(size: 15)).foregroundColor(Pulse.textSecondary).padding(40)
                }
            }
            .background(Pulse.canvas)
            .overlay(alignment: .top) {
                if let toast {
                    Text(toast).font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                        .padding(.horizontal, 14).padding(.vertical, 8).background(Pulse.surfaceElevated, in: Capsule()).padding(.top, 8)
                }
            }
            .refreshable { await service.refresh(context: modelContext, force: true) }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(NCopy.t("Done", "Hazır")) { dismiss() } } }
            .sheet(isPresented: $showInvite) { if let c = service.challenge(challengeId) { ChallengeInviteSheet(challenge: c) } }
            .sheet(isPresented: $showShare) { if let c = service.challenge(challengeId) { ChallengeSharingSheet(challenge: c) } }
            .sheet(isPresented: $showBadges) { ChallengeBadgesSheet() }
            .confirmationDialog(NCopy.t("Leave this challenge?", "Bu yarışdan çıxırsan?"), isPresented: $confirmLeave, titleVisibility: .visible) {
                Button(NCopy.t("Leave", "Çıx"), role: .destructive) {
                    if let c = service.challenge(challengeId) { Task { await service.leave(c); dismiss() } }
                }
            }
            .confirmationDialog(NCopy.t("Block this person?", "Bu adamı bloklayırsan?"),
                                isPresented: Binding(get: { toBlock != nil }, set: { if !$0 { toBlock = nil } }), titleVisibility: .visible) {
                Button(NCopy.t("Block", "Blokla"), role: .destructive) {
                    if let p = toBlock { Task { await service.block(p, context: modelContext) } }
                    toBlock = nil
                }
            } message: {
                Text(NCopy.t("You won't see each other in any challenge or crew.", "Heç bir yarışda və komandada bir-birinizi görməyəcəksiniz."))
            }
        }
        .task { await service.refresh(context: modelContext, force: true) }
    }

    private func flash(_ s: String) {
        toast = s
        Task { try? await Task.sleep(for: .seconds(1.6)); toast = nil }
    }

    private func takeBaton(_ c: Challenge) async {
        let ok = await service.takeBaton(c)
        flash(ok ? NCopy.t("Today is yours", "Bu gün səndədir") : NCopy.t("Someone already took today", "Bu günü artıq kimsə götürüb"))
    }

    private func header(_ c: Challenge) -> some View {
        HStack(spacing: 12) {
            sportBadge(c.sport, size: 52)
            VStack(alignment: .leading, spacing: 2) {
                Text(c.sport.title).font(.pulse(size: 22, weight: .bold)).foregroundColor(Pulse.textPrimary)
                Text(c.kind == .relay ? NCopy.f("%ld days in a row", "%ld gün ardıcıl", Int(c.row.target))
                                      : "\(c.metric.title) · \(c.metric.withUnit(c.row.target))")
                    .font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
            }
            Spacer()
            Text(c.isOver ? NCopy.t("Finished", "Bitdi") : NCopy.f("%ld days", "%ld gün", c.daysLeft))
                .font(.pulse(size: 13, weight: .semibold)).foregroundColor(c.isOver ? Pulse.positive : Pulse.textSecondary)
                .padding(.horizontal, 10).padding(.vertical, 6).background(Pulse.surface, in: Capsule())
        }
    }

    private func actions(_ c: Challenge) -> some View {
        VStack(spacing: 10) {
            Button { showBadges = true; badges.markSeen() } label: {
                HStack {
                    Image(systemName: "medal.fill").foregroundColor(Pulse.nutrition)
                    Text(NCopy.t("Badges", "Nişanlar")).foregroundColor(Pulse.textPrimary)
                    if !badges.fresh.isEmpty { Circle().fill(Pulse.energy).frame(width: 8, height: 8) }
                    Spacer()
                    Text("\(badges.count)/\(ChallengeBadges.all.count)").foregroundColor(Pulse.textSecondary).monospacedDigit()
                }
                .font(.pulse(size: 16, weight: .semibold)).frame(minHeight: 48).padding(.horizontal, 14)
                .background(Pulse.surface, in: RoundedRectangle(cornerRadius: 16))
            }
            .buttonStyle(.plain)
            HStack(spacing: 10) {
                Button { showInvite = true } label: { pill(NCopy.t("Invite", "Dəvət et"), "person.badge.plus") }.buttonStyle(.plain)
                Button { showShare = true } label: { pill(NCopy.t("What I share", "Nə paylaşıram"), "eye") }.buttonStyle(.plain)
            }
            Button(role: .destructive) { confirmLeave = true } label: {
                Text(NCopy.t("Leave the challenge", "Yarışdan çıx")).font(.pulse(size: 15)).frame(maxWidth: .infinity, minHeight: 44)
            }
        }
    }

    private func pill(_ t: String, _ icon: String) -> some View {
        Label(t, systemImage: icon).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
            .frame(maxWidth: .infinity, minHeight: 48).background(Pulse.surface, in: RoundedRectangle(cornerRadius: 16))
    }
}

// MARK: 2B · finish line

private struct FinishLineCard: View {
    let challenge: Challenge
    var myPicture: UIImage? = nil

    var body: some View {
        let c = challenge, keys = c.dayKeys, target = max(1, c.row.target)
        let ranked = c.ranked
        let lanes = Array(ranked.prefix(7)) + (ranked.prefix(7).contains(where: { $0.isMe }) ? [] : (c.me.map { [$0] } ?? []))
        let leaderValue = ranked.first?.value(over: keys) ?? 0
        let mine = c.me?.value(over: keys) ?? 0
        VStack(alignment: .leading, spacing: 10) {
            ForEach(lanes) { p in
                let f = min(1, p.value(over: keys) / target)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Rectangle().fill(Pulse.textDisabled.opacity(0.4)).frame(height: 2).offset(y: 18)
                        Image(systemName: "flag.checkered").font(.system(size: 16)).foregroundColor(Pulse.textSecondary)
                            .position(x: geo.size.width - 10, y: 18)
                        ChallengeAvatar(person: p, size: 34, myPicture: myPicture)
                            .overlay(Circle().stroke(p.isMe ? Pulse.energy : .clear, lineWidth: 2))
                            .position(x: 17 + f * max(1, geo.size.width - 54), y: 18)
                    }
                }
                .frame(height: 38)
                .accessibilityElement()
                .accessibilityLabel("\(p.isMe ? NCopy.t("You", "Sən") : p.name), \(c.metric.withUnit(p.value(over: keys)))")
            }
            HStack {
                Text(mine >= leaderValue ? NCopy.t("To the finish", "Finişə qalıb") : NCopy.t("Behind the leader", "Liderdən geri"))
                    .font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
                Spacer()
                Text(c.metric.withUnit(mine >= leaderValue ? max(0, target - mine) : leaderValue - mine))
                    .font(.pulse(size: 22, weight: .bold)).foregroundColor(Pulse.textPrimary).monospacedDigit()
            }
        }
        .pulseSurface()
    }
}

// MARK: 4B · team vs team

private struct TeamCard: View {
    let challenge: Challenge
    var myPicture: UIImage? = nil
    let onSwitch: (Int) -> Void

    var body: some View {
        let c = challenge, keys = c.dayKeys
        let a = c.teamTotal(0), b = c.teamTotal(1)
        VStack(spacing: 12) {
            HStack {
                Text(c.metric.format(a)).foregroundColor(Pulse.energyText)
                Spacer()
                Image(systemName: "flag.checkered").foregroundColor(Pulse.textSecondary)
                Text(c.metric.withUnit(c.row.target)).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                Spacer()
                Text(c.metric.format(b)).foregroundColor(Pulse.hydrationText)
            }
            .font(.pulse(size: 26, weight: .bold)).monospacedDigit()
            TeamTugBar(a: a, b: b).frame(height: 14)
            HStack(alignment: .top, spacing: 10) {
                ForEach([0, 1], id: \.self) { t in
                    let color = t == 0 ? Pulse.energy : Pulse.hydration
                    VStack(alignment: .leading, spacing: 8) {
                        Text(t == 0 ? NCopy.t("Orange", "Narıncı") : NCopy.t("Blue", "Mavi"))
                            .font(.pulse(size: 15, weight: .bold)).foregroundColor(t == 0 ? Pulse.energyText : Pulse.hydrationText)
                        ForEach(c.people.filter { $0.team == t }.sorted { $0.value(over: keys) > $1.value(over: keys) }) { p in
                            HStack(spacing: 8) {
                                ChallengeAvatar(person: p, size: 28, myPicture: myPicture)
                                Text(p.isMe ? NCopy.t("You", "Sən") : p.name).font(.pulse(size: 14)).foregroundColor(Pulse.textPrimary).lineLimit(1)
                                Spacer(minLength: 4)
                                Text(c.metric.format(p.value(over: keys))).font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.textPrimary).monospacedDigit()
                            }
                        }
                        if let me = c.me, me.team != t {
                            Button { onSwitch(t) } label: {
                                Text(NCopy.t("Move here", "Bura keç")).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                                    .frame(maxWidth: .infinity, minHeight: 44).background(color.opacity(0.18), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .background(color.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
                }
            }
        }
        .pulseSurface()
    }
}

// MARK: 12B · relay chain

private struct RelayCard: View {
    let challenge: Challenge
    var myPicture: UIImage? = nil
    let onTake: () -> Void

    var body: some View {
        let c = challenge
        let week = Array(c.dayKeys.suffix(7))
        let today = CrewDay.key(.now)
        VStack(spacing: 14) {
            HStack(spacing: 0) {
                ForEach(Array(week.enumerated()), id: \.element) { i, day in
                    if i > 0 {
                        let joined = c.carrier(of: day) != nil && c.carrier(of: week[i - 1]) != nil
                        Rectangle().fill(joined ? Pulse.energy : Pulse.textDisabled.opacity(0.4)).frame(height: joined ? 4 : 2)
                    }
                    VStack(spacing: 4) {
                        if let p = c.carrier(of: day) {
                            ChallengeAvatar(person: p, size: 34, myPicture: myPicture)
                        } else {
                            Image(systemName: day == today ? "questionmark" : "xmark")
                                .font(.system(size: 13, weight: .bold)).foregroundColor(Pulse.textTertiary)
                                .frame(width: 34, height: 34).background(Pulse.surfaceElevated, in: Circle())
                        }
                        Text(Self.weekday(day)).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                    }
                }
            }
            VStack(spacing: 2) {
                Text("\(c.relayLength)").font(.pulse(size: 44, weight: .bold)).foregroundColor(Pulse.textPrimary).monospacedDigit()
                Text(NCopy.f("day chain · goal %ld", "gün zəncir · hədəf %ld", Int(c.row.target))).font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
            }
            if let holder = c.batonHolder(of: today) {
                Text(holder.isMe ? NCopy.t("Today is yours", "Bu gün səndədir") : NCopy.f("%@ took today", "Bu günü %@ götürüb", holder.name))
                    .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.positive).frame(minHeight: 44)
            } else if !c.isOver {
                Button(action: onTake) {
                    Text(NCopy.t("I'll take today", "Bu günü mən götürürəm")).font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.onFill)
                        .frame(maxWidth: .infinity, minHeight: 50).background(Pulse.energy, in: RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain)
            }
        }
        .pulseSurface()
    }

    static func weekday(_ key: String) -> String {
        guard let d = CrewDay.date(key) else { return "" }
        let f = DateFormatter()
        f.locale = BW.locale
        f.dateFormat = "EEEEE"
        return f.string(from: d)
    }
}

// MARK: 5B · podium

private struct PodiumCard: View {
    let challenge: Challenge
    var myPicture: UIImage? = nil
    let onClap: (ChallengePerson) -> Void
    let onBlock: (ChallengePerson) -> Void
    let onReport: (ChallengePerson) -> Void

    var body: some View {
        let c = challenge, keys = c.dayKeys
        let ranked = c.kind == .relay ? c.people.sorted { $0.activeDays(over: keys) > $1.activeDays(over: keys) } : c.ranked
        let score: (ChallengePerson) -> String = { p in
            c.kind == .relay ? NCopy.f("%ld days", "%ld gün", p.activeDays(over: keys)) : c.metric.format(p.value(over: keys))
        }
        VStack(spacing: 12) {
            if ranked.count >= 2 {
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach([1, 0, 2], id: \.self) { i in
                        if i < ranked.count {
                            let p = ranked[i]
                            VStack(spacing: 6) {
                                ChallengeAvatar(person: p, size: i == 0 ? 60 : 46, myPicture: myPicture)
                                Text(p.isMe ? NCopy.t("You", "Sən") : p.name).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textPrimary).lineLimit(1)
                                Text(score(p)).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).monospacedDigit()
                                Text("\(i + 1)").font(.pulse(size: 24, weight: .heavy)).foregroundColor(Pulse.onFill)
                                    .frame(maxWidth: .infinity, minHeight: CGFloat([110, 80, 60][i]), alignment: .top).padding(.top, 8)
                                    .background(Self.medal[i], in: UnevenRoundedRectangle(topLeadingRadius: 12, topTrailingRadius: 12))
                            }
                            .frame(maxWidth: .infinity)
                            .contextMenu { menu(p) }
                        } else {
                            Color.clear.frame(maxWidth: .infinity)
                        }
                    }
                }
            }
            ForEach(Array(ranked.enumerated()).filter { $0.offset >= 3 }, id: \.element.id) { i, p in
                HStack(spacing: 10) {
                    Text("\(i + 1)").font(.pulse(size: 15, weight: .bold)).foregroundColor(Pulse.textSecondary).frame(width: 24)
                    ChallengeAvatar(person: p, size: 32, myPicture: myPicture)
                    Text(p.isMe ? NCopy.t("You", "Sən") : p.name).font(.pulse(size: 15)).foregroundColor(Pulse.textPrimary)
                    Spacer()
                    Text(score(p)).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary).monospacedDigit()
                }
                .frame(minHeight: 44)
                .padding(.horizontal, 6)
                .background(p.isMe ? Pulse.energy.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 12))
                .contextMenu { menu(p) }
            }
            if ranked.count < 2 {
                Text(NCopy.t("Waiting for friends to join", "Dostların qoşulmasını gözləyir")).font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
            }
        }
        .pulseSurface()
    }

    private static let medal: [Color] = [Color(crewHex: "FDE047"), Color(crewHex: "C0C7D1"), Color(crewHex: "D08B5B")]

    @ViewBuilder private func menu(_ p: ChallengePerson) -> some View {
        if !p.isMe {
            Button { onClap(p) } label: { Label(NCopy.t("Clap", "Alqışla"), systemImage: "hands.clap") }
            Button { onReport(p) } label: { Label(NCopy.t("Report", "Şikayət et"), systemImage: "exclamationmark.bubble") }
            Button(role: .destructive) { onBlock(p) } label: { Label(NCopy.t("Block", "Blokla"), systemImage: "hand.raised") }
        }
    }
}

// MARK: 6B · you vs friend

private struct VersusCard: View {
    let challenge: Challenge
    @Binding var friendId: UUID?
    var myPicture: UIImage? = nil
    let onClap: (ChallengePerson) -> Void
    @State private var service = ChallengeService.shared

    var body: some View {
        let c = challenge, keys = c.dayKeys
        let others = c.people.filter { !$0.isMe }
        if let me = c.me, let friend = others.first(where: { $0.id == friendId }) ?? others.first {
            let rows = VsRow.rows(c, me: me, friend: friend)
            VStack(spacing: 0) {
                HStack {
                    VStack(spacing: 4) { ChallengeAvatar(person: me, size: 52, myPicture: myPicture); Text(NCopy.t("You", "Sən")).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary) }
                    Spacer()
                    Text(NCopy.t("you vs friend", "sən — dost")).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                    Spacer()
                    VStack(spacing: 4) { ChallengeAvatar(person: friend, size: 52); Text(friend.name).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).lineLimit(1) }
                }
                .padding(.bottom, 8)
                ForEach(rows) { row in
                    if let a = row.mine, let b = row.theirs {   // a number shows only when both share it
                        HStack {
                            Text(row.format(a)).font(.pulse(size: 20, weight: .bold)).foregroundColor(a >= b ? Pulse.positive : Pulse.textPrimary).monospacedDigit()
                            Spacer()
                            Text(row.label).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                            Spacer()
                            Text(row.format(b)).font(.pulse(size: 20, weight: .bold)).foregroundColor(b > a ? Pulse.positive : Pulse.textPrimary).monospacedDigit()
                        }
                        .frame(minHeight: 48)
                        Divider().opacity(0.4)
                    }
                }
                HStack(spacing: 10) {
                    if others.count > 1 {
                        Button {
                            let i = others.firstIndex(where: { $0.id == friend.id }) ?? 0
                            friendId = others[(i + 1) % others.count].id
                        } label: {
                            Text(NCopy.t("Another friend", "Başqa dost")).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                                .frame(maxWidth: .infinity, minHeight: 48).background(Pulse.surfaceElevated, in: RoundedRectangle(cornerRadius: 14))
                        }
                        .buttonStyle(.plain)
                    }
                    let clapped = service.hasClapped(c, friend)
                    Button { if !clapped { onClap(friend) } } label: {
                        Label(clapped ? NCopy.t("Clapped", "Alqışladın") : NCopy.t("Clap", "Alqışla"), systemImage: "hands.clap.fill")
                            .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.onFill)
                            .frame(maxWidth: .infinity, minHeight: 48).background(clapped ? Pulse.positive : Pulse.energy, in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 12)
            }
            .pulseSurface()
            .onAppear { if friendId == nil { friendId = friend.id } }
        }
    }
}

/// One line of 6B. nil = that person doesn't share this number (8A), so the line is left out.
private struct VsRow: Identifiable {
    let id: Int
    let label: String
    let mine: Double?
    let theirs: Double?
    let format: (Double) -> String

    static func rows(_ c: Challenge, me: ChallengePerson, friend: ChallengePerson) -> [VsRow] {
        let keys = c.dayKeys
        let week = Array(keys.suffix(7))
        let n = Double(max(1, week.count))
        var out: [VsRow] = []
        out.append(VsRow(id: 0, label: c.metric.title, mine: me.value(over: keys), theirs: friend.value(over: keys), format: { c.metric.format($0) }))
        out.append(VsRow(id: 1, label: NCopy.t("Active days", "Aktiv gün"), mine: Double(me.activeDays(over: keys)),
                         theirs: Double(friend.activeDays(over: keys)), format: { String(Int($0)) }))
        out.append(VsRow(id: 2, label: NCopy.t("Streak", "Seriya"), mine: Double(me.streak(endingAt: keys)),
                         theirs: Double(friend.streak(endingAt: keys)), format: { String(Int($0)) }))
        let mySteps = me.extra(\.steps, over: week).map { Double($0) / n }
        let theirSteps = friend.extra(\.steps, over: week).map { Double($0) / n }
        out.append(VsRow(id: 3, label: NCopy.t("Steps / day", "Addım / gün"), mine: mySteps, theirs: theirSteps, format: { ChallengeMetric.steps.format($0) }))
        out.append(VsRow(id: 4, label: NCopy.t("km · 7 days", "km · 7 gün"), mine: me.distance(over: week), theirs: friend.distance(over: week),
                         format: { ChallengeMetric.km.format($0) }))
        let myMin = me.extra(\.minutes, over: week).map { Double($0) }
        let theirMin = friend.extra(\.minutes, over: week).map { Double($0) }
        out.append(VsRow(id: 5, label: NCopy.t("Active min · 7 days", "Aktiv dəq · 7 gün"), mine: myMin, theirs: theirMin, format: { String(Int($0)) }))
        if c.sport == .gym {
            let mySets = me.sharesDetails ? me.extra(\.sets, over: week).map { Double($0) } : nil
            let theirSets = friend.sharesDetails ? friend.extra(\.sets, over: week).map { Double($0) } : nil
            out.append(VsRow(id: 6, label: NCopy.t("Sets · 7 days", "Set · 7 gün"), mine: mySets, theirs: theirSets, format: { String(Int($0)) }))
        }
        return out
    }
}

// MARK: 7A · this week's muscles (with permission)

private struct MusclesCard: View {
    let challenge: Challenge
    let friendId: UUID?

    var body: some View {
        if let friend = challenge.people.first(where: { $0.id == friendId }) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    ChallengeAvatar(person: friend, size: 28)
                    Text(NCopy.t("This week's muscles", "Bu həftənin əzələləri")).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    Spacer()
                    Text(friend.sharesMuscles ? NCopy.f("%ld muscles", "%ld əzələ", friend.muscles.count) : NCopy.t("hidden", "gizli"))
                        .font(.pulse(size: 13, weight: .semibold))
                        .foregroundColor(friend.sharesMuscles ? Pulse.positive : Pulse.textSecondary)
                }
                if friend.sharesMuscles && !friend.muscles.isEmpty {
                    MuscleMapPro(intensity: friend.muscles, figureHeight: 190)
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "lock.fill").font(.system(size: 28)).foregroundColor(Pulse.textTertiary)
                        Text(friend.sharesMuscles ? NCopy.f("%@ hasn't trained this week", "%@ bu həftə məşq etməyib", friend.name)
                                                  : NCopy.f("%@ hasn't shared this", "%@ paylaşmayıb", friend.name))
                            .font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 140)
                }
            }
            .pulseSurface()
        }
    }
}

// MARK: 8A · what I share

struct ChallengeSharingSheet: View {
    let challenge: Challenge
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var numbers = true
    @State private var details = false
    @State private var muscles = false
    @State private var photo = CrewPhotoStore.shared.shareOn
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    always(NCopy.t("Name", "Ad"))
                    always(NCopy.t("Active days and score", "Aktiv günlər və xal"))
                    Toggle(NCopy.t("My photo", "Mənim şəklim"), isOn: $photo)
                    Toggle(NCopy.t("Numbers (steps, km, minutes)", "Rəqəmlər (addım, km, dəqiqə)"), isOn: $numbers)
                    Toggle(NCopy.t("Volume and sets", "Qaldırılan çəki və set"), isOn: $details)
                    Toggle(NCopy.t("Body map", "Bədən xəritəsi"), isOn: $muscles)
                } footer: {
                    Text(NCopy.t("Only for this challenge, change it any time. Set weights and routes are never shared. My photo is the same switch as in Gym Duo.",
                                 "Yalnız bu yarış üçün, istənilən an dəyiş. Set çəkisi və marşrut heç vaxt paylaşılmır. Mənim şəklim Məşq yoldaşındakı ilə eyni açardır."))
                }
            }
            .font(.pulse(size: 16))
            .tint(Pulse.positive)
            .navigationTitle(NCopy.t("What I share", "Nə paylaşıram"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(NCopy.t("Done", "Hazır")) { dismiss() } } }
        }
        .onAppear {
            if let me = challenge.me {
                numbers = me.sharesNumbers
                details = me.sharesDetails
                muscles = me.sharesMuscles
            }
            loaded = true
        }
        .onChange(of: numbers) { _, _ in save() }
        .onChange(of: details) { _, _ in save() }
        .onChange(of: muscles) { _, _ in save() }
        .onChange(of: photo) { _, on in
            guard loaded else { return }
            let pic = myCrewPicture(modelContext)
            Task { await CrewPhotoStore.shared.setShare(on, myPicture: pic) }
        }
    }

    private func save() {
        guard loaded else { return }
        if let me = challenge.me, me.sharesNumbers == numbers, me.sharesDetails == details, me.sharesMuscles == muscles { return }
        let (n, d, m) = (numbers, details, muscles)
        Task { await ChallengeService.shared.setSharing(challenge, numbers: n, details: d, muscles: m, context: modelContext) }
    }

    private func always(_ t: String) -> some View {
        HStack {
            Text(t)
            Spacer()
            Text(NCopy.t("always", "həmişə")).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
        }
    }
}

// MARK: 9A · badges

struct ChallengeBadgesSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var badges = ChallengeBadges.shared
    @State private var shown: String? = nil

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    Text("\(badges.count)/\(ChallengeBadges.all.count)").font(.pulse(size: 34, weight: .bold)).foregroundColor(Pulse.textPrimary).monospacedDigit()
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: HomeSpace.gridGap), count: 3), spacing: HomeSpace.gridGap) {
                        ForEach(ChallengeBadges.all) { b in
                            let on = badges.isEarned(b.id)
                            Button { shown = shown == b.id ? nil : b.id } label: {
                                VStack(spacing: 8) {
                                    Image(systemName: b.sport.icon).font(.system(size: 26, weight: .semibold))
                                        .foregroundColor(on ? b.sport.color : Pulse.textDisabled)
                                        .frame(width: 58, height: 58)
                                        .background((on ? b.sport.color : Pulse.textDisabled).opacity(0.18), in: Circle())
                                    Text(shown == b.id ? b.how : b.title).font(.pulse(size: 13, weight: .semibold))
                                        .foregroundColor(on ? Pulse.textPrimary : Pulse.textSecondary)
                                        .multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.85)
                                }
                                .frame(maxWidth: .infinity, minHeight: 124)
                                .padding(6)
                                .background(Pulse.surface, in: RoundedRectangle(cornerRadius: 16))
                                .opacity(on ? 1 : 0.6)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(b.title), \(on ? NCopy.t("earned", "qazanılıb") : b.how)")
                        }
                    }
                }
                .padding(Pulse.Spacing.md)
            }
            .background(Pulse.canvas)
            .navigationTitle(NCopy.t("Badges", "Nişanlar"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(NCopy.t("Done", "Hazır")) { dismiss() } } }
        }
    }
}

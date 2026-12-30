import SwiftUI
import SwiftData
import CoreImage.CIFilterBuiltins

// MARK: - Gym Duo / Crew: screens (backlog wave 1, item 3 · Emin liked 3A and 3B, Dec 23)
// CrewHomeCard picks the right card by itself:
//   no crew        → invite card
//   only me so far → waiting card with the invite
//   2 people       → 3A photo duel (my picture next to my friend's, 30-day score, dot rows, clap)
//   3 to 6 people  → 3B weekly board (rank by days / volume / sets, clap per person)
// Tapping opens CrewDetailView: head-to-head bars by period, stake, 12-week map, sharing,
// block, report, invite, leave. Words live in BacklogWave1.xcstrings.

extension Color {   // used by Wave6 too
    init(crewHex hex: String) {
        var v: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&v)
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}

/// My picture for the duel card: my latest front progress photo, else my own body picture when I turned
/// "Gym Duo-da göstər" on, else nothing (the card shows my initial). Shown on this phone only.
@MainActor
func myCrewPicture(_ context: ModelContext) -> UIImage? {
    let pid = ActiveProfile.id
    var desc = FetchDescriptor<ProgressPhoto>(
        predicate: #Predicate<ProgressPhoto> { $0.profileId == pid && $0.angleRaw == "front" },
        sortBy: [SortDescriptor(\.date, order: .reverse)])
    desc.fetchLimit = 1
    if let p = (try? context.fetch(desc))?.first, let img = ProgressPhotoImageCache.image(for: p, maxPixel: 600) { return img }
    if BodyPictureStore.shared.useInGymDuo, let own = BodyPictureStore.image(front: true) { return own }
    // No bundled picture of anyone as a stand-in (Emin, Dec 23): with no photo the card shows the initial.
    return nil
}

private func shortNumber(_ v: Double) -> String {
    if v >= 10_000 { return String(format: "%.0fk", v / 1000) }
    if v >= 1_000 { return String(format: "%.1fk", v / 1000) }
    return String(format: "%.0f", v)
}

// MARK: - Home card

/// Workout name for Gym Duo tiles in the app language. Day codes (A, B…) read as "Workout";
/// Apple Fitness labels ("Strength", "Workout", "Running"…) are translated; names people typed stay as typed.
func crewSessionLabel(_ raw: String) -> String {
    let n = raw.trimmingCharacters(in: .whitespaces)
    if n.isEmpty { return "" }
    if SessionType(rawValue: n) != nil || n.count <= 2 { return Tr.t("Workout") }
    let alias = ["Running": "Run", "Walking": "Walk", "Cycling": "Ride", "Swimming": "Swim", "Hiking": "Hike",
                 "Strength Training": "Strength", "Traditional Strength Training": "Strength",
                 "Functional Strength Training": "Strength", "Functional Strength": "Strength"]
    return Tr.t(alias[n] ?? n)
}

struct CrewHomeCard: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState
    @State private var service = CrewService.shared
    @State private var showDetail = false
    @State private var showStart = false
    @State private var showInvite = false
    @State private var pendingJoin: (crewId: UUID, code: String)? = nil
    @State private var myPicture: UIImage? = nil
    @State private var myPortrait: UIImage? = nil   // BF2: head and shoulders, fits tiles and circles
    @State private var boardMetric: CrewMetric = .days
    @State private var showPhotoShare = false   // Dec 25 (QA): "My photo" was hidden 3 taps deep, so nobody switched it on

    var body: some View {
        Group {
            if !service.isSignedIn {
                emptyCard(text: BW.t("Sign in to race a friend"), button: nil)
            } else if service.crew == nil && !service.hasLoadedOnce {
                // Dec 27: first open with nothing saved yet: a quiet loading card, never "Invite a friend" by mistake.
                loadingCard
            } else if service.crew == nil {
                emptyCard(text: BW.t("30 days, who trains more"), button: BW.t("Invite a friend")) { showStart = true }
            } else if service.people.count < 2 && !ChallengeService.shared.sorted.isEmpty {
                // Dec 30 (Emin, "Məşq yoldaşı: Birləşdir"): while a group challenge runs, the waiting invite is a
                // small line inside the challenge card (ChallengeCarousel), not a second card. Nothing is lost.
                Color.clear.frame(height: 0)
            } else if service.people.count < 2 {
                emptyCard(text: BW.t("Waiting for your friend to join"), button: BW.t("Send the invite again")) { showInvite = true }
            } else if service.people.count == 2 {
                duelCard
            } else {
                boardCard
            }
        }
        // Dec 27: a small spinner while the saved numbers are being updated from the server.
        .overlay(alignment: .topTrailing) {
            if service.loading && service.crew != nil {
                ProgressView().controlSize(.small).tint(Pulse.textSecondary)
                    .padding(14)
                    .accessibilityLabel(Text(verbatim: NCopy.t("Updating", "Yenilənir")))
            }
        }
        .onAppear { service.loadCacheIfNeeded() }
        .task {
            // Dec 27: numbers first, then the pictures (the picture work used to delay the first server call).
            await service.refresh(context: modelContext)
            myPicture = myCrewPicture(modelContext)
            myPortrait = myPicture.flatMap { CrewPhotoStore.portrait($0) }
            // Backlog GG: the same invite link also carries group-challenge invites; those open the challenge join sheet.
            pendingJoin = await ChallengeService.shared.routeInvite(CrewInviteInbox.take())
            await CrewPhotoStore.shared.sync(myPicture: myPicture)    // BF2: my photo for my crew (only if switched on)
            await CrewPhotoStore.shared.fetch(service.people)         // BF2: friends' photos
        }
        .onReceive(NotificationCenter.default.publisher(for: .payaCrewInviteReceived)) { _ in
            Task { pendingJoin = await ChallengeService.shared.routeInvite(CrewInviteInbox.take()) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .payaBodyPictureChanged)) { _ in
            myPicture = myCrewPicture(modelContext)
            myPortrait = myPicture.flatMap { CrewPhotoStore.portrait($0) }
            Task { await CrewPhotoStore.shared.sync(myPicture: myPicture) }
        }
        .sheet(isPresented: $showDetail) { CrewDetailView() }
        .sheet(isPresented: $showStart) { CrewStartSheet(defaultName: appState.profile.name) }
        .sheet(isPresented: $showInvite) { CrewInviteSheet() }
        .sheet(isPresented: Binding(get: { pendingJoin != nil }, set: { if !$0 { pendingJoin = nil } })) {
            if let p = pendingJoin { CrewJoinSheet(crewId: p.crewId, code: p.code, defaultName: appState.profile.name) }
        }
    }

    // Empty / waiting
    private var loadingCard: some View {
        HStack(spacing: 10) {
            ProgressView().tint(Pulse.textSecondary)
            Text(verbatim: NCopy.t("Loading Gym Duo…", "Məşq yoldaşı yüklənir…"))
                .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textSecondary)
            Spacer()
        }
        .frame(maxWidth: .infinity, minHeight: 72)
        .padding(.horizontal, 16)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Pulse.surfaceFallback))
    }

    private func emptyCard(text: String, button: String?, action: (() -> Void)? = nil) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                if let pic = myPortrait ?? myPicture {   // Dec 25: face crop, not the torso
                    CrewFill(image: pic)
                        .frame(width: 40, height: 40).clipShape(Circle()).accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(BW.t("Gym Duo")).font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    Text(text).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                }
                Spacer()
            }
            if let button, let action {
                Button(action: action) {
                    Text(button).font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.onFill)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(Pulse.energy, in: RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
            }
        }
        .pulseSurface()
    }

    // 3A · photo duel
    private var duelCard: some View {
        let me = service.people[0], friend = service.people[1]
        let days = service.duelDays
        let mine = Int(me.total(.days, over: days) ?? 0), theirs = Int(friend.total(.days, over: days) ?? 0)
        return Button { showDetail = true } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    photoHalf(person: me, image: myPortrait)
                    photoHalf(person: friend, image: CrewPhotoStore.shared.photo(for: friend))
                }
                .frame(height: 210)
                .clipped()   // Dec 25: a photo can never cover the lead line or the dot rows
                HStack {
                    Text(leadText(mine: mine, theirs: theirs, friend: friend.name))
                        .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    Spacer()
                    Text(service.round > 1 ? BW.f("Round %lld", service.round) + " · " + BW.f("%lld days left", service.daysLeft)
                                           : BW.f("%lld days left", service.daysLeft))
                        .font(.pulse(size: 12)).foregroundColor(Pulse.textSecondary)
                }
                dotRow(me, count: mine)
                dotRow(friend, count: theirs)
            }
            .pulseSurface(padding: 10)
        }
        .buttonStyle(.plain)
        .overlay(alignment: .topTrailing) {
            clapButton(friend).padding(16)
        }
        .overlay(alignment: .topLeading) {
            // Dec 25 (QA, Şöşü's photo): my picture is on this phone only until "My photo" is on.
            // A small chip on my own tile says so and opens the switch in one tap.
            if !CrewPhotoStore.shared.shareOn, myPortrait != nil {
                Button { showPhotoShare = true } label: {
                    Label(NCopy.t("Only you see it", "Yalnız sən görürsən"), systemImage: "eye.slash")
                        .font(.pulse(size: 13, weight: .semibold)).foregroundColor(.white)
                        .padding(.horizontal, 10).frame(minHeight: 44)
                        .background(Color.black.opacity(0.55), in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(16)
                .accessibilityHint(NCopy.t("Share your photo with %@", "Şəklini %@ ilə paylaş").replacingOccurrences(of: "%@", with: friend.name))
            }
        }
        .sheet(isPresented: $showPhotoShare) { CrewSharingSheet(friend: friend) }
    }

    private func photoHalf(person: CrewPerson, image: UIImage?) -> some View {
        ZStack(alignment: .bottomLeading) {
            if let image {
                CrewFill(image: image)   // BF2: the photo can no longer spill out of its tile
            } else {
                LinearGradient(colors: [Color(crewHex: person.colorHex).opacity(0.55), Color(crewHex: person.colorHex).opacity(0.15)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                Text(String(person.name.prefix(1)))
                    .font(.pulse(size: 64, weight: .bold)).foregroundColor(Color.white.opacity(0.35))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                // Dec 25: say why there is no photo instead of showing only a letter.
                if let note = CrewPhotoStore.shared.friendNote(person) {
                    Text(verbatim: note)
                        .font(.pulse(size: 13, weight: .semibold)).foregroundColor(.white)
                        .multilineTextAlignment(.leading)
                        .padding(8)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            }
            LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 1) {
                Text(person.isMe ? BW.t("You") : person.name).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Color.white)
                Text(lastSessionText(person)).font(.pulse(size: 12)).foregroundColor(Color.white.opacity(0.85)).lineLimit(1)
            }
            .padding(8)
        }
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }

    private func dotRow(_ p: CrewPerson, count: Int) -> some View {
        HStack(spacing: 8) {
            Text(p.isMe ? BW.t("You") : p.name).font(.pulse(size: 12)).foregroundColor(Pulse.textSecondary)
                .frame(width: 44, alignment: .leading).lineLimit(1)
            HStack(spacing: 2) {
                ForEach(service.duelAllDays, id: \.self) { d in
                    Circle().fill(p.trained(on: d) ? Color(crewHex: p.colorHex) : Pulse.ink.opacity(0.12))
                        .aspectRatio(1, contentMode: .fit)
                }
            }
            Text("\(count)").font(.pulse(size: 15, weight: .bold)).monospacedDigit().foregroundColor(Pulse.textPrimary)
                .frame(minWidth: 22, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(p.isMe ? BW.t("You") : p.name): \(count)")
    }

    // 3B · weekly board
    private var boardCard: some View {
        let week = CrewDay.thisWeek()
        let ranked: [(p: CrewPerson, v: Double?)] = service.people.map { (p: $0, v: $0.total(boardMetric, over: week)) }
            .sorted { ($0.v ?? -1) > ($1.v ?? -1) }
        let myRank = (ranked.firstIndex { $0.p.isMe } ?? 0) + 1
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(BW.t("Crew · this week")).font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                Spacer()
                Text(BW.f("You are #%lld", myRank)).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
            }
            Picker("", selection: $boardMetric) {
                Text(BW.t("Days")).tag(CrewMetric.days)
                Text(BW.t("Volume")).tag(CrewMetric.volume)
                Text(BW.t("Sets")).tag(CrewMetric.sets)
            }
            .pickerStyle(.segmented)
            ForEach(0..<ranked.count, id: \.self) { i in
                let p = ranked[i].p
                let value = ranked[i].v
                HStack(spacing: 8) {
                    Text("\(i + 1)").font(.pulse(size: 13, weight: .semibold)).monospacedDigit()
                        .foregroundColor(Pulse.textSecondary).frame(width: 16)
                    avatar(p, size: 34)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(p.isMe ? BW.t("You") : p.name).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary).lineLimit(1)
                        HStack(spacing: 3) {
                            ForEach(week, id: \.self) { d in
                                Circle().fill(p.trained(on: d) ? Color(crewHex: p.colorHex) : Pulse.ink.opacity(0.12)).frame(width: 8, height: 8)
                            }
                        }
                    }
                    Spacer()
                    Text(value.map { boardMetric == .volume ? shortNumber($0) : String(format: "%.0f", $0) } ?? "—")
                        .font(.pulse(size: 17, weight: .bold)).monospacedDigit().foregroundColor(Pulse.textPrimary)
                    if p.isMe { Color.clear.frame(width: 44, height: 44) } else { clapButton(p) }
                }
                .frame(minHeight: 48)
                .padding(.horizontal, p.isMe ? 6 : 0)
                .background(p.isMe ? Pulse.energy.opacity(0.10) : .clear, in: RoundedRectangle(cornerRadius: 12))
            }
            Button { showDetail = true } label: {
                Text(BW.t("Compare")).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Pulse.surface, in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
        }
        .pulseSurface()
    }

    private func clapButton(_ p: CrewPerson) -> some View {
        let done = service.hasClapped(p)
        return Button { Task { await service.clap(p); Haptics.success() } } label: {
            Image(systemName: done ? "hands.clap.fill" : "hands.clap")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(done ? Pulse.energy : .white)   // BF2: was faint grey on the blue tile
                .frame(width: 44, height: 44)
                .background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .disabled(done)
        .accessibilityLabel(BW.f("Clap for %@", p.name))
    }

    private func avatar(_ p: CrewPerson, size: CGFloat) -> some View {
        Group {
            if let pic = p.isMe ? myPortrait : CrewPhotoStore.shared.photo(for: p) {
                CrewFill(image: pic)
            } else {
                Text(String(p.name.prefix(1))).font(.pulse(size: size * 0.42, weight: .bold)).foregroundColor(Pulse.onFill)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(crewHex: p.colorHex))
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }

    private func leadText(mine: Int, theirs: Int, friend: String) -> String {
        if mine == theirs { return BW.t("Level") }
        return mine > theirs ? BW.f("You lead by %lld", mine - theirs) : BW.f("%@ leads by %lld", friend, theirs - mine)
    }

    private func lastSessionText(_ p: CrewPerson) -> String {
        guard let last = p.lastSession, let at = last.sessionAt else { return BW.t("No session yet") }
        let name = crewSessionLabel(last.sessionName ?? "")   // Dec 25: "Workout"/"Strength" showed in English
        let when = Calendar.current.isDateInToday(at) ? at.formatted(.dateTime.hour().minute().locale(BW.locale))
            : at.formatted(.dateTime.day().month(.abbreviated).locale(BW.locale))
        return name.isEmpty ? when : "\(name) · \(when)"
    }
}

// MARK: - Detail: head-to-head

struct CrewDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var service = CrewService.shared
    @State private var versusId: UUID? = nil
    @State private var period: Period = .duel
    @State private var heatOfMe = true
    @State private var showSharing = false
    @State private var showInvite = false
    @State private var showStake = false
    @State private var confirmLeave = false

    enum Period: String, CaseIterable, Identifiable {
        case duel, week, month, halfYear, year, all   // all: wave 7 · 1A
        var id: String { rawValue }
        var title: String {
            switch self {
            case .duel: return BW.t("Race")
            case .week: return BW.t("Week")
            case .month: return BW.t("Month")
            case .halfYear: return BW.t("6 months")
            case .year: return BW.t("Year")
            case .all: return W3.t("All")
            }
        }
    }

    private var me: CrewPerson? { service.me }
    private var friends: [CrewPerson] { service.people.filter { !$0.isMe } }
    private var versus: CrewPerson? { friends.first { $0.id == versusId } ?? friends.first }

    private func days(for p: Period) -> [String] {
        switch p {
        case .duel: return service.duelDays
        case .week: return CrewDay.lastDays(7)
        case .month: return CrewDay.lastDays(30)
        case .halfYear: return CrewDay.lastDays(182)
        case .year: return CrewDay.lastDays(365)
        case .all: return allDays
        }
    }

    /// From the first day either person has data (loaded up to 10 years back) to today.
    private var allDays: [String] {
        let first = ([me, versus].compactMap { $0 }.flatMap { $0.days.keys }).min()
        guard let first, let start = CrewDay.date(first) else { return CrewDay.lastDays(1) }
        return CrewDay.range(from: start, to: .now)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    CrewTodayFeed()   // backlog wave 6 · 2A: today's finished workouts, clap per person
                    if let me, let versus {
                        if friends.count > 1 {
                            Picker("", selection: Binding(get: { versus.id }, set: { versusId = $0 })) {
                                ForEach(friends) { Text($0.name).tag($0.id) }
                            }
                            .pickerStyle(.segmented)
                        }
                        header(me: me, versus: versus)
                        Picker("", selection: $period) {
                            ForEach(Period.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        bars(me: me, versus: versus)
                        if period == .all, let first = allDays.first, let d = CrewDay.date(first) {
                            Text(verbatim: W3.f("Since %@", d.formatted(.dateTime.day().month(.wide).year().locale(BW.locale))))
                                .font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary)
                        }
                        stakeRow
                        heatmap(me: me, versus: versus)
                        YearRaceCard(me: me, versus: versus)   // backlog wave 6 · 3B: year race line
                        HStack(spacing: 8) {
                            smallButton(BW.f("What %@ sees", versus.name)) { showSharing = true }
                            // backlog wave 5 · 6A: shares a picture (face to face), the text goes along as caption
                            CrewPictureShareButton(me: me, versus: versus, days: days(for: period), text: shareText(me: me, versus: versus))
                        }
                    } else {
                        Text(BW.t("Waiting for your friend to join")).font(.pulse(size: 15)).foregroundColor(Pulse.textSecondary)
                            .frame(maxWidth: .infinity).pulseSurface()
                    }
                    if service.people.count < 6 {
                        smallButton(BW.f("Invite · %lld places left", 6 - service.people.count)) { showInvite = true }
                    }
                    Button(role: .destructive) { confirmLeave = true } label: {
                        Text(BW.t("Leave the race")).font(.pulse(size: 14)).frame(maxWidth: .infinity, minHeight: 44)
                    }
                }
                .padding(16)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(BW.t("Gym Duo"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(Tr.t("Close")) { dismiss() } } }
            .sheet(isPresented: $showSharing) { if let versus { CrewSharingSheet(friend: versus) } }
            .sheet(isPresented: $showInvite) { CrewInviteSheet() }
            .sheet(isPresented: $showStake) { CrewStakeSheet() }
            .confirmationDialog(BW.t("Leave the race?"), isPresented: $confirmLeave, titleVisibility: .visible) {
                Button(BW.t("Leave"), role: .destructive) { Task { await service.leave(context: modelContext); dismiss() } }
            }
            .refreshable { await service.refresh(context: modelContext, force: true) }
        }
    }

    private func header(me: CrewPerson, versus: CrewPerson) -> some View {
        let d = days(for: period)
        let lead = Int(me.total(.days, over: d) ?? 0) - Int(versus.total(.days, over: d) ?? 0)
        return HStack(spacing: 18) {
            initial(me)
            VStack(spacing: 2) {
                Text(lead == 0 ? "0" : (lead > 0 ? "+\(lead)" : "\(lead)"))
                    .font(.pulse(size: 40, weight: .bold)).monospacedDigit().foregroundColor(Pulse.textPrimary)
                Text(BW.t("training days")).font(.pulse(size: 12)).foregroundColor(Pulse.textSecondary)
            }
            initial(versus)
        }
        .frame(maxWidth: .infinity)
    }

    private func initial(_ p: CrewPerson) -> some View {
        Text(p.isMe ? BW.t("You") : String(p.name.prefix(1)))
            .font(.pulse(size: p.isMe ? 13 : 20, weight: .bold)).foregroundColor(Pulse.onFill)
            .frame(width: 48, height: 48)
            .background(Color(crewHex: p.colorHex), in: Circle())
    }

    private func bars(me: CrewPerson, versus: CrewPerson) -> some View {
        let d = days(for: period)
        let rows: [(String, CrewMetric)] = [(BW.t("Training days"), .days), (BW.t("Volume, kg"), .volume), (BW.t("Sets"), .sets), (BW.t("Records"), .records)]
        return VStack(spacing: 10) {
            ForEach(0..<rows.count, id: \.self) { i in
                let title = rows[i].0
                let metric = rows[i].1
                let a = me.total(metric, over: d), b = versus.total(metric, over: d)
                let mx = max(a ?? 0, b ?? 0, 1)
                HStack(spacing: 10) {
                    Text(title).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).frame(width: 84, alignment: .leading)
                    VStack(spacing: 3) {
                        bar(value: a, max: mx, color: Color(crewHex: me.colorHex), metric: metric)
                        bar(value: b, max: mx, color: Color(crewHex: versus.colorHex), metric: metric)
                    }
                }
            }
        }
        .pulseSurface()
    }

    private func bar(value: Double?, max mx: Double, color: Color, metric: CrewMetric) -> some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 5).fill(Pulse.ink.opacity(0.06))
                if let value {
                    RoundedRectangle(cornerRadius: 5).fill(color)
                        .frame(width: max(24, g.size.width * value / mx))
                    Text(metric == .volume ? shortNumber(value) : String(format: "%.0f", value))
                        .font(.pulse(size: 11, weight: .bold)).monospacedDigit().foregroundColor(Pulse.onFill)
                        .padding(.leading, 6)
                } else {
                    Text(BW.t("hidden")).font(.pulse(size: 11)).foregroundColor(Pulse.textTertiary).padding(.leading, 6)
                }
            }
        }
        .frame(height: 18)
    }

    private var stakeRow: some View {
        Button { showStake = true } label: {
            HStack {
                Text(BW.t("Stake")).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                Spacer()
                Text(service.crew?.stake ?? BW.t("Add a stake")).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundColor(Pulse.textTertiary)
            }
            .frame(minHeight: 44)
            .pulseSurface()
        }
        .buttonStyle(.plain)
    }

    private func heatmap(me: CrewPerson, versus: CrewPerson) -> some View {
        let p = heatOfMe ? me : versus
        let cal = Calendar.current
        let weekStart = cal.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
        let start = cal.date(byAdding: .day, value: -77, to: weekStart) ?? .now
        let all = CrewDay.range(from: start, to: cal.date(byAdding: .day, value: 6, to: weekStart) ?? .now)
        let weeks = stride(from: 0, to: all.count, by: 7).map { Array(all[$0..<min($0 + 7, all.count)]) }
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(BW.t("12 weeks")).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                Spacer()
                Picker("", selection: $heatOfMe) {
                    Text(BW.t("You")).tag(true)
                    Text(versus.name).tag(false)
                }
                .pickerStyle(.segmented).frame(width: 170)
            }
            HStack(spacing: 3) {
                ForEach(weeks.indices, id: \.self) { w in
                    VStack(spacing: 3) {
                        ForEach(weeks[w], id: \.self) { d in
                            RoundedRectangle(cornerRadius: 3)
                                .fill(p.trained(on: d) ? Color(crewHex: p.colorHex) : Pulse.ink.opacity(0.08))
                                .aspectRatio(1, contentMode: .fit)
                        }
                    }
                }
            }
        }
        .pulseSurface()
    }

    private func smallButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary).lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(Pulse.surface, in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }

    private func shareText(me: CrewPerson, versus: CrewPerson) -> String {
        let d = service.duelDays
        return BW.f("Paya race: me %lld days, %@ %lld days. %lld days left.",
                    Int(me.total(.days, over: d) ?? 0), versus.name, Int(versus.total(.days, over: d) ?? 0), service.daysLeft)
    }
}

// MARK: - Sheets

struct CrewStartSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    let defaultName: String
    @State private var name = ""
    @State private var stake: String? = nil
    @State private var link: URL? = nil
    @State private var busy = false
    @State private var error: String? = nil

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                if let link {
                    CrewInviteContent(link: link)
                } else {
                    Text(BW.t("Your name in the race")).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                    TextField(BW.t("Name"), text: $name)
                        .font(.pulse(size: 17)).padding(12)
                        .background(Pulse.surface, in: RoundedRectangle(cornerRadius: 12))
                    Text(BW.t("Stake")).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                    StakeChips(selected: $stake)
                    if let error { Text(error).font(.pulse(size: 13)).foregroundColor(Pulse.criticalText) }
                    Button {
                        busy = true
                        Task {
                            do {
                                let code = try await CrewService.shared.createCrew(myName: name.isEmpty ? defaultName : name, stake: stake)
                                await CrewService.shared.refresh(context: modelContext, force: true)
                                if let id = CrewService.shared.crew?.id { link = CrewService.shared.inviteLink(crewId: id, code: code) }
                            } catch { self.error = ServerProblem.text(for: error, action: ("Couldn't start the race.", "Yarış başlamadı.")) }
                            busy = false
                        }
                    } label: {
                        Text(BW.t("Start and invite")).font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.onFill)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(Pulse.energy, in: RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(.plain).disabled(busy)
                }
                Spacer()
            }
            .padding(16)
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(BW.t("Gym Duo"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(Tr.t("Close")) { dismiss() } } }
            .onAppear { if name.isEmpty { name = defaultName } }
        }
    }
}

struct CrewInviteSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var link: URL? = nil
    @State private var error: String? = nil

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                if let link { CrewInviteContent(link: link) }
                else if let error { Text(error).font(.pulse(size: 14)).foregroundColor(Pulse.criticalText) }
                else { ProgressView() }
                Spacer()
            }
            .padding(16)
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(BW.t("Invite"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(Tr.t("Close")) { dismiss() } } }
            .task {
                guard let id = CrewService.shared.crew?.id else { return }
                do { link = CrewService.shared.inviteLink(crewId: id, code: try await CrewService.shared.newInvite(crewId: id)) }
                catch { self.error = ServerProblem.text(for: error, action: ("Couldn't make an invite.", "Dəvət alınmadı.")) }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// QR + share button for one invite link (valid 7 days, up to 6 people).
struct CrewInviteContent: View {
    let link: URL

    var body: some View {
        VStack(spacing: 14) {
            Text(BW.t("Up to 6 people · link works 7 days")).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
            if let qr = qrImage(link.absoluteString) {
                Image(uiImage: qr).interpolation(.none).resizable().scaledToFit()
                    .frame(width: 180, height: 180).padding(12)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 16))
                    .accessibilityLabel(BW.t("Invite QR code"))
            }
            // T3: the link is https now, so chat apps make it tappable; it opens Paya through Paya's site.
            ShareLink(item: link, message: Text(BW.t("Race me on Paya for 30 days:"))) {
                Text(BW.t("Share the link")).font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.onFill)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(Pulse.energy, in: RoundedRectangle(cornerRadius: 16))
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func qrImage(_ s: String) -> UIImage? {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(s.utf8)
        guard let out = f.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)),
              let cg = CIContext().createCGImage(out, from: out.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

struct CrewJoinSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    let crewId: UUID
    let code: String
    let defaultName: String
    @State private var name = ""
    @State private var error: String? = nil
    @State private var busy = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                Text(BW.t("A friend invited you to a 30-day race")).font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                Text(BW.t("They will see your training days. You choose if they see volume and sets."))
                    .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                TextField(BW.t("Name"), text: $name)
                    .font(.pulse(size: 17)).padding(12)
                    .background(Pulse.surface, in: RoundedRectangle(cornerRadius: 12))
                if let error { Text(error).font(.pulse(size: 13)).foregroundColor(Pulse.criticalText) }
                Button {
                    busy = true
                    Task {
                        let myName = name.isEmpty ? defaultName : name
                        do {
                            try await CrewService.shared.join(crewId: crewId, code: code, myName: myName, context: modelContext)
                            CrewInviteInbox.clear()
                            dismiss()
                        } catch {
                            // Dec 27 (Şöşü): the link may be a group challenge (walk, run…) that reached this
                            // duel sheet. Join it as a challenge before saying anything failed.
                            if await ChallengeService.shared.isChallengeInvite(id: crewId, code: code) {
                                do {
                                    try await ChallengeService.shared.join(challengeId: crewId, code: code.uppercased(), myName: myName, context: modelContext)
                                    CrewInviteInbox.clear()
                                    dismiss()
                                } catch {
                                    self.error = ServerProblem.text(for: error, action: ("Couldn't join the challenge.", "Yarışa qoşulmaq alınmadı."))
                                }
                            } else if ServerProblem.kind(of: error) == .other {
                                self.error = BW.t("This invite didn't work. It may be old or the race is full.")
                            } else {
                                self.error = ServerProblem.text(for: error, action: ("Couldn't join.", "Qoşulmaq alınmadı."))
                            }
                        }
                        busy = false
                    }
                } label: {
                    Text(BW.t("Join")).font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.onFill)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(Pulse.energy, in: RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain).disabled(busy || !CrewService.shared.isSignedIn)
                if !CrewService.shared.isSignedIn {
                    Text(BW.t("Sign in to race a friend")).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                }
                Spacer()
            }
            .padding(16)
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(BW.t("Gym Duo"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button(Tr.t("Cancel")) { CrewInviteInbox.clear(); dismiss() } } }
            .onAppear { if name.isEmpty { name = defaultName } }
        }
    }
}

struct CrewSharingSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    let friend: CrewPerson
    @State private var volume = CrewService.shared.myShareVolume
    @State private var sets = CrewService.shared.myShareSets
    @State private var photo = CrewPhotoStore.shared.shareOn
    @State private var confirmBlock = false
    @State private var reported = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack { Text(BW.t("Training days")); Spacer(); Text(BW.t("Always")).foregroundColor(Pulse.textSecondary) }
                    Toggle(BW.t("Volume"), isOn: $volume)
                    Toggle(BW.t("Sets and records"), isOn: $sets)
                    Toggle(NCopy.t("My photo", "Mənim şəklim"), isOn: $photo)   // BF2
                    if photo, myCrewPicture(modelContext) == nil {
                        // Dec 25 (QA): with no picture there is nothing to send; say where to add one.
                        Text(NCopy.t("Add a front progress photo or your body picture first.", "Əvvəlcə öndən irəliləyiş şəkli və ya bədən şəklini əlavə et."))
                            .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                    } else if photo, let note = CrewPhotoStore.shared.myNote {
                        // Dec 25: always say where my photo stands (sent at …, didn't send, sign in).
                        Text(verbatim: note)
                            .font(.pulse(size: 13))
                            .foregroundColor(CrewPhotoStore.shared.lastUploadFailed ? Pulse.criticalText : Pulse.textSecondary)
                    }
                    HStack { Text(BW.t("Weight of each set")); Spacer(); Text(BW.t("Never")).foregroundColor(Pulse.textSecondary) }
                } footer: {
                    Text(BW.t("Your crew sees only what is switched on.") + " " + NCopy.t("My photo sends one small head-and-shoulders picture.", "Mənim şəklim: baş və çiyinlərin kiçik bir şəkli göndərilir."))
                }
                Section {
                    Button(BW.f("Block %@", friend.name), role: .destructive) { confirmBlock = true }
                    Button(reported ? BW.t("Report sent") : BW.f("Report %@", friend.name)) {
                        Task { await CrewService.shared.report(friend, reason: nil); reported = true }
                    }
                    .disabled(reported)
                }
            }
            .navigationTitle(BW.f("What %@ sees", friend.name))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Save")) {
                        Task {
                            await CrewService.shared.setSharing(volume: volume, sets: sets, context: modelContext)
                            await CrewPhotoStore.shared.setShare(photo, myPicture: myCrewPicture(modelContext))
                        }
                        dismiss()
                    }.fontWeight(.semibold)
                }
            }
            .confirmationDialog(BW.f("Block %@?", friend.name), isPresented: $confirmBlock, titleVisibility: .visible) {
                Button(BW.t("Block"), role: .destructive) {
                    Task { await CrewService.shared.block(friend, context: modelContext); dismiss() }
                }
            } message: {
                Text(BW.t("You stop seeing each other's training."))
            }
        }
    }
}

struct CrewStakeSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var stake: String? = CrewService.shared.crew?.stake

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                StakeChips(selected: $stake)
                Spacer()
            }
            .padding(16)
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(BW.t("Stake"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Save")) { Task { await CrewService.shared.setStake(stake) }; dismiss() }.fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

/// Fun stakes only; no money is ever handled by Paya.
struct StakeChips: View {
    @Binding var selected: String?
    @State private var custom = ""
    private var presets: [String] { [BW.t("Loser buys a protein tub"), BW.t("Loser buys coffee"), BW.t("Loser does 100 jumps")] }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(presets, id: \.self) { p in
                Button { selected = selected == p ? nil : p } label: {
                    HStack {
                        Text(p).font(.pulse(size: 15)).foregroundColor(Pulse.textPrimary)
                        Spacer()
                        if selected == p { Image(systemName: "checkmark").foregroundColor(Pulse.energy) }
                    }
                    .padding(.horizontal, 12).frame(minHeight: 44)
                    .background(Pulse.surface, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }
            TextField(BW.t("Or write your own"), text: $custom)
                .font(.pulse(size: 15)).padding(12)
                .background(Pulse.surface, in: RoundedRectangle(cornerRadius: 12))
                .onChange(of: custom) { _, v in selected = v.isEmpty ? nil : String(v.prefix(60)) }
        }
    }
}

// Wiring: PayaApp.onOpenURL calls CrewInviteInbox.receive(url) first (one line).

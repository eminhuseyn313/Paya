import SwiftUI
import MultipeerConnectivity

// MARK: - Backlog wave 3 · 2B: two phones, one workout, a shared timer
//
// Two phones nearby find each other over Wi-Fi / Bluetooth (MultipeerConnectivity, no
// internet, no account). One rest timer runs on both phones: whoever logs a set starts it
// for both. Each phone shows both people's set count, and "I'm ready" pings the partner.
// Needs NSLocalNetworkUsageDescription + NSBonjourServices (_paya-duo._tcp / _udp) in
// Paya/Info.plist (added). Sets logged here are a count for the shared timer; the
// workout itself is still logged in the normal workout screen.

@MainActor
@Observable
final class DuoLink: NSObject {
    enum State: Equatable { case searching, connecting, connected }

    /// nonisolated + Sendable: decoded on MultipeerConnectivity's own thread, then handed to the main actor.
    nonisolated struct Message: Codable, Sendable {
        var t: String          // "hello", "log", "rest", "ping", "ex"
        var name: String? = nil
        var sets: Int? = nil
        var end: Double? = nil  // rest end, seconds since 1970
        var ex: String? = nil
    }

    static let service = "paya-duo"

    var state: State = .searching
    var nearby: [MCPeerID] = []
    var invite: (peer: MCPeerID, answer: (Bool, MCSession?) -> Void)?
    var partnerName = ""
    var partnerSets = 0
    var partnerExercise = ""
    var restEnd: Date?
    var restTotal: Double = 90
    var pingAt: Date?

    private let me: MCPeerID
    private let session: MCSession
    private let advertiser: MCNearbyServiceAdvertiser
    private let browser: MCNearbyServiceBrowser
    private let myName: String

    init(name: String) {
        myName = name.isEmpty ? UIDevice.current.name : name
        // MCPeerID throws (crashes) on an empty name or one over 63 UTF-8 bytes; Cyrillic letters take 2.
        var peerName = myName
        while peerName.utf8.count > 63 { peerName.removeLast() }
        me = MCPeerID(displayName: peerName.isEmpty ? "Paya" : peerName)
        session = MCSession(peer: me, securityIdentity: nil, encryptionPreference: .required)
        advertiser = MCNearbyServiceAdvertiser(peer: me, discoveryInfo: nil, serviceType: Self.service)
        browser = MCNearbyServiceBrowser(peer: me, serviceType: Self.service)
        super.init()
        session.delegate = self
        advertiser.delegate = self
        browser.delegate = self
    }

    func start() {
        advertiser.startAdvertisingPeer()
        browser.startBrowsingForPeers()
    }

    func stop() {
        advertiser.stopAdvertisingPeer()
        browser.stopBrowsingForPeers()
        session.disconnect()
    }

    func connect(_ peer: MCPeerID) {
        state = .connecting
        browser.invitePeer(peer, to: session, withContext: nil, timeout: 20)
    }

    func answerInvite(_ yes: Bool) {
        guard let i = invite else { return }
        i.answer(yes, yes ? session : nil)
        invite = nil
        if yes { state = .connecting }
    }

    func send(_ m: Message) {
        guard !session.connectedPeers.isEmpty, let data = try? JSONEncoder().encode(m) else { return }
        try? session.send(data, toPeers: session.connectedPeers, with: .reliable)
    }

    func startRest(seconds: Double) {
        restTotal = seconds
        restEnd = Date.now.addingTimeInterval(seconds)
        send(Message(t: "rest", end: restEnd?.timeIntervalSince1970))
    }

    fileprivate func handle(_ m: Message) {
        switch m.t {
        case "hello": partnerName = m.name ?? partnerName
        case "log":
            partnerSets = m.sets ?? partnerSets
            if let e = m.end { restEnd = Date(timeIntervalSince1970: e); restTotal = max(1, restEnd!.timeIntervalSinceNow) }
            Haptics.light()
        case "rest":
            if let e = m.end { restEnd = Date(timeIntervalSince1970: e); restTotal = max(1, restEnd!.timeIntervalSinceNow) }
        case "ping":
            pingAt = .now
            Haptics.success()
        case "ex": partnerExercise = m.ex ?? ""
        default: break
        }
    }

    fileprivate func peerChanged(_ peer: MCPeerID, _ s: MCSessionState) {
        switch s {
        case .connected:
            state = .connected
            partnerName = peer.displayName
            browser.stopBrowsingForPeers()
            advertiser.stopAdvertisingPeer()
            send(Message(t: "hello", name: myName))
            Haptics.success()
        case .connecting: state = .connecting
        case .notConnected:
            if session.connectedPeers.isEmpty {
                state = .searching
                advertiser.startAdvertisingPeer()
                browser.startBrowsingForPeers()
            }
        @unknown default: break
        }
    }
}

extension DuoLink: MCSessionDelegate, MCNearbyServiceAdvertiserDelegate, MCNearbyServiceBrowserDelegate {
    nonisolated func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        Task { @MainActor in self.peerChanged(peerID, state) }
    }
    nonisolated func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        guard let m = try? JSONDecoder().decode(Message.self, from: data) else { return }
        Task { @MainActor in self.handle(m) }
    }
    nonisolated func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    nonisolated func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    nonisolated func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}

    nonisolated func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID, withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        Task { @MainActor in self.invite = (peerID, invitationHandler) }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        Task { @MainActor in
            if !self.nearby.contains(peerID) { self.nearby.append(peerID) }
        }
    }
    nonisolated func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        Task { @MainActor in self.nearby.removeAll { $0 == peerID } }
    }
}

struct DuoTimerView: View {
    let exerciseNames: [String]
    /// Planned sets per exercise (same order as exerciseNames). Empty = unknown: the rows then show
    /// a plain count, never a made-up target.
    var setTargets: [Int] = []

    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var appState
    @State private var link: DuoLink?
    @State private var mySets = 0
    @State private var exIndex = 0

    private var target: Int? {
        setTargets.indices.contains(exIndex) && setTargets[exIndex] > 0 ? setTargets[exIndex] : nil
    }

    private var exercise: String { exerciseNames.indices.contains(exIndex) ? exerciseNames[exIndex] : W3.t("Workout") }

    var body: some View {
        NavigationStack {
            Group {
                if let link {
                    switch link.state {
                    case .connected: connected(link)
                    default: searching(link)
                    }
                } else { ProgressView() }
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(W3.t("Shared timer"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button(Tr.t("Close")) { dismiss() } } }
        }
        .onAppear {
            guard link == nil else { return }
            let first = appState.profile.name.split(separator: " ").first.map(String.init) ?? ""
            let l = DuoLink(name: first)
            l.start()
            link = l
        }
        .onDisappear { link?.stop() }
    }

    // MARK: Finding the partner

    private func searching(_ link: DuoLink) -> some View {
        VStack(spacing: 18) {
            Image(systemName: "dot.radiowaves.left.and.right")
                .font(.pulse(size: 44, weight: .bold))
                .foregroundColor(Pulse.energy)
                .symbolEffect(.variableColor.iterative, options: .repeating)
                .padding(.top, 24)
            Text(link.state == .connecting ? W3.t("Connecting…") : W3.t("Looking for your partner nearby"))
                .font(.pulse(size: 18, weight: .bold))
                .foregroundColor(Pulse.textPrimary)
            Text(W3.t("Open the shared timer on both phones"))
                .font(.pulse(size: 13))
                .foregroundColor(Pulse.textSecondary)
            if let inv = link.invite {
                VStack(spacing: 10) {
                    Text(verbatim: W3.f("%@ wants to train together", inv.peer.displayName))
                        .font(.pulse(size: 16, weight: .semibold))
                        .foregroundColor(Pulse.textPrimary)
                    HStack(spacing: 10) {
                        Button(W3.t("Not now")) { link.answerInvite(false) }
                            .buttonStyle(.bordered).tint(Pulse.textPrimary)
                        Button(W3.t("Join")) { link.answerInvite(true) }
                            .buttonStyle(.borderedProminent).tint(Pulse.energy)
                    }
                    .font(.pulse(size: 16, weight: .semibold))
                    .frame(minHeight: 44)
                }
                .pulseSurface(radius: 16, padding: 14)
            }
            ForEach(link.nearby, id: \.self) { peer in
                Button { Haptics.light(); link.connect(peer) } label: {
                    HStack {
                        Image(systemName: "iphone").foregroundColor(Pulse.energy)
                        Text(verbatim: peer.displayName).font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                        Spacer()
                        Text(W3.t("Connect")).font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.energy)
                    }
                    .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .pulseSurface(radius: 14, padding: 12)
            }
            Text(W3.t("No internet needed"))
                .font(.pulse(size: 13))
                .foregroundColor(Pulse.textTertiary)
        }
    }

    // MARK: Connected

    private func connected(_ link: DuoLink) -> some View {
        VStack(spacing: 16) {
            HStack {
                Button { changeExercise(-1, link) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }
                    .disabled(exIndex == 0)
                Text(verbatim: exerciseNames.isEmpty ? exercise : Tr.exercise(exercise))
                    .font(.pulse(size: 18, weight: .bold))
                    .foregroundColor(Pulse.textPrimary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
                Button { changeExercise(1, link) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }
                    .disabled(exIndex >= exerciseNames.count - 1)
            }
            .foregroundColor(Pulse.textPrimary)

            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                let left = max(0, link.restEnd?.timeIntervalSince(ctx.date) ?? 0)
                ZStack {
                    Circle().stroke(Pulse.textTertiary.opacity(0.25), lineWidth: 12)
                    Circle()
                        .trim(from: 0, to: CGFloat(link.restTotal > 0 ? left / link.restTotal : 0))
                        .stroke(Pulse.positive, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 2) {
                        Text(verbatim: left > 0 ? String(format: "%d:%02d", Int(left) / 60, Int(left) % 60) : W3.t("Go"))
                            .font(.pulse(size: 40, weight: .bold))
                            .monospacedDigit()
                            .foregroundColor(Pulse.textPrimary)
                        Text(W3.t("shared rest")).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                    }
                }
                .frame(width: 200, height: 200)
            }

            let scale = target ?? max(mySets, link.partnerSets, 1)   // no plan: bars compare the two of you
            progressRow(W3.t("You"), mySets, Pulse.energy, scale: scale)
            progressRow(link.partnerName, link.partnerSets, Color(hex: "60A5FA"), scale: scale)
            // The partner moved to another exercise: say which, so the set counts aren't compared blindly.
            if !link.partnerExercise.isEmpty, exerciseNames.indices.contains(exIndex), link.partnerExercise != exerciseNames[exIndex] {
                Text(verbatim: "\(link.partnerName) · \(Tr.exercise(link.partnerExercise))")
                    .font(.pulse(size: 13))
                    .foregroundColor(Pulse.textSecondary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            // Re-checked every few seconds so the "ready" line goes away after 30 s on its own.
            TimelineView(.periodic(from: .now, by: 5)) { ctx in
                if let p = link.pingAt, ctx.date.timeIntervalSince(p) < 30 {
                    Text(verbatim: W3.f("%@ is ready", link.partnerName))
                        .font(.pulse(size: 15, weight: .semibold))
                        .foregroundColor(Pulse.positive)
                }
            }

            Button {
                Haptics.success()
                mySets += 1
                link.restTotal = 90
                link.restEnd = Date.now.addingTimeInterval(90)
                link.send(.init(t: "log", sets: mySets, end: link.restEnd?.timeIntervalSince1970))
            } label: {
                Label(W3.t("Log set"), systemImage: "checkmark")
                    .font(.pulse(size: 17, weight: .bold))
                    .frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(.borderedProminent)
            .tint(Pulse.energy)

            Button {
                Haptics.light()
                link.send(.init(t: "ping"))
            } label: {
                Text(verbatim: W3.f("Tell %@: I'm ready", link.partnerName))
                    .font(.pulse(size: 16, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(.bordered)
            .tint(Pulse.textPrimary)
        }
    }

    private func progressRow(_ who: String, _ sets: Int, _ color: Color, scale: Int) -> some View {
        HStack(spacing: 10) {
            Text(verbatim: who).font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.textPrimary).frame(width: 90, alignment: .leading).lineLimit(1)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Pulse.textTertiary.opacity(0.25))
                    Capsule().fill(color).frame(width: g.size.width * min(1, CGFloat(sets) / CGFloat(max(1, scale))))
                }
            }
            .frame(height: 10)
            Text(verbatim: target.map { "\(sets)/\($0)" } ?? "\(sets)").font(.pulse(size: 14, weight: .bold)).monospacedDigit().foregroundColor(Pulse.textSecondary)
        }
        .frame(minHeight: 28)
    }

    private func changeExercise(_ by: Int, _ link: DuoLink) {
        let n = exIndex + by
        guard exerciseNames.indices.contains(n) else { return }
        exIndex = n
        mySets = 0
        link.send(.init(t: "ex", ex: exerciseNames[n]))
        link.send(.init(t: "log", sets: 0))
    }
}

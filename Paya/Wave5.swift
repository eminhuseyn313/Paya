import SwiftUI
import SwiftData

// MARK: - Backlog wave 5 (Dec 23, Emin's picks: 2B, 3A, 4B, 6A)
//
// 2B Supplements in the workout, chip on the first rest: a before-workout dose (creatine,
//    caffeine…) that is still due shows as one small chip with "I took it" on the first rest
//    of the session. Taking it uses the same DoseStore.take as Sağlamlıq.
// 3A Supplements on Apple Watch, one list with medicines: today's supplement doses are sent
//    to the Watch with the medicines; the Watch's existing "Taken" button logs them.
// 4B Stopwatch as its own tool (Workout tools → Stopwatch) with laps.
// 6A Gym Duo share as a picture: you and your friend side by side, training days, lead,
//    days left and the stake. Replaces the text-only share; the text goes along as caption.

// MARK: 2B · Rest chip

struct RestDoseChip: View {
    @Environment(\.modelContext) private var modelContext
    @State private var slot: DoseSlot?
    @State private var done = false

    var body: some View {
        Group {
            if let slot {
                HStack(spacing: 10) {
                    Capsule()
                        .fill(LinearGradient(colors: [Color(hex: slot.colorHex), Color(hex: slot.colorHex), .white, .white],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(width: 26, height: 14)
                    Text(verbatim: slot.dose.isEmpty ? slot.name : "\(slot.name) · \(slot.dose)")
                        .font(.pulse(size: 14, weight: .semibold))
                        .foregroundColor(Pulse.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if done {
                        Image(systemName: "checkmark.circle.fill").foregroundColor(Pulse.positive)
                    } else {
                        Button(BW.t("I took it")) {
                            DoseStore.take(slot, context: modelContext)
                            Haptics.success()
                            done = true
                        }
                        .font(.pulse(size: 14, weight: .bold))
                        .frame(minHeight: 44)
                    }
                }
                .padding(.horizontal, 12)
                .background(RoundedRectangle(cornerRadius: 14).fill(Pulse.energy.opacity(0.12)))
                .accessibilityElement(children: .combine)
            } else {
                // A 1 pt placeholder so .task runs: an empty Group never appears.
                Color.clear.frame(width: 1, height: 1)
            }
        }
        .task { load() }
    }

    /// One chip per workout: only on the first rest, only while a before-workout dose is due.
    private func load() {
        guard let start = ActiveSessionStore.load()?.startTime else { return }
        let session = String(Int(start.timeIntervalSince1970))
        let restNow = Int(Date().timeIntervalSince1970) - SmartRestCoach.shared.elapsed
        let d = UserDefaults.standard
        if d.string(forKey: "wave5_dosechip_session") != session {
            d.set(session, forKey: "wave5_dosechip_session")
            d.set(restNow, forKey: "wave5_dosechip_rest")
        } else if abs(d.integer(forKey: "wave5_dosechip_rest") - restNow) > 20 {
            return   // a later rest: the chip only shows on the first one
        }
        slot = DoseStore.slots(context: modelContext).first { $0.when == .beforeWorkout && $0.state == .due }
    }
}

// MARK: 3A · Watch list (supplements next to medicines)

enum WatchDoseBridge {
    static let prefix = "dose:"

    /// Today's supplement doses as Watch rows (same shape as medicine rows).
    @MainActor
    static func supplementRows(context: ModelContext) -> [[String: Any]] {
        DoseStore.slots(context: context)
            .filter { $0.kind == .supplement && $0.state != .skipped }
            .map { s in
                ["id": prefix + s.id,
                 "name": s.name,
                 "dose": s.time.isEmpty ? s.dose : (s.dose.isEmpty ? s.time : "\(s.dose) · \(s.time)"),
                 "taken": s.state == .taken]
            }
    }

    /// A "Taken" tap on the Watch for a supplement row. Returns false when the id is a medicine's.
    @MainActor
    static func handle(id: String, context: ModelContext) -> Bool {
        guard id.hasPrefix(prefix) else { return false }
        let slotId = String(id.dropFirst(prefix.count))
        if let s = DoseStore.slots(context: context).first(where: { $0.id == slotId }), s.state != .taken {
            DoseStore.take(s, context: context)
        }
        return true
    }
}

// MARK: 4B · Stopwatch tool

struct StopwatchSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var startedAt: Date?
    @State private var banked: TimeInterval = 0
    @State private var laps: [TimeInterval] = []

    private var running: Bool { startedAt != nil }
    private func elapsed(_ now: Date) -> TimeInterval { banked + (startedAt.map { now.timeIntervalSince($0) } ?? 0) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                TimelineView(.periodic(from: .now, by: 0.1)) { ctx in
                    Text(verbatim: Self.format(elapsed(ctx.date), tenths: true))
                        .font(.system(size: 64, weight: .light, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(Pulse.textPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 24)
                        .accessibilityLabel(Text(verbatim: Self.format(elapsed(ctx.date), tenths: false)))
                }
                HStack(spacing: 12) {
                    Button {
                        Haptics.light()
                        if running { laps.insert(elapsed(.now), at: 0) } else { reset() }
                    } label: {
                        Text(running ? W3.t("Lap") : W3.t("Reset"))
                            .font(.pulse(size: 17, weight: .semibold))
                            .frame(maxWidth: .infinity, minHeight: 52)
                    }
                    .buttonStyle(.bordered)
                    .tint(Pulse.textPrimary)
                    .disabled(!running && banked == 0)

                    Button {
                        Haptics.success()
                        if let s = startedAt { banked += Date.now.timeIntervalSince(s); startedAt = nil }
                        else { startedAt = .now }
                        UIApplication.shared.isIdleTimerDisabled = startedAt != nil
                    } label: {
                        Text(running ? W3.t("Stop") : W3.t("Begin"))
                            .font(.pulse(size: 17, weight: .bold))
                            .frame(maxWidth: .infinity, minHeight: 52)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(running ? Pulse.critical : Pulse.energy)
                }
                List {
                    ForEach(Array(laps.enumerated()), id: \.offset) { i, t in
                        let previous = i + 1 < laps.count ? laps[i + 1] : 0
                        HStack {
                            Text(verbatim: W3.f("Lap %lld", laps.count - i)).font(.pulse(size: 15)).foregroundColor(Pulse.textSecondary)
                            Spacer()
                            Text(verbatim: Self.format(t - previous, tenths: true)).font(.pulse(size: 17, weight: .semibold)).monospacedDigit()
                        }
                        .frame(minHeight: 44)
                    }
                }
                .listStyle(.plain)
                .overlay { if laps.isEmpty { Text(W3.t("Laps show here")).font(.pulse(size: 14)).foregroundColor(Pulse.textTertiary) } }
            }
            .padding(.horizontal, 16)
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(W3.t("Stopwatch"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button(Tr.t("Close")) { dismiss() } } }
            .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        }
    }

    private func reset() { banked = 0; laps = []; startedAt = nil }

    static func format(_ t: TimeInterval, tenths: Bool) -> String {
        let total = max(0, t)
        let m = Int(total) / 60, s = Int(total) % 60, d = Int((total * 10).truncatingRemainder(dividingBy: 10))
        return tenths ? String(format: "%d:%02d.%d", m, s, d) : String(format: "%d:%02d", m, s)
    }
}

// MARK: 6A · Gym Duo share picture (face to face)

struct CrewShareCard: View {
    let me: CrewPerson
    let versus: CrewPerson
    let myDays: Int
    let theirDays: Int
    let daysLeft: Int?
    let stake: String?
    let myPicture: UIImage?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                side(me, myDays, picture: myPicture, top: "3A2216")
                side(versus, theirDays, picture: CrewPhotoStore.shared.photo(for: versus), top: "16263A")
            }
            VStack(spacing: 4) {
                Text(verbatim: leadLine)
                    .font(.pulse(size: 20, weight: .bold))
                    .foregroundColor(.white)
                Text(verbatim: [daysLeft.map { W3.f("%lld days left", $0) }, stake.map { W3.f("Loser: %@", $0) }]
                        .compactMap { $0 }.joined(separator: " · "))
                    .font(.pulse(size: 15))
                    .foregroundColor(Color.white.opacity(0.7))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                Text(verbatim: "PAYA · " + BW.t("Gym Duo").uppercased())
                    .font(.pulse(size: 13, weight: .heavy))
                    .foregroundColor(Color(hex: "FF7A45"))
                    .padding(.top, 6)
            }
            .padding(18)
            .frame(maxWidth: .infinity)
            .background(Color(hex: "151922"))
        }
        .frame(width: 360)
        .clipShape(RoundedRectangle(cornerRadius: 28))
    }

    private var leadLine: String {
        let diff = myDays - theirDays
        if diff == 0 { return BW.t("Level") }
        let leader = diff > 0 ? me.name : versus.name
        return W3.f("%@ leads by %lld days", leader, abs(diff))
    }

    private func side(_ p: CrewPerson, _ days: Int, picture: UIImage?, top: String) -> some View {
        VStack(spacing: 8) {
            Group {
                if let picture { Image(uiImage: picture).resizable().scaledToFill() }
                else {
                    Text(verbatim: String(p.name.prefix(1)).uppercased())
                        .font(.pulse(size: 34, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color(hex: p.colorHex))
                }
            }
            .frame(width: 84, height: 84)
            .clipShape(Circle())
            Text(verbatim: p.name).font(.pulse(size: 15, weight: .semibold)).foregroundColor(.white).lineLimit(1)
            Text(verbatim: "\(days)").font(.pulse(size: 48, weight: .bold)).monospacedDigit().foregroundColor(.white)
            Text(BW.t("training days")).font(.pulse(size: 13)).foregroundColor(Color.white.opacity(0.7))
        }
        .padding(.vertical, 22)
        .frame(maxWidth: .infinity)
        .background(LinearGradient(colors: [Color(hex: top), Color(hex: "1E2330")], startPoint: .top, endPoint: .bottom))
    }
}

/// The Share button on the Gym Duo screen: a picture of the card, with the old text as caption.
struct CrewPictureShareButton: View {
    let me: CrewPerson
    let versus: CrewPerson
    let days: [String]
    let text: String

    @Environment(\.modelContext) private var modelContext
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                ShareLink(item: Image(uiImage: image), message: Text(verbatim: text),
                          preview: SharePreview(BW.t("Gym Duo"), image: Image(uiImage: image))) { label }
            } else {
                ShareLink(item: text) { label }
            }
        }
        .task(id: days) { render() }
    }

    private var label: some View {
        Text(BW.t("Share")).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.onFill)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(Pulse.energy, in: RoundedRectangle(cornerRadius: 14))
    }

    private func render() {
        let crew = CrewService.shared.crew
        var left: Int?
        if let end = crew.flatMap({ CrewDay.date($0.endsOn) }) {
            left = max(0, Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now), to: end).day ?? 0)
        }
        let card = CrewShareCard(me: me, versus: versus,
                                 myDays: Int(me.total(.days, over: days) ?? 0),
                                 theirDays: Int(versus.total(.days, over: days) ?? 0),
                                 daysLeft: left, stake: crew?.stake, myPicture: myCrewPicture(modelContext).flatMap { CrewPhotoStore.portrait($0) })
        let r = ImageRenderer(content: card)
        r.scale = 3
        image = r.uiImage
    }
}

// MARK: 5A · Dose streak share: the filling jar (Emin's round-2 pick)

/// A glass jar that gets one capsule per day of the streak (up to 30 shown), in the colours
/// of today's supplements and medicines. Shared as a picture from the "all taken" sheet.
struct DoseJarCard: View {
    let streak: Int
    let colors: [String]

    var body: some View {
        VStack(spacing: 14) {
            Text(verbatim: "PAYA · " + W3.t("Doses").uppercased())
                .font(.pulse(size: 13, weight: .heavy))
                .foregroundColor(Color.white.opacity(0.6))
            ZStack(alignment: .bottom) {
                // Jar
                UnevenRoundedRectangle(bottomLeadingRadius: 34, bottomTrailingRadius: 34)
                    .stroke(Color.white.opacity(0.35), lineWidth: 4)
                    .frame(width: 170, height: 200)
                // Capsules, 5 to a row from the bottom
                ZStack(alignment: .bottomLeading) {
                    ForEach(0..<min(30, streak), id: \.self) { i in
                        capsule(colors.isEmpty ? "FF7A45" : colors[i % colors.count])
                            .rotationEffect(.degrees(Double((i * 37) % 50) - 25))
                            .offset(x: CGFloat(i % 5) * 28 + 8, y: -CGFloat(i / 5) * 26 - 10)
                    }
                }
                .frame(width: 162, height: 196, alignment: .bottomLeading)
                // Lid
                RoundedRectangle(cornerRadius: 6).fill(Color(hex: "A3AAB7"))
                    .frame(width: 190, height: 16)
                    .offset(y: -206)
            }
            .frame(height: 230, alignment: .bottom)
            Text(verbatim: W3.f("%lld days", streak))
                .font(.pulse(size: 44, weight: .bold))
                .monospacedDigit()
                .foregroundColor(.white)
            Text(W3.t("one capsule a day into the jar"))
                .font(.pulse(size: 15))
                .foregroundColor(Color.white.opacity(0.7))
        }
        .padding(28)
        .frame(width: 360)
        .background(LinearGradient(colors: [Color(hex: "1E1420"), Color(hex: "151922")], startPoint: .top, endPoint: .bottom))
        .clipShape(RoundedRectangle(cornerRadius: 28))
    }

    private func capsule(_ hex: String) -> some View {
        Capsule()
            .fill(LinearGradient(stops: [.init(color: Color(hex: hex), location: 0), .init(color: Color(hex: hex), location: 0.5),
                                         .init(color: .white, location: 0.5), .init(color: .white, location: 1)],
                                 startPoint: .leading, endPoint: .trailing))
            .frame(width: 26, height: 13)
    }
}

struct DoseJarShareButton: View {
    let streak: Int
    @Environment(\.modelContext) private var modelContext
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image, streak > 0 {
                ShareLink(item: Image(uiImage: image), preview: SharePreview(W3.f("%lld days", streak), image: Image(uiImage: image))) {
                    Label(BW.t("Share"), systemImage: "square.and.arrow.up")
                        .font(.pulse(size: 16, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.bordered)
                .tint(Pulse.textPrimary)
            } else {
                // A 1 pt placeholder so .task runs: an empty Group never appears.
                Color.clear.frame(width: 1, height: 1)
            }
        }
        .task {
            var seen = Set<String>()
            let colors = DoseStore.slots(context: modelContext).map(\.colorHex).filter { seen.insert($0).inserted }
            let r = ImageRenderer(content: DoseJarCard(streak: streak, colors: colors))
            r.scale = 3
            image = r.uiImage
        }
    }
}

import SwiftUI
import SwiftData

// MARK: - Backlog U3 B (Emin, Dec 24): "Zalımdakı avadanlıq" as picture tiles
// Tick what your gym has. Plans stop using what it doesn't have: the current plan's
// exercises swap to a listed alternative that fits, and new plans pick fitting ones.
// Only applies with "Full gym"; home and bodyweight already have their own rules.

enum GymGear: String, CaseIterable, Identifiable, Codable {
    case barbell, dumbbell, cable, smith, legPress, hackSquat, legMachine, pecDeck, pullupBar, dipBars, kettlebell, otherMachine
    // Gym Guide 5B (Emin: "Daha çox avadanlıq: B Qruplu siyahı"): 14 more, shown in groups.
    case trapBar, ezBar, band, trx, plyoBox, sled, abWheel, fitball, medBall, jumpRope, preacherBench, hyperextension, adductor, treadmill
    var id: String { rawValue }

    /// Groups for the list (free weights, machines, bodyweight, small tools, cardio).
    struct GearGroup: Identifiable { let title: String; let items: [GymGear]; var id: String { title } }
    static var groups: [GearGroup] {
        [GearGroup(title: NCopy.t("Free weights", "Sərbəst çəki"), items: [.barbell, .dumbbell, .kettlebell, .trapBar, .ezBar]),
         GearGroup(title: NCopy.t("Machines", "Aparatlar"), items: [.cable, .smith, .legPress, .hackSquat, .legMachine, .pecDeck, .preacherBench, .hyperextension, .adductor, .otherMachine]),
         GearGroup(title: NCopy.t("Bodyweight", "Bədən çəkisi"), items: [.pullupBar, .dipBars]),
         GearGroup(title: NCopy.t("Small tools", "Kiçik alətlər"), items: [.band, .trx, .plyoBox, .abWheel, .fitball, .medBall]),
         GearGroup(title: NCopy.t("Cardio", "Kardio"), items: [.treadmill, .sled, .jumpRope])]
    }

    var title: String {
        switch self {
        case .barbell: return NCopy.t("Barbell", "Ştanq")
        case .dumbbell: return NCopy.t("Dumbbells", "Hantel")
        case .cable: return NCopy.t("Cable", "Blok")
        case .smith: return NCopy.t("Smith", "Smith")
        case .legPress: return NCopy.t("Leg press", "Leg press")
        case .hackSquat: return NCopy.t("Hack squat", "Hack squat")
        case .legMachine: return NCopy.t("Leg curl / ext.", "Ayaq aparatı")
        case .pecDeck: return NCopy.t("Pec deck", "Pec deck")
        case .pullupBar: return NCopy.t("Pull-up bar", "Turnik")
        case .dipBars: return NCopy.t("Dip bars", "Brus")
        case .kettlebell: return NCopy.t("Kettlebell", "Girya")
        case .otherMachine: return NCopy.t("Other machines", "Digər aparatlar")
        case .trapBar: return NCopy.t("Trap bar", "Trap bar")
        case .ezBar: return NCopy.t("EZ bar", "EZ ştanq")
        case .band: return NCopy.t("Resistance band", "Rezin lent")
        case .trx: return NCopy.t("TRX straps", "TRX")
        case .plyoBox: return NCopy.t("Plyo box", "Tullanma qutusu")
        case .sled: return NCopy.t("Sled", "Sled")
        case .abWheel: return NCopy.t("Ab wheel", "Qarın təkəri")
        case .fitball: return NCopy.t("Swiss ball", "Fitbol")
        case .medBall: return NCopy.t("Medicine ball", "Medbol")
        case .jumpRope: return NCopy.t("Jump rope", "Kəndir")
        case .preacherBench: return NCopy.t("Preacher bench", "Skott skamyası")
        case .hyperextension: return NCopy.t("Back extension", "Hiperekstenziya")
        case .adductor: return NCopy.t("Adductor machine", "Adduktor aparatı")
        case .treadmill: return NCopy.t("Treadmill", "Qaçış zolağı")
        }
    }

    var symbol: String {
        switch self {
        case .barbell: return "figure.strengthtraining.traditional"
        case .dumbbell: return "dumbbell.fill"
        case .cable: return "arrow.up.and.down"
        case .smith: return "rectangle.split.3x1"
        case .legPress: return "figure.step.training"
        case .hackSquat: return "figure.strengthtraining.functional"
        case .legMachine: return "figure.walk"
        case .pecDeck: return "figure.arms.open"
        case .pullupBar: return "figure.climbing"
        case .dipBars: return "figure.core.training"
        case .kettlebell: return "scalemass.fill"
        case .otherMachine: return "gearshape.2.fill"
        case .trapBar: return "hexagon"
        case .ezBar: return "line.diagonal"
        case .band: return "lasso"
        case .trx: return "arrow.down.to.line"
        case .plyoBox: return "shippingbox.fill"
        case .sled: return "figure.strengthtraining.functional"
        case .abWheel: return "circle.circle"
        case .fitball: return "circle.fill"
        case .medBall: return "basketball.fill"
        case .jumpRope: return "figure.jumprope"
        case .preacherBench: return "chair.fill"
        case .hyperextension: return "figure.core.training"
        case .adductor: return "figure.cooldown"
        case .treadmill: return "figure.run"
        }
    }

    /// The one piece of gear an exercise needs, read from its name. nil = nothing needed.
    static func needed(by exercise: String) -> GymGear? {
        let n = exercise.lowercased()
        if n.contains("smith") { return .smith }
        if n.contains("trap bar") || n.contains("hex bar") { return .trapBar }
        if n.contains("ez bar") || n.contains("ez-bar") || n.contains("ez curl") { return .ezBar }
        if n.contains("preacher") { return .preacherBench }
        if n.contains("hyperextension") || n.contains("back extension") { return .hyperextension }
        if n.contains("adductor") || n.contains("abductor") { return .adductor }
        if n.contains("trx") || n.contains("suspension") { return .trx }
        if n.contains("box jump") { return .plyoBox }
        if n.contains("ab wheel") || n.contains("ab roller") { return .abWheel }
        if n.contains("leg press") { return .legPress }
        if n.contains("hack squat") { return .hackSquat }
        if n.contains("leg curl") || n.contains("leg extension") { return .legMachine }
        if n.contains("pec deck") || n.contains("machine fly") || n.contains("fly machine") || n.contains("rear delt machine") { return .pecDeck }
        switch ExerciseEquipmentTag.classify(exercise) {
        case .cable: return .cable
        case .barbell: return .barbell
        case .dumbbell: return .dumbbell
        case .kettlebell: return .kettlebell
        case .band: return .band
        case .machine: return .otherMachine
        case .bodyweight:
            if n.contains("dip") { return .dipBars }
            if (n.contains("pull-up") || n.contains("chin-up") || n.contains("hanging")) { return .pullupBar }
            return nil
        }
    }
}

@MainActor
enum GymInventory {
    private static var key: String { "gym_missing_\(ActiveProfile.id?.uuidString ?? "default")" }

    static var missing: Set<GymGear> {
        get { Set((UserDefaults.standard.stringArray(forKey: key) ?? []).compactMap(GymGear.init(rawValue:))) }
        set { UserDefaults.standard.set(newValue.map(\.rawValue).sorted(), forKey: key) }
    }

    static func has(_ exercise: String) -> Bool {
        guard let g = GymGear.needed(by: exercise) else { return true }
        return !missing.contains(g)
    }

    /// Swaps the current plan's exercises that need missing gear to the first listed alternative that fits.
    /// Returns how many were swapped. The old name stays as an alternative, so nothing is lost.
    @discardableResult
    static func applyToPlan(context: ModelContext) -> Int {
        guard !missing.isEmpty else { return 0 }
        let pid = ActiveProfile.id
        let sessions = (try? context.fetch(FetchDescriptor<CustomSession>())) ?? []
        var swapped = 0
        for s in sessions where s.profileId == pid || pid == nil {
            for ex in s.exercises where !has(ex.exerciseName) {
                guard let alt = ex.alternatives.first(where: { has($0) }) else { continue }
                let old = ex.exerciseName
                ex.exerciseName = alt
                ex.alternatives = [old] + ex.alternatives.filter { $0 != alt && $0 != old }
                swapped += 1
            }
        }
        if swapped > 0 { try? context.save() }
        return swapped
    }
}

struct GymInventoryView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var missing: Set<GymGear> = []
    @State private var result: Int?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: HomeSpace.gridGap), count: 3)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HomeSpace.cardGap) {
                // Gym Guide 5B: grouped list with a switch per item (was 12 tiles).
                ForEach(GymGear.groups) { group in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: group.title.uppercased())
                            .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                            .padding(.bottom, 6)
                        VStack(spacing: 0) {
                            ForEach(group.items) { g in row(g) }
                        }
                        .padding(.horizontal, HomeSpace.cardPadding)
                        .background(RoundedRectangle(cornerRadius: 16).fill(Pulse.surfaceFallback))
                    }
                }
                if let result {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill").foregroundColor(Pulse.positive)
                        Text(verbatim: result == 0
                             ? NCopy.t("Your plan already fits", "Planın artıq uyğundur")
                             : NCopy.f("Plan: %lld exercises changed", "Plan: %lld hərəkət dəyişdi", result))
                            .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                    .padding(.horizontal, 14)
                    .pulseSurface()
                }
            }
            .padding(16)
        }
        .background(Pulse.canvas.ignoresSafeArea())
        .navigationTitle(Text(verbatim: NCopy.t("My gym", "Zalım")))
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            Button {
                GymInventory.missing = missing
                result = GymInventory.applyToPlan(context: modelContext)
                Haptics.success()
            } label: {
                Text(verbatim: NCopy.t("Save", "Saxla"))
                    .font(.pulse(size: 16, weight: .semibold)).foregroundColor(.white)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(RoundedRectangle(cornerRadius: 16).fill(Pulse.energy))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16).padding(.bottom, 8)
        }
        .onAppear { missing = GymInventory.missing }
    }

    private func row(_ g: GymGear) -> some View {
        let on = !missing.contains(g)
        return Toggle(isOn: Binding(get: { on }, set: { v in
            Haptics.light()
            if v { missing.remove(g) } else { missing.insert(g) }
            result = nil
        })) {
            Label { Text(verbatim: g.title).font(.pulse(size: 15)).foregroundColor(Pulse.textPrimary) }
                icon: { Image(systemName: g.symbol).foregroundColor(on ? Pulse.energy : Pulse.textTertiary) }
        }
        .tint(Pulse.energy)
        .frame(minHeight: 48)
    }

    private func tile(_ g: GymGear) -> some View {
        let on = !missing.contains(g)
        return Button {
            Haptics.light()
            if on { missing.insert(g) } else { missing.remove(g) }
            result = nil
        } label: {
            VStack(spacing: 6) {
                Image(systemName: g.symbol).font(.system(size: 26, weight: .semibold))
                    .foregroundColor(on ? Pulse.energy : Pulse.textTertiary)
                Text(verbatim: g.title).font(.pulse(size: 13, weight: .semibold))
                    .foregroundColor(on ? Pulse.textPrimary : Pulse.textTertiary)
                    .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, minHeight: 96)
            .background(RoundedRectangle(cornerRadius: 16).fill(Pulse.surfaceFallback))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(on ? Pulse.energy : Color.clear, lineWidth: 2))
            .opacity(on ? 1 : 0.55)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: g.title))
        .accessibilityValue(Text(verbatim: on ? NCopy.t("in my gym", "zalımda var") : NCopy.t("not in my gym", "zalımda yoxdur")))
    }
}

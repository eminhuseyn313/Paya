import Foundation

// MARK: - Plain words for "what does this number mean?"
//
// Shown under the weight stepper, on the watch and in the number pad, so nobody has to
// guess whether 20 means one dumbbell, both dumbbells, the bar plus plates, or a stack pin.

enum LoadHintText {

    /// Very short ("per hand", "total on bar"). nil when the number is obvious.
    static func short(for p: LoadProfile, cable: CablePulley = .oneToOne) -> String? {
        if p.isAssisted { return Tr.t("help you get (less is harder)") }
        switch p.entry {
        case .perHand: return Tr.t("per hand")
        case .singleImplement:
            return p.equipment == .kettlebell ? Tr.t("one kettlebell") : (p.equipment == .dumbbell ? Tr.t("one dumbbell") : nil)
        case .totalOnBar: return Tr.t("total on bar")
        case .plates: return Tr.t("plates + sled")
        case .stack:
            if p.equipment == .cable { return cable == .twoToOne ? Tr.t("stack · 2:1 pulley") : Tr.t("stack") }
            return p.equipment == .machineStack ? Tr.t("stack") : nil
        case .addedWeight: return Tr.t("added weight")
        case .assistance: return Tr.t("help you get (less is harder)")
        case .none: return nil
        }
    }

    /// Longer sentence for the info row inside the exercise menu.
    static func sentence(for p: LoadProfile, cable: CablePulley = .oneToOne, useLbs: Bool) -> String? {
        let bar = useLbs ? "45 lb" : "20 kg"
        if p.isAssisted { return Tr.t("Enter the weight that HELPS you. Less help means a harder set.") }
        switch p.entry {
        case .perHand: return Tr.t("Enter the weight of ONE dumbbell. Volume counts both.")
        case .singleImplement: return Tr.t("Enter the weight of the one dumbbell or handle you hold.")
        case .totalOnBar: return Tr.f("Enter the total on the bar: the bar (%@) plus the plates on both sides.", bar)
        case .plates: return Tr.t("Enter the plates you loaded, plus the sled if it has weight.")
        case .stack:
            if p.equipment == .cable {
                return cable == .twoToOne
                    ? Tr.t("Enter the stack number. With a 2:1 pulley only half of it reaches your hand.")
                    : Tr.t("Enter the number on the stack pin.")
            }
            return Tr.t("Enter the number on the stack pin.")
        case .addedWeight: return Tr.t("Enter ONLY the extra weight (belt, vest). Your body weight is added for you.")
        case .assistance, .none: return nil
        }
    }
}

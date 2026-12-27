import SwiftUI

// MARK: - Portion sheet
//
// One job: pick how much, then Add. Big minus / plus buttons (56 pt), one-tap units
// (1 slice, 1 cup, 100 g) and live calories. Starts at the amount you ate last time.

struct QuickFoodChoice: Identifiable {
    let id = UUID()
    let food: CommonFood
    var imageURL: URL? = nil
    var detail: String? = nil
}

struct QuickPortionSheet: View {
    @Environment(\.dismiss) private var dismiss

    let choice: QuickFoodChoice
    /// (food, grams, amount text such as "2 slices (56 g)")
    let onAdd: (CommonFood, Double, String) -> Void

    @State private var picker: PortionPicker

    init(choice: QuickFoodChoice, onAdd: @escaping (CommonFood, Double, String) -> Void) {
        self.choice = choice
        self.onAdd = onAdd
        _picker = State(initialValue: PortionPicker(food: choice.food, lastGrams: FoodMemoryStore.lastGrams(for: choice.food.id)))
    }

    private var nutrients: FoodNutrients { picker.nutrients }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    header
                    energyBlock
                    stepper
                    unitChips
                    addButton
                }
                .padding(16)
            }
            .navigationTitle(Tr.t("How much?"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(Tr.t("Cancel")) { dismiss() }
                        .frame(minHeight: 44)
                }
            }
        }
        .presentationDetents([.large])
    }

    // MARK: Pieces

    private var header: some View {
        VStack(spacing: 8) {
            if let url = choice.imageURL {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFit()
                    } else {
                        Text(verbatim: choice.food.emoji).font(.pulse(size: 48))
                    }
                }
                .frame(width: 72, height: 72)
                .clipShape(RoundedRectangle(cornerRadius: 14))
            } else {
                Text(verbatim: choice.food.emoji).font(.pulse(size: 56))
            }
            Text(verbatim: Tr.t(choice.food.name))   // Dec 27: the name in the app's language
                .font(.pulse(.headline))
                .foregroundColor(Pulse.textPrimary)
                .multilineTextAlignment(.center)
            if !choice.food.original.isEmpty {
                Text(verbatim: choice.food.original)
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }
            if let detail = choice.detail {
                Text(verbatim: detail)
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }
        }
    }

    private var energyBlock: some View {
        VStack(spacing: 8) {
            Text(verbatim: "\(Int(nutrients.kcal.rounded()))")
                .font(.pulse(size: 44, weight: .bold, design: .rounded))
                .foregroundColor(Pulse.textPrimary)
                .monospacedDigit()
                .contentTransition(.numericText())
            Text(Tr.t("kcal"))
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
            HStack(spacing: 8) {
                macroChip(Tr.f("Protein %lld g", Int(nutrients.protein.rounded())), color: Pulse.nutrition)
                macroChip(Tr.f("Carbs %lld g", Int(nutrients.carbs.rounded())), color: Pulse.hydration)
                macroChip(Tr.f("Fat %lld g", Int(nutrients.fat.rounded())), color: Pulse.energy)
            }
        }
    }

    private func macroChip(_ text: String, color: Color) -> some View {
        Text(verbatim: text)
            .font(.pulse(size: 13, weight: .semibold))
            .foregroundColor(Pulse.textPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 10)
            .frame(minHeight: 32)
            .background(color.opacity(0.18), in: Capsule())
    }

    @State private var typing = false
    @State private var typed = ""
    @FocusState private var typeFocus: Bool

    private func applyTyped() {
        let v = Double(typed.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces))
        if let v, v > 0, v <= 5000 { picker.setQuantity(v) }
        typing = false
    }

    private var stepper: some View {
        HStack(spacing: 16) {
            roundButton(symbol: "minus", label: Tr.t("Less")) {
                picker.decrease(); Haptics.select()
            }
            // Dec 27 (backlog "free-number box on portion sheet"): tap the amount to type any number.
            Group {
                if typing {
                    TextField("", text: $typed)
                        .keyboardType(.decimalPad)
                        .focused($typeFocus)
                        .font(.pulse(size: 22, weight: .bold, design: .rounded))
                        .multilineTextAlignment(.center)
                        .onSubmit(applyTyped)
                        .onChange(of: typeFocus) { _, on in if !on { applyTyped() } }
                } else {
                    Button {
                        let q = picker.quantity
                        typed = q == q.rounded() ? String(Int(q)) : String(q)
                        typing = true
                        typeFocus = true
                    } label: {
                        VStack(spacing: 2) {
                            Text(verbatim: picker.amountText)
                                .font(.pulse(size: 22, weight: .bold, design: .rounded))
                                .foregroundColor(Pulse.textPrimary)
                                .multilineTextAlignment(.center)
                                .minimumScaleFactor(0.7)
                                .lineLimit(2)
                            Image(systemName: "pencil").font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(Text(verbatim: NCopy.t("Type an amount", "Miqdarı yaz")))
                }
            }
            .frame(maxWidth: .infinity, minHeight: 56)
            roundButton(symbol: "plus", label: Tr.t("More")) {
                picker.increase(); Haptics.select()
            }
        }
        .padding(12)
        .background(Pulse.surfaceElevatedFallback, in: RoundedRectangle(cornerRadius: 20))
    }

    private func roundButton(symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.pulse(size: 22, weight: .bold))
                .foregroundColor(Pulse.onFill)
                .frame(width: 56, height: 56)
                .background(Pulse.nutrition, in: Circle())
        }
        .buttonStyle(PulsePress())
        .accessibilityLabel(label)
    }

    private var unitChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(choice.food.portions.enumerated()), id: \.offset) { index, portion in
                    unitChip(title: Tr.f("1 %@ · %lld g", PortionUnitAz.label(portion.unit), Int(portion.grams.rounded())),
                             selected: picker.mode == .portion(index)) {
                        picker.select(portion: index)
                    }
                }
                unitChip(title: choice.food.isLiquid ? Tr.t("100 ml") : Tr.t("100 g"),
                         selected: picker.mode == .grams && picker.quantity == 100) {
                    picker.preset100()
                }
                unitChip(title: choice.food.isLiquid ? Tr.t("Millilitres") : Tr.t("Grams"),
                         selected: picker.mode == .grams && picker.quantity != 100) {
                    picker.selectGrams()
                }
            }
        }
    }

    private func unitChip(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            action(); Haptics.select()
        } label: {
            Text(verbatim: title)
                .font(.pulse(size: 15, weight: .semibold))
                .foregroundColor(selected ? Pulse.onFill : Pulse.textPrimary)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(selected ? Pulse.nutrition : Pulse.surfaceElevatedFallback, in: Capsule())
        }
        .buttonStyle(PulsePress())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var addButton: some View {
        Button {
            onAdd(choice.food, picker.grams, picker.amountText)
            dismiss()
        } label: {
            Text(Tr.f("Add · %lld kcal", Int(nutrients.kcal.rounded())))
                .font(.pulse(size: 20, weight: .bold, design: .rounded))
                .foregroundColor(Pulse.onFill)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(Pulse.positive, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(PulsePrimaryPress())
    }
}

import SwiftUI

// MARK: - Food Quick Picker Sheet
//
// Presented from the dashboard's "Log food" chip and nudge cards.
// Shows all food-logging methods as large tap targets so the user
// picks how they want to log, then deep-links to the Nutrition tab
// with the right sheet auto-opened.

struct FoodQuickPickerSheet: View {

    let onPick: (AppState.NutritionAction) -> Void

    private let options: [(AppState.NutritionAction, String, String, String)] = [
        (.describe, "mic.fill", Tr.t("Describe it"), Tr.t("Say what you ate — AI estimates nutrition")),
        (.scan, "barcode.viewfinder", Tr.t("Scan barcode"), Tr.t("Instant lookup from product database")),
        (.photo, "camera.fill", Tr.t("Photo estimate"), Tr.t("Take a photo — AI identifies the food")),
        (.search, "magnifyingglass", Tr.t("Search food"), Tr.t("Browse the food database")),
        (.label, "doc.text.viewfinder", Tr.t("Scan label"), Tr.t("Read a nutrition facts label")),
        (.manual, "square.and.pencil", Tr.t("Manual entry"), Tr.t("Enter calories & macros directly")),
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                // Describe / Photo rely on an external AI service, which this version
                // does not ship (FeatureFlags.externalAI) — hide them instead of
                // sending users to a dead "add an API key" screen.
                ForEach(options.filter { FeatureFlags.externalAI || ($0.0 != .describe && $0.0 != .photo) }, id: \.1) { action, icon, title, subtitle in
                    Button {
                        Haptics.light()
                        onPick(action)
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: icon)
                                .font(.pulse(size: 18, weight: .semibold))
                                .foregroundColor(Pulse.nutrition)
                                .frame(width: 36, height: 36)
                                .background(Pulse.nutrition.opacity(0.12))
                                .clipShape(RoundedRectangle(cornerRadius: 10))

                            VStack(alignment: .leading, spacing: 2) {
                                Text(title)
                                    .font(.pulse(size: 15, weight: .semibold))
                                    .foregroundColor(Pulse.textPrimary)
                                Text(subtitle)
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textTertiary)
                            }

                            Spacer()

                            Image(systemName: "chevron.right")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .background(Pulse.surfaceFallback)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .navigationTitle("Log food")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

import SwiftUI
import SwiftData
import UIKit

// MARK: - Food Photo Capture
// A single still photo is all this needs — no live preview/continuous
// scanning like the barcode/label scanners, so UIImagePickerController's
// camera mode is simpler and more reliable than hand-rolling an
// AVCaptureSession for this.

struct FoodPhotoPicker: UIViewControllerRepresentable {
    var onCaptured: (UIImage) -> Void
    var onCancel: () -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onCaptured: onCaptured, onCancel: onCancel)
    }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onCaptured: (UIImage) -> Void
        let onCancel: () -> Void

        init(onCaptured: @escaping (UIImage) -> Void, onCancel: @escaping () -> Void) {
            self.onCaptured = onCaptured
            self.onCancel = onCancel
        }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage {
                onCaptured(image)
            } else {
                onCancel()
            }
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onCancel()
        }
    }
}

// MARK: - Food Photo Estimate Sheet

struct FoodPhotoEstimateView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    var vm: NutritionViewModel

    @State private var capturedImage: UIImage? = nil
    @State private var showCamera = true
    @State private var isLoading = false
    @State private var estimate: GeminiFoodService.Estimate? = nil
    @State private var errorText: String? = nil
    @State private var portionCount: Double = 1.0
    @State private var photoComment: String = ""
    // On-device path (GeminiSwitch off): Vision's food guesses → Quick Add.
    @State private var guesses: [OnDeviceFoodPhoto.Guess] = []
    @State private var picked: Set<String> = []
    @State private var scanned = false
    @State private var showQuickAdd = false
    private var useGemini: Bool { GeminiSwitch.enabled && !appState.geminiAPIKey.isEmpty }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if !useGemini, let capturedImage {
                    onDeviceResult(capturedImage)
                } else if let capturedImage {
                    Image(uiImage: capturedImage)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .padding(.horizontal, 16)
                        .padding(.top, 8)

                    if estimate == nil && !isLoading {
                        HStack(spacing: 8) {
                            Image(systemName: "text.bubble")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                            TextField("Add context (e.g. 'large serving', 'just the chicken')", text: $photoComment)
                                .font(.pulse(.bodySm))
                                .textFieldStyle(.roundedBorder)
                            if !photoComment.isEmpty {
                                Button {
                                    Task { await runEstimate(on: capturedImage) }
                                } label: {
                                    Text("Re-scan")
                                        .font(.pulse(.caption))
                                        .foregroundColor(Pulse.positive)
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                    }

                    if isLoading {
                        SwiftUI.ProgressView("Estimating…")
                            .padding(.top, 12)
                    } else if let estimate {
                        portionSelector
                        estimateCard(estimate)
                    } else if let errorText {
                        VStack(spacing: 12) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.pulse(size: 24))
                                .foregroundColor(Pulse.warning)
                            Text(errorText)
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.criticalText)
                                .multilineTextAlignment(.center)

                            Button {
                                Task { await runEstimate(on: capturedImage) }
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "arrow.clockwise")
                                    Text("Retry with this photo")
                                }
                                .font(.pulse(size: 15, weight: .semibold))
                                .foregroundColor(Pulse.onFill)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(Pulse.positive)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                        }
                        .padding(.horizontal, 16)
                    }

                    Button {
                        self.capturedImage = nil
                        self.estimate = nil
                        self.errorText = nil
                        self.portionCount = 1.0
                        self.photoComment = ""
                        self.showCamera = true
                    } label: {
                        Text(errorText != nil ? Tr.t("Take a new photo") : Tr.t("Retake Photo"))
                            .font(.pulse(size: 15, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(.bordered)
                    .padding(.horizontal, 16)
                }

                Spacer()
            }
            .padding(.top, 8)
            .navigationTitle("Scan a Plate")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
            }
            .fullScreenCover(isPresented: $showCamera) {
                FoodPhotoPicker(
                    onCaptured: { image in
                        capturedImage = image
                        showCamera = false
                        Task { await runEstimate(on: image) }
                    },
                    onCancel: {
                        showCamera = false
                        if capturedImage == nil { dismiss() }
                    }
                )
                .ignoresSafeArea()
            }
            .sheet(isPresented: $showQuickAdd, onDismiss: { dismiss() }) {
                QuickAddView(vm: vm, initialText: quickAddText)
            }
        }
    }

    private var portionSelector: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("My portion")
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
            HStack(spacing: 8) {
                ForEach([0.5, 1.0, 2.0, 3.0], id: \.self) { p in
                    Button {
                        portionCount = p
                    } label: {
                        Text(p == 0.5 ? "½" : p == 1.0 ? "All" : "1/\(Int(p))")
                            .font(.pulse(size: 13, weight: .semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(portionCount == p ? Pulse.positive : Color(.tertiarySystemGroupedBackground))
                            .foregroundColor(portionCount == p ? .white : .primary)
                            .clipShape(Capsule())

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
                }
            }
            if portionCount != 1.0 {
                Text(portionCount < 1 ? Tr.t("Logging half the plate") : Tr.f("Plate shared %lld ways — logging your portion", Int(portionCount)))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }
        }
        .padding(.horizontal, 16)
    }

    private var portionFraction: Double {
        portionCount <= 1.0 ? portionCount : 1.0 / portionCount
    }

    @ViewBuilder
    private func estimateCard(_ estimate: GeminiFoodService.Estimate) -> some View {
        let frac = portionFraction
        let adjProtein = estimate.proteinG * frac
        let adjCalories = estimate.calories * frac
        VStack(alignment: .leading, spacing: 10) {
            Text(estimate.foodName)
                .font(.pulse(.headline))
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(Int(adjProtein))g")
                        .font(.title3.bold())
                        .foregroundColor(Pulse.hydrationText)
                    Text("protein")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(Int(adjCalories))")
                        .font(.title3.bold())
                        .foregroundColor(Pulse.warning)
                    Text("kcal")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
            }
            MicronutrientChips(estimate: estimate, portionFraction: frac)
            if !estimate.confidence.isEmpty {
                Text(estimate.confidence)
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button {
                let scaled = estimate.scaled(by: frac)
                vm.addMeal(
                    name: "Meal",
                    food: estimate.foodName,
                    protein: scaled.proteinG,
                    calories: scaled.calories,
                    context: modelContext,
                    estimate: scaled
                )
                dismiss()
            } label: {
                Text(portionCount == 1.0 ? Tr.t("Log this") : Tr.t("Log my portion"))
                    .font(.pulse(size: 15, weight: .semibold))
                    .foregroundColor(Pulse.onFill)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Pulse.positive)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
        }
        .payaCard(padding: 14)
        .padding(.horizontal, 16)
    }

    /// Emin Dec 25: no key, no server. The phone names the foods it sees; the person ticks what's right
    /// and Quick Add finds the calories (food catalogue + Apple Intelligence) with the portion to adjust.
    @ViewBuilder
    private func onDeviceResult(_ image: UIImage) -> some View {
        Image(uiImage: image)
            .resizable().scaledToFit()
            .frame(maxHeight: 260)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .padding(.horizontal, 16).padding(.top, 8)
        if !scanned {
            SwiftUI.ProgressView(NCopy.t("Looking at the photo…", "Şəklə baxıram…")).padding(.top, 12)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text(verbatim: guesses.isEmpty
                     ? NCopy.t("No food recognised. Type what's on the plate.", "Yemək tanınmadı. Boşqabda nə olduğunu yaz.")
                     : NCopy.t("Tick what's on the plate", "Boşqabda olanları seç"))
                    .font(.pulse(size: 15, weight: .semibold))
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(guesses, id: \.self) { g in
                            let on = picked.contains(g.label)
                            Button {
                                if on { picked.remove(g.label) } else { picked.insert(g.label) }
                                Haptics.light()
                            } label: {
                                Text(verbatim: Tr.t(g.label.capitalized))
                                    .font(.pulse(size: 14, weight: .semibold))
                                    .foregroundColor(on ? Pulse.onFill : Pulse.textPrimary)
                                    .padding(.horizontal, 14).frame(minHeight: 44)
                                    .background(on ? Pulse.positive : Pulse.surfaceElevatedFallback, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                TextField(NCopy.t("Add or fix (e.g. 2 eggs, a slice of bread)", "Əlavə et və ya düzəlt (məs. 2 yumurta, 1 dilim çörək)"), text: $photoComment)
                    .font(.pulse(.bodySm))
                    .textFieldStyle(.roundedBorder)
                Button { showQuickAdd = true } label: {
                    Text(verbatim: NCopy.t("Count calories", "Kalorini hesabla"))
                        .font(.pulse(size: 16, weight: .semibold))
                        .foregroundColor(Pulse.onFill)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(Pulse.positive, in: RoundedRectangle(cornerRadius: 14))
                }
                Text(verbatim: NCopy.t("Recognised on this iPhone. Nothing is sent.", "Bu iPhone-da tanınır. Heç nə göndərilmir."))
                    .font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary)
            }
            .padding(.horizontal, 16)
        }
    }

    private var quickAddText: String {
        let chosen = guesses.map(\.label).filter { picked.contains($0) }
        return (chosen + [photoComment.trimmingCharacters(in: .whitespaces)]).filter { !$0.isEmpty }.joined(separator: ", ")
    }

    private func scanOnDevice(_ image: UIImage) async {
        scanned = false
        let g = await OnDeviceFoodPhoto.guesses(for: image)
        guesses = g
        picked = Set(g.prefix(2).map(\.label))   // the two most likely start ticked
        scanned = true
    }

    private func runEstimate(on image: UIImage) async {
        guard useGemini else { await scanOnDevice(image); return }
        guard let jpegData = image.jpegData(compressionQuality: 0.7) else {
            errorText = Tr.t("Couldn't process that photo — try again.")
            return
        }
        isLoading = true
        errorText = nil
        estimate = nil
        do {
            estimate = try await GeminiFoodService.estimateFromImage(
                jpegData,
                apiKey: appState.geminiAPIKey,
                userComment: photoComment.isEmpty ? nil : photoComment
            )
        } catch {
            errorText = error.localizedDescription
        }
        isLoading = false
    }
}

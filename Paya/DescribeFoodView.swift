import SwiftUI
import SwiftData

// MARK: - Describe a Food (Gemini)
// Write or dictate (tap the keyboard's mic) a free-text food description —
// "two scrambled eggs and a slice of toast with butter" — and get an
// estimated protein/calorie breakdown back, without needing an exact
// product match in the barcode/search database.

struct DescribeFoodCard: View {
    var onOpen: () -> Void

    @State private var pulse = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(Pulse.ai.opacity(0.15))
                        .frame(width: 44, height: 44)
                        .scaleEffect(pulse ? 1.06 : 1.0)
                    Image(systemName: "mic.fill")
                        .font(.pulse(size: 18, weight: .semibold))
                        .foregroundColor(Pulse.ai)
                }
                .frame(width: 44, height: 44)

                VStack(alignment: .leading, spacing: 3) {
                    Text("Describe your meal")
                        .font(.pulse(size: 15, weight: .bold))
                        .foregroundColor(Pulse.textPrimary)
                    Text("Type or speak what you ate — AI estimates calories & macros")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                        .lineLimit(2)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.pulse(size: 13, weight: .semibold))
                    .foregroundColor(Pulse.ai.opacity(0.6))
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Pulse.ai.opacity(0.06))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(Pulse.ai.opacity(0.12), lineWidth: 1)
                    )
            )
        }
        .buttonStyle(PulsePress())
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 2).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
    }
}

struct DescribeFoodView: View {

    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    var vm: NutritionViewModel

    @State private var description: String = ""
    @State private var isLoading = false
    @State private var estimate: GeminiFoodService.Estimate? = nil
    @State private var errorText: String? = nil
    @State private var showQuickFallback = false
    @FocusState private var isFocused: Bool
    @State private var recorder = AudioRecorderService()
    @State private var isTranscribing = false
    @State private var micPulse = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var useGemini: Bool { GeminiSwitch.enabled && !appState.geminiAPIKey.isEmpty }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                // Emin Dec 25: no API-key screen. Without a Gemini key the estimate runs on the phone
                // (Quick Add: food catalogue + Apple Intelligence), so the text box is always shown.
                Group {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("What did you eat?")
                                .font(.pulse(size: 15, weight: .semibold))
                            Spacer()
                            if useGemini {
                            Button {
                                if recorder.isRecording {
                                    micPulse = false
                                    Task { await stopAndTranscribe() }
                                } else {
                                    isFocused = false
                                    Task {
                                        await recorder.start()
                                        if !reduceMotion {
                                            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) {
                                                micPulse = true
                                            }
                                        }
                                    }
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    if isTranscribing {
                                        SwiftUI.ProgressView().tint(Pulse.ai)
                                    } else {
                                        Image(systemName: recorder.isRecording ? "waveform" : "mic")
                                    }
                                    Text(isTranscribing ? "Processing…" : (recorder.isRecording ? "Tap to stop" : "Speak"))
                                }
                                .font(.pulse(size: 13, weight: .semibold))
                                .foregroundColor(recorder.isRecording ? .white : Pulse.ai)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(recorder.isRecording ? Pulse.ai : Pulse.ai.opacity(0.12))
                                .clipShape(Capsule())
                                .scaleEffect(recorder.isRecording && micPulse ? 1.05 : 1.0)

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
                            .disabled(isTranscribing || isLoading)
                            .accessibilityLabel(recorder.isRecording ? "Stop recording" : "Speak a food description, any language")
                            }
                        }
                        TextEditor(text: $description)
                            .frame(height: 90)
                            .payaCard(padding: 8)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(recorder.isRecording ? Pulse.ai : .clear, lineWidth: 2)
                            )
                            .focused($isFocused)
                        Text(verbatim: !useGemini
                             ? NCopy.t("Type what you ate. Paya works it out on this iPhone.", "Nə yediyini yaz. Paya bunu bu iPhone-da hesablayır.")
                             : Tr.t("Tap Speak and talk in any language, or type directly."))
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                        if let recorderError = recorder.errorText {
                            Text(recorderError)
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.criticalText)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)

                    Button {
                        Task { await runEstimate() }
                    } label: {
                        if isLoading {
                            SwiftUI.ProgressView()
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                        } else {
                            Text("Estimate")
                                .font(.pulse(size: 15, weight: .semibold))
                                .foregroundColor(Color.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(Pulse.ai)
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                        }
                    }
                    .disabled(description.trimmingCharacters(in: .whitespaces).isEmpty || isLoading)
                    .padding(.horizontal, 16)

                    if let errorText {
                        Text(errorText)
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.warning)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 16)
                        // The AI can fail (allowance used up, no internet). Quick Add reads the same sentence for free.
                        Button { showQuickFallback = true } label: {
                            Text(Tr.t("Use free Quick Add instead"))
                                .font(.pulse(size: 15, weight: .semibold))
                                .foregroundColor(Pulse.nutrition)
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .background(Pulse.nutrition.opacity(0.14), in: RoundedRectangle(cornerRadius: 14))
                        }
                        .padding(.horizontal, 16)
                    }

                    if let estimate {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(estimate.foodName)
                                .font(.pulse(.headline))
                            HStack(spacing: 16) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(Int(estimate.proteinG))g")
                                        .font(.pulse(size: 20, weight: .bold))
                                        .foregroundColor(Pulse.hydrationText)
                                    Text("protein")
                                        .font(.pulse(.caption))
                                        .foregroundColor(Pulse.textTertiary)
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(Int(estimate.calories))")
                                        .font(.pulse(size: 20, weight: .bold))
                                        .foregroundColor(Pulse.warning)
                                    Text("kcal")
                                        .font(.pulse(.caption))
                                        .foregroundColor(Pulse.textTertiary)
                                }
                            }
                            MicronutrientChips(estimate: estimate)

                            if !estimate.confidence.isEmpty {
                                Text(estimate.confidence)
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textTertiary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }

                            Button {
                                vm.addMeal(
                                    name: "Meal",
                                    food: estimate.foodName,
                                    protein: estimate.proteinG,
                                    calories: estimate.calories,
                                    context: modelContext,
                                    estimate: estimate
                                )
                                dismiss()
                            } label: {
                                Text("Log this")
                                    .font(.pulse(size: 15, weight: .semibold))
                                    .foregroundColor(Color.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(Pulse.positive)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                        }
                        .payaCard(padding: 14)
                        .padding(.horizontal, 16)
                    }
                }

                Spacer()
            }
            .padding(.top, 8)
            .navigationTitle("Describe a Food")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .onAppear {
            isFocused = true
        }
        .onDisappear { _ = recorder.stop() }
        .sheet(isPresented: $showQuickFallback) { QuickAddView(vm: vm, initialText: description) }
    }

    private func stopAndTranscribe() async {
        guard let audioData = recorder.stop() else { return }
        isTranscribing = true
        errorText = nil
        do {
            let transcript = try await GeminiFoodService.transcribe(audioData: audioData, apiKey: appState.geminiAPIKey)
            let separator = description.trimmingCharacters(in: .whitespaces).isEmpty ? "" : " "
            description += separator + transcript
            isTranscribing = false
            await runEstimate()
        } catch {
            errorText = error.localizedDescription
            isTranscribing = false
        }
    }

    private func runEstimate() async {
        // No key: the on-device Quick Add reads the same sentence (catalogue + Apple Intelligence).
        guard useGemini else { showQuickFallback = true; return }
        isLoading = true
        errorText = nil
        estimate = nil
        do {
            estimate = try await GeminiFoodService.estimate(description: description, apiKey: appState.geminiAPIKey)
        } catch {
            errorText = error.localizedDescription
        }
        isLoading = false
    }
}

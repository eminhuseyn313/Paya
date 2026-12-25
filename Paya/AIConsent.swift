import SwiftUI

// MARK: - Shared AI consent (App Store Guideline 5.1.2(i))
//
// One place for the "may Paya send this to Google Gemini?" question. Every AI
// card (AIHealthBrief, SessionAdvisorCard, ProgramAIReview, AIFoodImport,
// Ask Paya) attaches `.aiConsentDialog(...)` instead of its own dialog.
//
// - First time: the dialog names Google Gemini, says what is sent, and offers
//   "Allow" / "Not now". Nothing is sent before the person taps Allow.
// - Later: the dialog is the normal short "send this summary?" check.
// The answer is stored in AppState.hasConsentedToExternalAI, the same switch
// as Settings > "Allow External AI", so the two always agree.
enum AIConsentText {
    static var title: String { Tr.t("Share with Google Gemini?") }

    static func message(detail: String) -> String {
        Tr.t("Paya's AI features send the information below to Google Gemini through Paya's own secure server to write the answer. Your name, email and account details are not sent. You can turn this off any time in Settings.")
        + "\n\n" + detail
    }
}

private struct AIConsentDialog: ViewModifier {
    @Environment(AppState.self) private var appState
    @Binding var isPresented: Bool
    let sendTitle: String
    let sendLabel: String
    let detail: String
    let onSend: () -> Void
    let onDecline: (() -> Void)?
    var onDevice = false

    @ViewBuilder
    func body(content: Content) -> some View {
        if onDevice {
            // Dec 25 (QA): this card now runs on Apple Intelligence on the phone. Nothing is sent, so asking
            // "Share with Google Gemini?" was wrong. The tap goes straight through.
            content.onChange(of: isPresented) { _, shown in
                if shown { isPresented = false; onSend() }
            }
        } else {
            dialog(content)
        }
    }

    private func dialog(_ content: Content) -> some View {
        content.confirmationDialog(
            appState.hasConsentedToExternalAI ? sendTitle : AIConsentText.title,
            isPresented: $isPresented,
            titleVisibility: .visible
        ) {
            if appState.hasConsentedToExternalAI {
                Button(sendLabel) { onSend() }
                Button(Tr.t("Cancel"), role: .cancel) {}
            } else {
                Button(Tr.t("Allow")) {
                    appState.hasConsentedToExternalAI = true
                    onSend()
                }
                Button(Tr.t("Not now"), role: .cancel) { onDecline?() }
            }
        } message: {
            Text(appState.hasConsentedToExternalAI ? detail : AIConsentText.message(detail: detail))
        }
    }
}

extension View {
    /// Shows the shared AI consent / send dialog when `isPresented` becomes true.
    /// - sendTitle / sendLabel: wording once consent was already given.
    /// - detail: one plain sentence about exactly what this card sends.
    /// - onDecline: optional, runs when the person taps "Not now" (for example to
    ///   fall back to an on-device answer).
    func aiConsentDialog(
        isPresented: Binding<Bool>,
        sendTitle: String,
        sendLabel: String,
        detail: String,
        onDecline: (() -> Void)? = nil,
        onDevice: Bool = false,
        onSend: @escaping () -> Void
    ) -> some View {
        modifier(AIConsentDialog(
            isPresented: isPresented,
            sendTitle: sendTitle,
            sendLabel: sendLabel,
            detail: detail,
            onSend: onSend,
            onDecline: onDecline,
            onDevice: onDevice
        ))
    }
}

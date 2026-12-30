import SwiftUI
import UIKit

// MARK: - Shared pieces for the consultant cards
//
//  1. AICoachFailure   : turns a thrown error into ONE plain reason (see AIDiagnostics.swift).
//  2. AISendSheet      : the "Share a summary?" step. A real bottom sheet with detents, not a
//                        floating bubble. Share / Not now.
//  3. AIFailureBox     : calm box with the reason, a Sign in button for guests, and
//                        "Test AI connection".
//  4. AIConnectionTestSheet : step-by-step check with pass / fail icons and a copyable code.

enum AICoachFailure {

    static func describe(_ error: Error?) -> AIFailure {
        // Dec 25 (QA): on-device reasons (no Apple Intelligence, language not supported) were shown as
        // "AI is not available right now". Show the real, already translated reason.
        if let f = error as? OnDeviceCoach.Failure, let t = f.errorDescription, !t.isEmpty {
            return AIFailure(kind: .other, text: t, code: "on-device")
        }
        if let u = error as? URLError {
            return AIFailureMapper.map(status: nil, detail: "url error \(u.code.rawValue)", tr: Tr.t)
        }
        let text = (error as? LocalizedError)?.errorDescription ?? error.map { String(describing: $0) } ?? ""
        return AIFailureMapper.fromMessage(text, tr: Tr.t)
    }

    /// One sentence (reason + what you see instead). Kept for callers that show a plain note.
    static func note(_ error: Error?) -> String { withFallbackLine(describe(error).text) }

    /// Dec 26 (Emin's screenshot: "...öz qeydləri göstərilir. Şəxsi qeydin göstərilir."): add the
    /// "what you see instead" line only when the reason doesn't already say it.
    static func withFallbackLine(_ reason: String) -> String {
        let r = reason.lowercased()
        if r.contains("göstərilir") || r.contains("showing") { return reason }
        return reason + " " + Tr.t("Showing your private note.")
    }
}

// MARK: Send sheet

struct AISendSheet: View {
    @Environment(AppState.self) private var appState
    let detail: String
    let onShare: () -> Void
    let onDecline: () -> Void
    @State private var model = DailyConsultant.shared

    private var consented: Bool { appState.hasConsentedToExternalAI }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(verbatim: consented ? Tr.t("Share a summary with the AI coach?") : AIConsentText.title)
                    .font(.pulse(.title)).foregroundColor(Pulse.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: consented ? detail : AIConsentText.message(detail: detail))
                    .font(.pulse(.body)).foregroundColor(Pulse.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: AIQuota.shared.usageText)
                    .font(.pulse(.bodySm)).foregroundColor(Pulse.textSecondary)
                if consented {
                    Toggle("Ask me before each send", isOn: Binding(get: { model.askBeforeSend }, set: { model.askBeforeSend = $0 }))
                        .tint(Pulse.positive)
                        .font(.pulse(.bodySm))
                        .frame(minHeight: 44)
                }
                Button {
                    appState.hasConsentedToExternalAI = true
                    onShare()
                } label: {
                    Text(verbatim: consented ? Tr.t("Share and get feedback") : Tr.t("Allow and share"))
                        .font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.onFill)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Pulse.ai, in: Capsule())
                }
                Button { onDecline() } label: {
                    Text("Not now")
                        .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.aiText)
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
                Text("Estimate, not medical.").font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
            }
            .padding(20)
        }
        .background(Pulse.canvasFallback.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

private struct AISendSheetModifier: ViewModifier {
    @Binding var isPresented: Bool
    let detail: String
    let onSend: () -> Void
    let onDecline: (() -> Void)?

    func body(content: Content) -> some View {
        content.sheet(isPresented: $isPresented) {
            AISendSheet(
                detail: detail,
                onShare: { isPresented = false; onSend() },
                onDecline: { isPresented = false; onDecline?() })
        }
    }
}

extension View {
    /// A bottom sheet (not a floating bubble) that asks before a summary leaves the phone.
    func aiSendSheet(isPresented: Binding<Bool>, detail: String, onDecline: (() -> Void)? = nil, onSend: @escaping () -> Void) -> some View {
        modifier(AISendSheetModifier(isPresented: isPresented, detail: detail, onSend: onSend, onDecline: onDecline))
    }
}

// MARK: Failure box

struct AIFailureBox: View {
    let failure: AIFailure
    @State private var showTest = false
    @State private var showAuth = false

    private var needsSignIn: Bool { failure.kind == .signIn || failure.kind == .expired }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "info.circle.fill").font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.warning)
                    .accessibilityHidden(true)
                Text(verbatim: AICoachFailure.withFallbackLine(failure.text))
                    .font(.pulse(.bodySm)).foregroundColor(Pulse.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                if needsSignIn {
                    Button { showAuth = true } label: {
                        Text("Sign in")
                            .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.onFill)
                            .padding(.horizontal, 16).frame(minHeight: 44)
                            .background(Pulse.ai, in: Capsule())
                    }
                }
                if failure.kind != .quota && failure.code != "lang" {
                    Button { showTest = true } label: {
                        Text("Test AI connection")
                            .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.aiText)
                            .padding(.horizontal, 8).frame(minHeight: 44)
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Pulse.warning.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .contain)
        .sheet(isPresented: $showTest) { AIConnectionTestSheet() }
        .sheet(isPresented: $showAuth) { CloudAuthView() }
    }
}

// MARK: Test AI connection

struct AIConnectionTestSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @State private var model = DailyConsultant.shared
    @State private var steps: [AITestStep] = []
    @State private var running = false
    @State private var ranOnce = false
    @State private var status: Int?
    @State private var detail = ""
    @State private var parse: String?
    @State private var copied = false
    @State private var showAuth = false
    @State private var lastCode = ""   // Dec 25: details frozen when a run finishes, so they never contradict the list

    private var detailsCode: String {
        AIDiagnostics.code(
            on: model.isOn, consent: appState.hasConsentedToExternalAI && model.aiChoice,
            token: SupabaseClient.shared.hasAIToken, online: status != nil,
            status: status, detail: detail,
            used: AIQuota.shared.used, limit: AIQuota.shared.limit,
            pro: PurchaseManager.shared.isPro, parse: parse)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Test AI connection").font(.pulse(.title)).foregroundColor(Pulse.textPrimary)
                    Text("This checks each step in plain words. No health data is sent.")
                        .font(.pulse(.bodySm)).foregroundColor(Pulse.textSecondary)
                    ForEach(Array(steps.enumerated()), id: \.offset) { _, st in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: st.passed ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                                .font(.pulse(size: 17, weight: .semibold))
                                .foregroundColor(st.passed ? Pulse.positive : Pulse.warning)
                                .accessibilityLabel(st.passed ? Tr.t("Passed") : Tr.t("Needs attention"))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: st.title).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                                Text(verbatim: st.note).font(.pulse(.bodySm)).foregroundColor(Pulse.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                    if running {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text(verbatim: NCopy.t("Checking…", "Yoxlanır…")).font(.pulse(.bodySm)).foregroundColor(Pulse.textSecondary)
                        }
                        .frame(minHeight: 44)
                    }
                    if !SupabaseClient.shared.hasAIToken && ranOnce {
                        Button { showAuth = true } label: {
                            Text("Sign in")
                                .font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.onFill)
                                .frame(maxWidth: .infinity, minHeight: 52).background(Pulse.ai, in: Capsule())
                        }
                    }
                    Button { Task { await run(full: false) } } label: {
                        Text(verbatim: ranOnce ? Tr.t("Run the test again") : Tr.t("Run the test"))
                            .font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.onFill)
                            .frame(maxWidth: .infinity, minHeight: 52).background(Pulse.ai, in: Capsule())
                    }
                    .disabled(running)
                    if ranOnce {
                        Button { Task { await run(full: true) } } label: {
                            Text("Full test (uses 1 AI message)")
                                .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.aiText)
                                .frame(maxWidth: .infinity, minHeight: 48)
                        }
                        .disabled(running || !SupabaseClient.shared.hasAIToken)
                        #if DEBUG
                        // Developer details: debug builds only (Emin Dec 25: not for customers).
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Details").font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.aiText)
                            Text(verbatim: lastCode)
                                .font(.pulse(size: 13, weight: .regular, design: .monospaced))
                                .foregroundColor(Pulse.textPrimary)
                                .textSelection(.enabled)
                            Button {
                                UIPasteboard.general.string = lastCode
                                copied = true
                            } label: {
                                Label(copied ? Tr.t("Copied") : Tr.t("Copy details"), systemImage: "doc.on.doc")
                                    .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.aiText)
                                    .frame(minHeight: 44)
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Pulse.ai.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        #endif
                    }
                }
                .padding(20)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() }.frame(minHeight: 44) } }
        }
        .sheet(isPresented: $showAuth) { CloudAuthView() }
        .task { await run(full: false) }
    }

    private func step(_ title: String, _ ok: Bool, good: String, bad: String) -> AITestStep {
        AITestStep(title: Tr.t(title), passed: ok, note: ok ? Tr.t(good) : Tr.t(bad))
    }

    private func run(full: Bool) async {
        guard !running else { return }   // one run at a time (a second run left the spinner on and mixed old and new results)
        running = true; copied = false
        defer { lastCode = detailsCode; running = false; ranOnce = true }
        status = nil; detail = ""; parse = nil
        steps = []
        var s: [AITestStep] = []
        // Dec 25: most AI now runs on the phone, so that comes first; the server is only for recipe/menu links.
        s.append(AITestStep(title: NCopy.t("Apple Intelligence on this iPhone", "Bu iPhone-da Apple Intelligence"),
                            passed: OnDeviceCoach.isAvailable,
                            note: OnDeviceCoach.isAvailable
                                ? NCopy.t("On. Coach notes and reviews are written on the phone, free and private.",
                                          "Açıqdır. Məşqçi qeydləri və rəylər telefonda yazılır, pulsuz və məxfi.")
                                : OnDeviceCoach.unavailableReason))
        s.append(step("Daily health consultant is on", model.isOn,
                      good: "On.", bad: "Turn it on in Settings > Daily health consultant."))
        let consent = appState.hasConsentedToExternalAI && model.aiChoice
        s.append(step("AI sharing is allowed", consent,
                      good: "Allowed.", bad: "Not allowed yet. Press Get AI feedback now and choose Share."))
        let signedIn = SupabaseClient.shared.hasAIToken && SupabaseClient.shared.isSignedIn
        s.append(step("Signed in to a Paya account", signedIn,
                      good: "Signed in.", bad: "AI needs a free Paya account. Sign in to use it."))
        if signedIn {
            let ping = await SupabaseClient.shared.coachPing(full: full)
            status = ping.status; detail = ping.detail
            s.append(step("Phone can reach the server", ping.status != nil,
                          good: "Connected.", bad: "No answer. Check Wi-Fi or mobile data."))
            if let code = ping.status {
                let expectedQuick = !full && code == 400
                if full && code == 200 {
                    let readable = DailyCoachMessage.fromServerJSON(ping.body) != nil
                    parse = readable ? "ok" : "fail"
                    s.append(step("Server answers", true, good: "The AI answered.", bad: ""))
                    s.append(step("Paya can read the answer", readable,
                                  good: "Readable.", bad: "The answer could not be read. Send me the details code."))
                } else if expectedQuick {
                    s.append(step("Server answers", true, good: "The AI server is up and accepts your sign-in.", bad: ""))
                } else {
                    let f = AIFailureMapper.map(status: code, detail: ping.detail, tr: Tr.t)
                    s.append(AITestStep(title: Tr.t("Server answers"), passed: false, note: f.text))
                }
            }
        } else {
            s.append(AITestStep(title: Tr.t("Phone can reach the server"), passed: false, note: Tr.t("Skipped until you sign in.")))
        }
        let q = AIQuota.shared
        s.append(AITestStep(title: NCopy.t("Server messages left (recipe and menu links only)", "Qalan server mesajları (yalnız resept və menyu linkləri)"),
                            passed: !q.isFull,
                            note: Tr.f("%lld of %lld left this month", q.remaining, q.limit)))
        steps = s
    }
}

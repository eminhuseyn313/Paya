import SwiftUI

// MARK: - AI coach quota (client side display + soft gate)
//
// Free: 5 coach messages per month. Pro (any plan, incl. lifetime): 60 per month.
// The REAL limit is enforced by the `coach` Edge Function. This file only
//   1. counts messages on the device so the UI can show "3 of 5 used",
//   2. stops sending when the local count is full (saves a round trip),
//   3. reads the server's "quota exceeded" answer and shows a calm message.
//
// All AI entry points call `AIQuota.shared.askCoach(summary:)` instead of
// `SupabaseClient.shared.askCoach(summary:)`.

@MainActor
@Observable
final class AIQuota {

    static let shared = AIQuota()

    static let freeLimit = 5
    static let proLimit = 60
    static let proWarnAt = 50

    /// Thrown when the monthly cap is reached (locally or reported by the server).
    struct QuotaError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    private(set) var used: Int = 0
    /// Bumps each time the user hits the cap. Views watch this to offer the paywall (max once a week).
    private(set) var limitHitTick: Int = 0
    private var monthKey: String = ""

    init() { reload() }

    var limit: Int { PurchaseManager.shared.isPro ? Self.proLimit : Self.freeLimit }
    var remaining: Int { max(0, limit - used) }
    var isFull: Bool { used >= limit }
    /// Pro user close to the cap (50 of 60 and up).
    var isNearLimit: Bool { PurchaseManager.shared.isPro && used >= Self.proWarnAt && !isFull }

    /// "3 of 5 used this month"
    var usageText: String {
        Tr.f("%lld of %lld used this month", used, limit)
    }

    /// Calm, non-blaming message for the cap.
    var calmMessage: String {
        if PurchaseManager.shared.isPro {
            return Tr.f("You've used all %lld coach messages this month. They come back on the 1st.", Self.proLimit)
        }
        return Tr.f("You've used your %lld free coach messages this month. Paya Pro gives you %lld a month.", Self.freeLimit, Self.proLimit)
    }

    // MARK: Storage (per account, per month)

    private static func currentMonthKey() -> String {
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: Date())
        return String(format: "%04d-%02d", c.year ?? 0, c.month ?? 0)
    }

    private var storageKey: String {
        let uid = SupabaseClient.shared.userId?.uuidString ?? "local"
        return "paya_ai_used_\(uid)_\(monthKey)"
    }

    /// Reload the counter (call on appear / after sign-in). Rolls over on a new month automatically.
    func reload() {
        monthKey = Self.currentMonthKey()
        used = UserDefaults.standard.integer(forKey: storageKey)
    }

    private func save() {
        UserDefaults.standard.set(used, forKey: storageKey)
    }

    private func recordUse() {
        if monthKey != Self.currentMonthKey() { reload() }
        used += 1
        save()
    }

    /// The server said the cap is reached: make the local meter agree and tell the UI.
    func noteServerQuotaExceeded() {
        if monthKey != Self.currentMonthKey() { reload() }
        used = max(used, limit)
        save()
        limitHitTick += 1
    }

    // MARK: Reading the server answer

    /// True when a coach response means "monthly cap reached".
    /// Accepts HTTP 429 or a JSON body with `status` / `error` / `code` == "quota_exceeded".
    static func isQuotaResponse(status: Int, json: [String: Any]?) -> Bool {
        if status == 429 { return true }
        for key in ["status", "error", "code"] {
            if let v = json?[key] as? String, v.lowercased().contains("quota") { return true }
        }
        return false
    }

    private static func looksLikeQuotaError(_ error: Error) -> Bool {
        if error is QuotaError { return true }
        if (error as NSError).code == 429 { return true }
        let text = error.localizedDescription.lowercased()
        return text.contains("429") || text.contains("quota") || text.contains("limit reached")
    }

    // MARK: The one door for AI coach calls

    func askCoach(summary: [String: Any]) async throws -> String {
        // Apple Intelligence on this iPhone is the only coach AI. Food import (recipe / menu) is the one
        // exception: it reads web pages on the server, which a phone model cannot do.
        let task = summary["task"] as? String ?? "session"
        if task != "recipe" && task != "menu" {
            guard OnDeviceCoach.isAvailable else { throw OnDeviceCoach.Failure(errorDescription: OnDeviceCoach.unavailableReason) }
            // Dec 25 (QA): Apple's model can't write Azerbaijani; say that plainly instead of "could not write this time".
            let lang = (summary["language"] as? String) ?? OnDeviceCoach.currentLanguage
            guard OnDeviceCoach.canWrite(lang) else { throw OnDeviceCoach.Failure(errorDescription: OnDeviceCoach.languageNotSupportedMessage) }
            guard let t = await OnDeviceCoach.generic(task: task, payload: summary) else {
                throw OnDeviceCoach.Failure(errorDescription: OnDeviceCoach.cannotWriteMessage)
            }
            return t
        }
        if monthKey != Self.currentMonthKey() { reload() }
        if isFull {
            limitHitTick += 1
            throw QuotaError(message: calmMessage)
        }
        do {
            let text = try await SupabaseClient.shared.askCoach(summary: summary)
            recordUse()
            return text
        } catch {
            if Self.looksLikeQuotaError(error) {
                noteServerQuotaExceeded()
                throw QuotaError(message: calmMessage)
            }
            throw error
        }
    }
}

// MARK: - Paywall timing
//
// The paywall never opens on first launch. It opens by itself only after a value moment
// (first finished workout, hitting the AI cap) and at most once every 7 days.
// Settings and locked cards always open it on tap: those are the user's own choice.

enum PaywallTiming {
    private static let lastKey = "paya_last_auto_paywall"
    private static let minGap: TimeInterval = 7 * 86_400

    static func canAutoShow() -> Bool {
        guard !PurchaseManager.shared.isPro else { return false }
        let last = UserDefaults.standard.double(forKey: lastKey)
        guard last > 0 else { return true }
        return Date().timeIntervalSince1970 - last >= minGap
    }

    static func markShown() {
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: lastKey)
    }
}

/// Opens the paywall when `trigger` changes, if the weekly limit allows it.
private struct AutoPaywallModifier<T: Equatable>: ViewModifier {
    let trigger: T
    @State private var show = false

    func body(content: Content) -> some View {
        content
            .onChange(of: trigger) { _, _ in
                if PaywallTiming.canAutoShow() {
                    PaywallTiming.markShown()
                    show = true
                }
            }
            .sheet(isPresented: $show) { PaywallView() }
    }
}

extension View {
    /// Show the paywall (at most weekly) when the AI cap is hit.
    func aiQuotaPaywall() -> some View {
        modifier(AutoPaywallModifier(trigger: AIQuota.shared.limitHitTick))
    }
}

import StoreKit
import SwiftUI
import CryptoKit
import UIKit

// MARK: - Paya Pro Purchase Manager
//
// StoreKit 2. Three products:
//   com.paya.pro.yearly   (auto-renewing, 7-day free trial, subscription group "Paya Pro")
//   com.paya.pro.monthly  (auto-renewing, same group)
//   com.paya.pro.lifetime (non-consumable)
//
// Pro = a valid subscription (subscribed, grace period or billing retry) OR the lifetime
// purchase OR a server role (pro/admin) OR a DEBUG promo / developer bypass.
// Prices are never hard-coded: always `Product.displayPrice`.
//
// Free tier: logging, Apple Watch, HealthKit, safety warnings, basic CSV, 5 AI messages / month.
// Pro tier: AI coach (60 / month), deep analytics, full weekly report, Doctor Report PDF, photos.

@MainActor
@Observable
final class PurchaseManager {

    static let shared = PurchaseManager()

    // Product IDs must match App Store Connect + Products.storekit
    nonisolated static let yearlyID = "com.paya.pro.yearly"
    nonisolated static let monthlyID = "com.paya.pro.monthly"
    nonisolated static let lifetimeID = "com.paya.pro.lifetime"
    nonisolated static let allProductIDs: [String] = [yearlyID, monthlyID, lifetimeID]

    enum Plan: String {
        case yearly, monthly, lifetime
        init?(productID: String) {
            switch productID {
            case PurchaseManager.yearlyID: self = .yearly
            case PurchaseManager.monthlyID: self = .monthly
            case PurchaseManager.lifetimeID: self = .lifetime
            default: return nil
            }
        }
        var displayName: String {
            switch self {
            case .yearly: return Tr.t("Yearly")
            case .monthly: return Tr.t("Monthly")
            case .lifetime: return Tr.t("Lifetime")
            }
        }
    }

    // MARK: State

    private static let proFlagKey = "paya_is_pro"
    private static let proUntilKey = "paya_pro_until"     // Date timeIntervalSince1970; absent = no expiry
    private static let proPlanKey = "paya_pro_plan"
    /// Offline leeway after a subscription's expiry date before the cached flag stops unlocking Pro.
    private static let offlineLeeway: TimeInterval = 3 * 86_400

    /// Pro via this device's purchase / promo / debug developer bypass.
    var storePro: Bool = false {
        didSet { UserDefaults.standard.set(storePro, forKey: Self.proFlagKey) }
    }
    /// When the cached Pro flag stops being trusted. nil = never (lifetime, promo, developer).
    var proUntil: Date? = nil
    /// Which plan currently grants Pro (nil for promo / developer / role).
    var activePlan: Plan? = nil
    /// Next renewal (or end) date of the active subscription.
    var renewalDate: Date? = nil
    /// false when the user turned auto-renew off (Pro ends on `renewalDate`).
    var willAutoRenew: Bool = true
    /// Payment problem: Apple is retrying the charge. Pro stays on; show a soft banner.
    var hasBillingIssue: Bool = false
    var isInTrial: Bool = false

    /// Effective Pro = store entitlement (not expired) OR a server role (pro/admin). Derived on purpose:
    /// the role can never be overwritten by a late StoreKit check finishing after the role arrives.
    var isPro: Bool {
        if Self.everyoneIsPro { return true }
        let storeOK = storePro && (proUntil.map { $0 > Date() } ?? true)
        return storeOK || role.grantsPro
    }

    /// THE PAID SWITCH. Emin Jan 1 2027: launch free first, turn paid Pro on later when he says "activate"
    /// (after his tax number and bank account are set up in App Store Connect).
    ///   false = every user gets every Pro feature; no paywall, price, trial, restore or "upgrade" is shown.
    ///   true  = paid Pro: paywall, yearly/monthly/lifetime products, restore and redeem come back.
    /// The purchase code below stays in the app either way. To activate: set true, attach the 3 products
    /// to the App Store version in App Store Connect, send a build.
    nonisolated static let paidProEnabled = false
    /// Every user counts as Pro while paid Pro is off.
    nonisolated static var everyoneIsPro: Bool { !paidProEnabled }
    // MARK: Role (server-side, set only in Supabase `user_roles`; the app can read but never write it)
    //   free  → default, no row needed
    //   pro   → paying customer granted outside StoreKit (web purchase, comp, support)
    //   admin → owner/staff: full Pro access
    enum UserRole: String {
        case free, pro, admin
        var grantsPro: Bool { self != .free }
        var displayName: String {
            switch self { case .free: return "Free"; case .pro: return "Pro"; case .admin: return "Admin" }
        }
    }
    var role: UserRole = UserRole(rawValue: UserDefaults.standard.string(forKey: "paya_role") ?? "") ?? .free

    var products: [Product] = []
    var purchaseState: PurchaseState = .idle
    /// True only while `Product.SubscriptionInfo.isEligibleForIntroOffer` says this Apple ID can still get the trial.
    var isIntroEligible: Bool = false

    enum PurchaseState: Equatable {
        case idle
        case loading
        case purchasing
        case purchased
        case failed(String)
        case restored
        case nothingToRestore
        case pending
    }

    var yearly: Product? { products.first { $0.id == Self.yearlyID } }
    var monthly: Product? { products.first { $0.id == Self.monthlyID } }
    var lifetime: Product? { products.first { $0.id == Self.lifetimeID } }
    func product(for plan: Plan) -> Product? {
        switch plan { case .yearly: return yearly; case .monthly: return monthly; case .lifetime: return lifetime }
    }

    /// Free-trial length in days for the yearly plan, only when this user is eligible.
    var trialDays: Int? {
        guard isIntroEligible,
              let offer = yearly?.subscription?.introductoryOffer,
              offer.paymentMode == .freeTrial else { return nil }
        let n = offer.period.value
        switch offer.period.unit {
        case .day: return n
        case .week: return n * 7
        case .month: return n * 30
        case .year: return n * 365
        @unknown default: return nil
        }
    }

    /// Percent saved by yearly vs 12 months of monthly, from real store prices. nil if not meaningful.
    var yearlySavingsPercent: Int? {
        guard let y = yearly, let m = monthly else { return nil }
        let full = NSDecimalNumber(decimal: m.price * 12).doubleValue
        guard full > 0 else { return nil }
        let pct = Int(((1 - NSDecimalNumber(decimal: y.price).doubleValue / full) * 100).rounded())
        return pct >= 5 ? pct : nil
    }

    // MARK: - Init

    private var updateTask: Task<Void, Never>? = nil
    private var foregroundObserver: NSObjectProtocol? = nil

    init() {
        // Check saved state immediately for instant UI, but never trust an expired cache.
        let d = UserDefaults.standard
        let cached = d.bool(forKey: Self.proFlagKey)
        if d.object(forKey: Self.proUntilKey) != nil {
            let until = Date(timeIntervalSince1970: d.double(forKey: Self.proUntilKey))
            proUntil = until
            storePro = cached && until > Date()
        } else {
            storePro = cached
        }
        if let raw = d.string(forKey: Self.proPlanKey) { activePlan = Plan(rawValue: raw) }
    }

    // Developer emails that always get Pro access.
    // These accounts see the full app exactly as a paying user would —
    // the paywall still shows for non-developer accounts.
    #if DEBUG
    private static let developerEmails: Set<String> = [
        "eminhuseyn313@gmail.com"
    ]
    #else
    private static let developerEmails: Set<String> = []   // never ships a Pro bypass
    #endif

    /// Returns true if the currently signed-in user is a developer.
    var isDeveloper: Bool {
        guard let email = SupabaseClient.shared.userEmail else { return false }
        return Self.developerEmails.contains(email.lowercased())
    }

    /// Call once at app launch (e.g. in App.init or .task)
    func configure() async {
        // 1. Listener FIRST (before any await) so renewals, refunds and Ask to Buy are never missed.
        startTransactionListener()
        startForegroundObserver()

        // Developer override — always Pro, no purchase needed
        checkDeveloperAccess()

        // Verify entitlements first (works offline from StoreKit's local cache), then load products.
        await refreshEntitlements()
        await loadProducts()
        await refreshEntitlements()   // subscription status needs the loaded products
    }

    private func startTransactionListener() {
        guard updateTask == nil else { return }
        updateTask = Task(priority: .background) { [weak self] in
            for await result in StoreKit.Transaction.updates {
                guard let self else { return }
                switch result {
                case .verified(let transaction):
                    await self.handleVerified(transaction)
                case .unverified(let transaction, let error):
                    // Never unlock on unverified transactions. Log only.
                    DebugLog.log("storekit", "unverified transaction \(transaction.productID): \(error.localizedDescription)")
                }
            }
        }
    }

    private func startForegroundObserver() {
        guard foregroundObserver == nil else { return }
        foregroundObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in await self?.refreshEntitlements() }
        }
    }

    /// Re-check developer access after sign-in. Call this whenever
    /// the user's auth state changes (sign-in, sign-up, token refresh).
    /// At app launch, configure() runs before sign-in completes, so
    /// isDeveloper is false — this method catches the post-auth case.
    func checkDeveloperAccess() {
        if isDeveloper {
            setStorePro(true, until: nil, plan: nil)
        }
    }

    /// Check developer access using an explicit email — avoids circular
    /// access to SupabaseClient.shared during its own initialization.
    func checkDeveloperAccess(email: String?) {
        guard let email, Self.developerEmails.contains(email.lowercased()) else { return }
        setStorePro(true, until: nil, plan: nil)
    }

    // MARK: - Role (Supabase)

    /// Reads this account's role from Supabase. Pro access = StoreKit purchase OR a pro/admin role.
    /// Network failure keeps the last known role (so an admin isn't locked out offline).
    func refreshRole() async {
        guard let uid = SupabaseClient.shared.userId else { return }
        do {
            let rows = try await SupabaseClient.shared.fetchRaw(table: "user_roles", query: "user_id=eq.\(uid.uuidString)")
            let newRole = UserRole(rawValue: (rows.first?["role"] as? String) ?? "free") ?? .free
            role = newRole
            UserDefaults.standard.set(newRole.rawValue, forKey: "paya_role")
            if !newRole.grantsPro { await refreshEntitlements() }
        } catch {
            // keep cached role
        }
    }

    /// Sign-out: roles belong to the account. Drop it and fall back to the device's StoreKit entitlement.
    func clearRole() {
        role = .free
        UserDefaults.standard.removeObject(forKey: "paya_role")
        Task { await refreshEntitlements() }
    }

    // MARK: - Load Products

    func loadProducts() async {
        if products.isEmpty { purchaseState = .loading }
        do {
            let loaded = try await Product.products(for: Self.allProductIDs)
            products = loaded
            if let sub = yearly?.subscription {
                isIntroEligible = await sub.isEligibleForIntroOffer
            } else {
                isIntroEligible = false
            }
            if purchaseState == .loading { purchaseState = .idle }
        } catch {
            if purchaseState == .loading { purchaseState = .failed(Tr.t("Couldn't load prices. Check your connection and try again.")) }
        }
    }

    // MARK: - Purchase

    func purchase(_ plan: Plan) async {
        guard let product = product(for: plan) else {
            purchaseState = .failed(Tr.t("This plan isn't available right now. Please try again."))
            return
        }

        purchaseState = .purchasing

        do {
            let result = try await product.purchase()

            switch result {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    await handleVerified(transaction)
                    purchaseState = isPro ? .purchased : .idle
                } else {
                    purchaseState = .failed(Tr.t("Purchase couldn't be verified"))
                }

            case .userCancelled:
                purchaseState = .idle

            case .pending:
                // Ask to Buy (parental controls) or other pending state. Transaction.updates delivers the result.
                purchaseState = .pending

            @unknown default:
                purchaseState = .idle
            }
        } catch {
            purchaseState = .failed(error.localizedDescription)
        }
    }

    // MARK: - Restore

    func restore() async {
        purchaseState = .loading
        do {
            try await AppStore.sync()
        } catch {
            // User cancelled the Apple ID prompt or no network: fall through and check local entitlements.
        }
        await refreshEntitlements()
        purchaseState = (storePro || role.grantsPro) ? .restored : .nothingToRestore
    }

    // MARK: - Entitlements

    private func setStorePro(_ on: Bool, until: Date?, plan: Plan?) {
        let d = UserDefaults.standard
        proUntil = on ? until : nil
        activePlan = on ? plan : nil
        if let until, on { d.set(until.timeIntervalSince1970, forKey: Self.proUntilKey) } else { d.removeObject(forKey: Self.proUntilKey) }
        if let plan, on { d.set(plan.rawValue, forKey: Self.proPlanKey) } else { d.removeObject(forKey: Self.proPlanKey) }
        storePro = on
        if !on {
            renewalDate = nil
            hasBillingIssue = false
            isInTrial = false
        }
    }

    /// Single source of truth. Looks at current entitlements (lifetime + active subscriptions)
    /// and at subscription status (grace period, billing retry).
    func refreshEntitlements() async {
        // Developer accounts always keep Pro regardless of StoreKit state
        if isDeveloper {
            setStorePro(true, until: nil, plan: nil)
            return
        }

        // Promo codes are also immune to StoreKit entitlement checks
        if wasPromoRedeemed {
            setStorePro(true, until: nil, plan: nil)
            return
        }

        var foundLifetime = false
        var bestExpiry: Date? = nil
        var bestPlan: Plan? = nil
        var trial = false
        var lifetimeJWS: String? = nil   // signed transactions to prove Pro to our server
        var bestJWS: String? = nil
        let now = Date()

        for await result in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let t) = result else {
                if case .unverified(let t, let e) = result {
                    DebugLog.log("storekit", "unverified entitlement \(t.productID): \(e.localizedDescription)")
                }
                continue
            }
            guard let plan = Plan(productID: t.productID), t.revocationDate == nil else { continue }
            if plan == .lifetime { foundLifetime = true; lifetimeJWS = result.jwsRepresentation; continue }
            if let exp = t.expirationDate, exp <= now { continue }     // expired
            let exp = t.expirationDate ?? now
            if bestExpiry == nil || exp > bestExpiry! {
                bestExpiry = exp
                bestPlan = plan
                bestJWS = result.jwsRepresentation
                trial = (t.offer?.type == .introductory)
            }
        }

        // Tell our server (fire-and-forget; never blocks the UI). It re-verifies Apple's signature itself.
        if let jws = lifetimeJWS ?? bestJWS { ProServerSync.send(jws: jws) }

        var billingIssue = false
        var willRenew = true

        // Subscription status: grace period and billing retry still count as Pro.
        for product in products {
            guard let sub = product.subscription, let statuses = try? await sub.status else { continue }
            for status in statuses {
                guard case .verified(let t) = status.transaction, t.revocationDate == nil,
                      let plan = Plan(productID: t.productID) else { continue }
                let isGrace = status.state == .inGracePeriod
                let isRetry = status.state == .inBillingRetryPeriod
                let isOK = status.state == .subscribed
                if isGrace || isRetry {
                    billingIssue = true
                    // Keep Pro for a short offline-safe window; re-checked on every foreground.
                    let until = max(t.expirationDate ?? now, now)
                    if bestExpiry == nil || until > bestExpiry! { bestExpiry = until; bestPlan = plan }
                }
                if isOK || isGrace || isRetry {
                    if case .verified(let info) = status.renewalInfo { willRenew = info.willAutoRenew }
                }
            }
        }

        if foundLifetime {
            setStorePro(true, until: nil, plan: .lifetime)
            renewalDate = nil
            hasBillingIssue = false
            isInTrial = false
        } else if let bestExpiry, let bestPlan {
            setStorePro(true, until: bestExpiry.addingTimeInterval(Self.offlineLeeway), plan: bestPlan)
            renewalDate = bestExpiry
            hasBillingIssue = billingIssue
            willAutoRenew = willRenew
            isInTrial = trial
        } else {
            setStorePro(false, until: nil, plan: nil)
        }
        await refreshIntroEligibility()
    }

    private func refreshIntroEligibility() async {
        if let sub = yearly?.subscription {
            isIntroEligible = await sub.isEligibleForIntroOffer
        }
    }

    private func handleVerified(_ transaction: StoreKit.Transaction) async {
        // Recompute from StoreKit instead of trusting one transaction: handles renewals,
        // upgrades, refunds (revocationDate), expiry and Ask to Buy approvals the same way.
        await transaction.finish()
        await refreshEntitlements()
    }

    // MARK: - Promo Codes

    /// SHA-256 hashes of valid promo codes. Never store plaintext codes in the
    /// binary — anyone can run `strings` on the IPA. To add a new code:
    ///   1. Decide the code (e.g. "PAYA-LAUNCH-2026")
    ///   2. Normalize: uppercase, trim whitespace
    ///   3. Run: echo -n "PAYA-LAUNCH-2026" | shasum -a 256
    ///   4. Add the hash below
    #if DEBUG
    private static let validPromoHashes: Set<String> = [
        // PAYA-REVIEW-2026
        "d123339e7d32c4fff8d645029e609b778bff3c9e49ad07a548b6e900370da7b9",
        // PAYA-BETA-VIP
        "78b25b5cab397eac742811d15affcd91b580dc5cab1462a9b021aa500c6aa272",
        // PAYA-PRESS-ACCESS
        "3bd9068c77015540946c229e90988395e00bdd58bb0f912d2b9ba2da22d692e5",
        // PAYA-EMIN-DEV
        "20ad2161a9d783549f22c033f1c89dcee594b27dbb4aedaad4afc9e3d298b433",
    ]
    #else
    // Release: use App Store Connect Offer Codes (Guideline 3.1.1), not binary-embedded codes.
    private static let validPromoHashes: Set<String> = []
    #endif

    private static func sha256(_ input: String) -> String {
        let hash = SHA256.hash(data: Data(input.utf8))
        return hash.map { String(format: "%02x", $0) }.joined()
    }

    /// Returns true if the code was valid and Pro was activated.
    @discardableResult
    func redeemPromoCode(_ code: String) -> Bool {
        let normalized = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let hash = Self.sha256(normalized)
        if Self.validPromoHashes.contains(hash) {
            setStorePro(true, until: nil, plan: nil)
            UserDefaults.standard.set(hash, forKey: "paya_promo_code_used")
            purchaseState = .purchased
            return true
        }
        return false
    }

    var wasPromoRedeemed: Bool {
        // S-16: promo keys never grant Pro in release builds, even if a
        // stale value sits in UserDefaults.
        #if DEBUG
        return UserDefaults.standard.string(forKey: "paya_promo_code_used") != nil
        #else
        UserDefaults.standard.removeObject(forKey: "paya_promo_code_used")
        return false
        #endif
    }

    // MARK: - Feature Gating

    /// Check if a specific premium feature is available.
    /// Use this throughout the app to gate pro features.
    static var isProUser: Bool {
        PurchaseManager.shared.isPro
    }
}

// MARK: - Pro Feature Gate Modifier

/// Usage: `.requiresPro()` on any card that should blur + show upgrade prompt for free users
struct ProGateModifier: ViewModifier {
    @State private var showPaywall = false
    let isPro: Bool

    func body(content: Content) -> some View {
        if isPro {
            content
        } else {
            content
                .blur(radius: 3)
                .allowsHitTesting(false)
                .overlay {
                    VStack(spacing: 6) {
                        Image(systemName: "lock.fill")
                            .font(.pulse(size: 16, weight: .semibold))
                            .foregroundColor(Pulse.ai)
                        Text("Pro feature")
                            .font(.pulse(size: 13, weight: .bold))
                            .foregroundColor(Pulse.aiText)
                        Button {
                            showPaywall = true
                        } label: {
                            Text("Unlock")
                                .font(.pulse(size: 13, weight: .bold))
                                .foregroundColor(Pulse.onFill)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 5)
                                .background(Pulse.ai)
                                .clipShape(Capsule())

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.ultraThinMaterial.opacity(0.6))
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                }
                .sheet(isPresented: $showPaywall) {
                    PaywallView()
                }
        }
    }
}

extension View {
    func requiresPro() -> some View {
        modifier(ProGateModifier(isPro: PurchaseManager.shared.isPro))
    }
}

// MARK: - Pro-Gated Wrapper

/// Replaces the content entirely with a compact upgrade prompt when not Pro.
/// Use for features that shouldn't even preview (export, doctor report).
struct ProGate<Content: View>: View {
    let featureName: String
    @ViewBuilder let content: () -> Content
    @State private var showPaywall = false

    var body: some View {
        if PurchaseManager.isProUser {
            content()
        } else {
            Button {
                showPaywall = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "lock.fill")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.ai)
                    Text(featureName)
                        .foregroundColor(Pulse.textPrimary)
                    Spacer()
                    Text("PRO")
                        .font(.pulse(size: 13, weight: .black))
                        .foregroundColor(Pulse.onFill)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Pulse.ai)
                        .clipShape(Capsule())
                }
            }
            .sheet(isPresented: $showPaywall) {
                PaywallView()
            }
        }
    }
}

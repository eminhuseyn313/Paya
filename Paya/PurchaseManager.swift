import StoreKit
import SwiftUI
import CryptoKit

// MARK: - Paya Pro Purchase Manager
//
// Manages the single non-consumable "Paya Pro — Lifetime" IAP.
// Uses StoreKit 2 (async/await, StoreKit.Transaction.currentEntitlements).
//
// Freemium gating strategy:
//   FREE tier  → core workout tracking, basic nutrition logging,
//                HealthKit sync, body weight tracking, 30-day history
//   PRO tier   → AI coaching (Claude/Gemini), advanced analytics
//                (correlations, trends, preference learning),
//                unlimited history, daily routines, weekly digest,
//                progress photos, export data
//
// The $14.99 one-time model is a deliberate differentiator vs
// subscription-heavy competitors (Whoop $30/mo, Oura $6/mo).

@MainActor
@Observable
final class PurchaseManager {

    static let shared = PurchaseManager()

    // Product ID must match App Store Connect + Products.storekit
    static let proProductID = "com.paya.pro.lifetime"

    // MARK: State

    /// Pro via this device's purchase / promo / debug developer bypass.
    var storePro: Bool = false {
        didSet { UserDefaults.standard.set(storePro, forKey: "paya_is_pro") }
    }
    /// Effective Pro = store entitlement OR a server role (pro/admin). Derived on purpose: the role
    /// can never be overwritten by a late StoreKit check finishing after the role arrives.
    var isPro: Bool { storePro || role.grantsPro }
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
    var product: Product? = nil
    var purchaseState: PurchaseState = .idle

    enum PurchaseState: Equatable {
        case idle
        case loading
        case purchasing
        case purchased
        case failed(String)
        case restored
    }

    // MARK: - Init

    private var updateTask: Task<Void, Never>? = nil

    init() {
        // Check saved state immediately for instant UI
        storePro = UserDefaults.standard.bool(forKey: "paya_is_pro")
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
        // Developer override — always Pro, no purchase needed
        checkDeveloperAccess()

        // Load product
        await loadProduct()

        // Verify entitlements (the source of truth, overrides UserDefaults)
        await refreshEntitlements()

        // Listen for transaction updates (family sharing, refunds, etc.)
        updateTask = Task(priority: .background) { [weak self] in
            for await result in StoreKit.Transaction.updates {
                guard let self else { return }
                if case .verified(let transaction) = result {
                    await self.handleVerified(transaction)
                }
            }
        }
    }

    /// Re-check developer access after sign-in. Call this whenever
    /// the user's auth state changes (sign-in, sign-up, token refresh).
    /// At app launch, configure() runs before sign-in completes, so
    /// isDeveloper is false — this method catches the post-auth case.
    func checkDeveloperAccess() {
        if isDeveloper {
            storePro = true  // didSet writes to UserDefaults
        }
    }

    /// Check developer access using an explicit email — avoids circular
    /// access to SupabaseClient.shared during its own initialization.
    func checkDeveloperAccess(email: String?) {
        guard let email, Self.developerEmails.contains(email.lowercased()) else { return }
        storePro = true  // didSet writes to UserDefaults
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

    // MARK: - Load Product

    func loadProduct() async {
        purchaseState = .loading
        do {
            let products = try await Product.products(for: [Self.proProductID])
            product = products.first
            purchaseState = .idle
        } catch {
            purchaseState = .failed("Couldn't load products")
        }
    }

    // MARK: - Purchase

    func purchase() async {
        guard let product else {
            purchaseState = .failed("Product not available")
            return
        }

        purchaseState = .purchasing

        do {
            let result = try await product.purchase()

            switch result {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    await handleVerified(transaction)
                    purchaseState = .purchased
                } else {
                    purchaseState = .failed("Purchase couldn't be verified")
                }

            case .userCancelled:
                purchaseState = .idle

            case .pending:
                // Ask to Buy (parental controls) or other pending state
                purchaseState = .idle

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
        try? await AppStore.sync()
        await refreshEntitlements()
        purchaseState = storePro ? .restored : .idle
    }

    // MARK: - Entitlements

    private func refreshEntitlements() async {
        // Server-granted roles (pro/admin) keep Pro regardless of StoreKit state
        // Developer accounts always keep Pro regardless of StoreKit state
        if isDeveloper {
            storePro = true
            UserDefaults.standard.set(true, forKey: "paya_is_pro")
            return
        }

        // Promo codes are also immune to StoreKit entitlement checks
        if wasPromoRedeemed {
            storePro = true
            return
        }

        var foundPro = false

        for await result in StoreKit.Transaction.currentEntitlements {
            if case .verified(let transaction) = result {
                if transaction.productID == Self.proProductID
                    && transaction.revocationDate == nil {
                    foundPro = true
                }
            }
        }

        storePro = foundPro
        UserDefaults.standard.set(foundPro, forKey: "paya_is_pro")
    }

    private func handleVerified(_ transaction: StoreKit.Transaction) async {
        if transaction.productID == Self.proProductID
            && transaction.revocationDate == nil {
            storePro = true
            UserDefaults.standard.set(true, forKey: "paya_is_pro")
        } else if transaction.productID == Self.proProductID
            && transaction.revocationDate != nil {
            // Refunded
            storePro = false
            UserDefaults.standard.set(false, forKey: "paya_is_pro")
        }

        await transaction.finish()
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
            storePro = true
            UserDefaults.standard.set(true, forKey: "paya_is_pro")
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

import Foundation

// MARK: - Pro -> server sync
//
// After PurchaseManager finds a verified StoreKit entitlement, it hands us the signed transaction
// (JWS). We post it to the `verify-purchase` Edge Function, which checks Apple's signature itself
// and records Pro in `pro_entitlements`. The `coach` function then applies the Pro AI cap (60/month).
//
// Fire-and-forget: never throws to the caller, never blocks the UI, errors only go to the debug log.
// Nothing is sent for guests (no account token).

@MainActor
enum ProServerSync {

    /// Same Info.plist / fallback as SupabaseClient (that file is not edited for this).
    private static let baseURL: String = {
        let plist = Bundle.main.infoDictionary?["SUPABASE_URL"] as? String
        if let plist, !plist.isEmpty, !plist.contains("$(") { return plist }
        return "https://bpvvodmhgdrfjxvdjjqu.supabase.co"
    }()

    /// Don't re-send the same transaction for the same account within this window.
    private static let resendAfter: TimeInterval = 3600
    private static var lastSent: (key: String, at: Date)?

    /// Returns immediately; the network call runs in its own task (it suspends, it never blocks the UI).
    static func send(jws: String) {
        guard let uid = SupabaseClient.shared.userId else { return }   // guest: nothing to attach Pro to
        let key = "\(uid.uuidString)|\(jws.hashValue)"
        if let last = lastSent, last.key == key, Date().timeIntervalSince(last.at) < resendAfter { return }
        lastSent = (key, Date())
        Task {
            let ok = await post(jws: jws)
            // On failure, allow a retry on the next entitlement refresh.
            if !ok, lastSent?.key == key { lastSent = nil }
        }
    }

    private static func post(jws: String) async -> Bool {
        // The access token is kept in the Keychain by SupabaseClient.
        guard let token = KeychainStore.get("supabase_access_token"), !token.isEmpty,
              let url = URL(string: "\(baseURL)/functions/v1/verify-purchase"),
              let body = try? JSONSerialization.data(withJSONObject: ["jws": jws]) else { return false }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.httpBody = body
        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else { return false }
            if http.statusCode < 300 {
                DebugLog.log("pro-sync", "server accepted purchase")
                return true
            }
            DebugLog.log("pro-sync", "server answered \(http.statusCode)")
            return false
        } catch {
            DebugLog.log("pro-sync", "failed: \(error.localizedDescription)")
            return false
        }
    }
}

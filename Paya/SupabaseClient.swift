import Foundation

// MARK: - Supabase Client
// Lightweight Supabase REST client using URLSession.
// No external SDK dependency — talks directly to PostgREST + GoTrue.

@MainActor @Observable
final class SupabaseClient {

    static let shared = SupabaseClient()

    // Read from Info.plist (injected by Secrets.xcconfig via build settings).
    // Falls back to hardcoded values when xcconfig isn't set — Supabase
    // anon keys are public-facing by design (RLS protects data), so this
    // is safe; the xcconfig approach just keeps JWT strings out of the
    // binary's symbol table and lets you rotate without a code change.
    private let baseURL: String = {
        let plist = Bundle.main.infoDictionary?["SUPABASE_URL"] as? String
        if let plist, !plist.isEmpty, !plist.contains("$(") {
            return plist
        }
        return "https://bpvvodmhgdrfjxvdjjqu.supabase.co"
    }()
    private let anonKey: String = {
        let plist = Bundle.main.infoDictionary?["SUPABASE_ANON_KEY"] as? String
        if let plist, !plist.isEmpty, !plist.contains("$(") {
            return plist
        }
        return "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImJwdnZvZG1oZ2RyZmp4dmRqanF1Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODY4NjM5NjEsImV4cCI6MjEwMjQzOTk2MX0.53vSIiui9hNLaUX34M_pOvYDH1L9cr8JFjE6qz7Y4Zk"
    }()

    var isSignedIn = false

    /// Tri-state, distinct from `isSignedIn`: `.unknown` covers the gap
    /// while a stored-but-expired token is being refreshed on launch.
    /// ContentView gates on THIS, not `isSignedIn` directly — `isSignedIn`
    /// starts `false` and only flips true once restore/refresh completes,
    /// so gating on it alone showed the sign-in screen for a beat on every
    /// launch where the access token had expired (session lasts ~1h; any
    /// launch after that triggers `refreshAccessToken()`, which is async),
    /// then silently swapped to the home screen the instant the refresh
    /// resolved — exactly the "login page flashes then home opens with no
    /// action" symptom. Showing a neutral splash during `.unknown` instead
    /// removes the incorrect intermediate state entirely.
    enum AuthState: Equatable { case unknown, signedIn, signedOut, guest }
    var authState: AuthState = .unknown

    /// True when the user chose "Continue without account" — all features
    /// work locally, but cloud sync is disabled. Persisted so the choice
    /// survives relaunch. The user can sign up later from Settings.
    var isGuestMode: Bool {
        authState == .guest
    }

    var userId: UUID?
    var userEmail: String?
    var isSyncing = false
    var lastSyncDate: Date?
    var syncError: String?
    /// Set after signUp when email confirmation is required.
    var pendingConfirmationEmail: String? = nil
    /// QA Dec 31: true after the password-reset email link signed the user in. ContentView then asks
    /// for a new password once (the link alone never set one). Cleared by `clearPasswordRecovery()`.
    var passwordRecoveryPending = false
    func clearPasswordRecovery() { passwordRecoveryPending = false }

    private var accessToken: String? {
        didSet { KeychainStore.set(accessToken, for: "supabase_access_token") }
    }
    private var refreshToken: String? {
        didSet { KeychainStore.set(refreshToken, for: "supabase_refresh_token") }
    }

    private let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        return URLSession(configuration: config)
    }()

    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.keyEncodingStrategy = .convertToSnakeCase
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        d.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let str = try container.decode(String.self)
            // Try ISO8601 with fractional seconds first
            let fmt = ISO8601DateFormatter()
            fmt.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = fmt.date(from: str) { return date }
            fmt.formatOptions = [.withInternetDateTime]
            if let date = fmt.date(from: str) { return date }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Bad date: \(str)")
        }
        return d
    }()

    private init() {
        // One-time move of tokens from UserDefaults (legacy) into the Keychain.
        for key in ["supabase_access_token", "supabase_refresh_token"] {
            if let legacy = UserDefaults.standard.string(forKey: key) {
                KeychainStore.set(legacy, for: key)
                UserDefaults.standard.removeObject(forKey: key)
            }
        }
        accessToken = KeychainStore.get("supabase_access_token")
        refreshToken = KeychainStore.get("supabase_refresh_token")
        if UserDefaults.standard.bool(forKey: "paya_guest_mode") {
            // User previously chose "Continue without account" — restore
            // that choice so they land on the home screen, not the auth gate.
            authState = .guest
        } else if let tokenData = accessToken, !tokenData.isEmpty {
            restoreSession()
        } else {
            // No stored token at all — definitely signed out, no async gap
            // to worry about, so it's safe to resolve immediately.
            authState = .signedOut
        }
        lastSyncDate = UserDefaults.standard.object(forKey: "supabase_last_sync") as? Date
    }

    // MARK: - Auth

    struct AuthResponse: Codable {
        let accessToken: String
        let refreshToken: String
        let user: AuthUser
    }

    struct AuthUser: Codable {
        let id: UUID
        let email: String?
    }

    struct AuthError: Codable {
        let error: String?
        let errorDescription: String?
        let msg: String?

        var message: String { errorDescription ?? msg ?? error ?? Tr.t("Unknown auth error") }
    }

    /// Sign up with email + password. When Supabase has email confirmation
    /// enabled (the default), the response contains a user object but NO
    /// access/refresh tokens — the user must click the email link first.
    /// Returns true if the user is immediately signed in (confirmation
    /// disabled), false if a confirmation email was sent.
    @discardableResult
    func signUp(email: String, password: String) async throws -> Bool {
        let url = URL(string: "\(baseURL)/auth/v1/signup")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        // GoTrue REST API uses top-level "email_redirect_to" (not nested
        // inside "options" — that's the JS SDK wrapper format).
        // This URL must also be on the Supabase Auth → Redirect URLs allowlist.
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "email": email,
            "password": password,
            "email_redirect_to": "paya://auth/callback"
        ] as [String: Any])

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw SyncError.networkError }

        if http.statusCode >= 400 {
            let authErr = try? decoder.decode(AuthError.self, from: data)
            throw SyncError.auth(authErr?.message ?? Tr.f("Sign up failed (%lld)", http.statusCode))
        }

        // When email confirmation is enabled, Supabase returns a user
        // object without tokens. Try to decode as AuthResponse first;
        // if that fails, the user needs to confirm their email.
        if let auth = try? decoder.decode(AuthResponse.self, from: data) {
            applySession(auth)
            return true  // immediately signed in
        }

        // Confirmation required — store the email so we can show it in
        // the "check your inbox" state.
        pendingConfirmationEmail = email
        markPendingAuthFlow(email: email)
        return false  // confirmation email sent
    }

    func signIn(email: String, password: String) async throws {
        let url = URL(string: "\(baseURL)/auth/v1/token?grant_type=password")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "email": email,
            "password": password
        ])

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw SyncError.networkError }

        if http.statusCode >= 400 {
            let authErr = try? decoder.decode(AuthError.self, from: data)
            throw SyncError.auth(authErr?.message ?? Tr.f("Sign in failed (%lld)", http.statusCode))
        }

        let auth = try decoder.decode(AuthResponse.self, from: data)
        applySession(auth)
    }

    /// Send a password reset email via GoTrue.
    /// The email contains a link that opens the app via the redirect URL.
    func resetPassword(email: String) async throws {
        let url = URL(string: "\(baseURL)/auth/v1/recover")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "email": email,
            "redirect_to": "paya://auth/callback"
        ] as [String: Any])

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw SyncError.networkError }

        if http.statusCode >= 400 {
            let authErr = try? decoder.decode(AuthError.self, from: data)
            throw SyncError.auth(authErr?.message ?? Tr.f("Password reset failed (%lld)", http.statusCode))
        }
        // Success — Supabase sends the email. No token in response.
        markPendingAuthFlow(email: email, recovery: true)   // QA Dec 31: remember this was a reset
    }

    /// Update the user's password (requires a valid access token — e.g.
    /// after clicking the reset link which logs the user in automatically).
    func updatePassword(newPassword: String) async throws {
        guard let token = accessToken else { throw SyncError.auth("Not signed in") }
        let url = URL(string: "\(baseURL)/auth/v1/user")!
        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "password": newPassword
        ])

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw SyncError.networkError }

        if http.statusCode >= 400 {
            let authErr = try? decoder.decode(AuthError.self, from: data)
            throw SyncError.auth(authErr?.message ?? Tr.f("Password update failed (%lld)", http.statusCode))
        }
    }

    /// Delete the current user's account. Requires the service_role key on the
    /// backend, so we use the GoTrue admin endpoint through a Supabase Edge
    /// Function or RLS policy. For now, we sign out locally and mark for
    /// manual deletion — or use the user-facing delete if the project's
    /// GoTrue config allows it.
    ///
    /// Apple requires apps with account creation to offer account deletion.
    func deleteAccount() async throws {
        // GoTrue has no self-delete endpoint; deletion runs in the
        // `delete-account` Edge Function (service role: wipes the user's
        // rows + storage, revokes the auth user). See
        // supabase/functions/delete-account.
        guard let token = accessToken else { throw SyncError.auth("Not signed in") }
        let url = URL(string: "\(baseURL)/functions/v1/delete-account")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let (_, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw SyncError.networkError }
        guard http.statusCode < 400 else {
            throw SyncError.auth(Tr.f("Account deletion failed (%lld). Please try again or contact support.", http.statusCode))
        }
        // Account is gone server-side. Keep the last-user marker so the NEXT
        // account to sign in on this device triggers the different-user wipe
        // instead of inheriting the deleted user's local health data.
        signOut()
    }

    /// Asks the `coach` Edge Function (AI session coach) for short suggestions.
    /// Sends ONLY the aggregate summary from SessionAdvisor.aiSummary. Throws if the
    /// function is not deployed or the user is not signed in.
    /// One quick retry on a brand-new connection when the first try times out or the connection drops.
    /// (A stuck connection on a flaky network often works on the second go.)
    private func dataWithRetry(for request: URLRequest) async throws -> (Data, URLResponse) {
        // Two different routes, so one stuck connection type cannot block the AI:
        //  1) fresh plain-TCP connection (no HTTP/3): the log shows stuck QUIC packets on this network,
        //  2) the normal session (HTTP/3 allowed) in case TCP is the blocked one.
        // Hard limits: 20 s + 15 s, so a screen never spins for minutes.
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 20
        cfg.waitsForConnectivity = false
        var first = request
        first.assumesHTTP3Capable = false
        first.timeoutInterval = 20
        do { return try await URLSession(configuration: cfg).data(for: first) }
        catch let e as URLError where [.timedOut, .networkConnectionLost, .cannotConnectToHost].contains(e.code) {
            var second = request
            second.timeoutInterval = 15
            return try await session.data(for: second)
        }
    }

    func askCoach(summary: [String: Any]) async throws -> String {
        // S-04: server-side AI stays off until the AI feature flag is on
        // (and the consent dialog from the privacy work is in place).
        guard FeatureFlags.externalAI else { throw SyncError.auth(Tr.t("AI features are not available in this version.")) }
        // Defence in depth: whatever screen calls this, nothing leaves the phone without the person's consent
        // (same switch as Settings > Allow External AI and the .aiConsentDialog "Allow" button).
        guard UserDefaults.standard.bool(forKey: "hasConsentedToExternalAI") else { throw SyncError.auth(Tr.t("AI data sharing is not enabled. Turn on \"Allow External AI\" in Settings to use cloud-based AI features.")) }
        guard let token = accessToken else { throw SyncError.auth("Not signed in") }
        let url = URL(string: "\(baseURL)/functions/v1/coach")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: summary)
        let (data, response) = try await dataWithRetry(for: request)
        guard let http = response as? HTTPURLResponse else { throw SyncError.networkError }
        if http.statusCode == 429 { throw SyncError.download("quota reached") }
        guard http.statusCode < 400 else {
            // Keep the server's short reason ("bad model output", "upstream error"...) so the app can say why.
            let reason = ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["error"] as? String ?? ""
            throw SyncError.download("AI server error \(http.statusCode): \(String(reason.prefix(60)))")
        }
        let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        return (obj?["text"] as? String) ?? ""
    }

    // MARK: AI connection test (no health data is ever sent here)

    /// True when a sign-in token is stored on this phone.
    var hasAIToken: Bool { accessToken != nil }

    struct CoachPing {
        let status: Int?        // nil = no answer at all
        let detail: String      // the server's short error text, or the URL error code
        let body: String        // the server's `text` on success (full test only)
    }

    /// Calls the `coach` function. `full == false`: a deliberately empty request, so the server
    /// answers "bad request" (400) before it counts anything: proves the function is deployed and
    /// the sign-in token is accepted, and uses NO AI message. `full == true`: a tiny made-up daily
    /// sample (no personal data) that runs the whole path, and uses ONE AI message.
    func coachPing(full: Bool) async -> CoachPing {
        guard let token = accessToken else { return CoachPing(status: nil, detail: "no token", body: "") }
        guard let url = URL(string: "\(baseURL)/functions/v1/coach") else { return CoachPing(status: nil, detail: "bad url", body: "") }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 25
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let body: [String: Any] = full
            ? ["task": "daily", "language": "en", "goal": "stayFit",
               "yesterday": ["sleepHours": 7.5, "steps": 8000], "last7": ["sleepHours": 7.0, "steps": 7500]]
            : ["task": "daily"]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        do {
            let (data, response) = try await dataWithRetry(for: request)
            guard let http = response as? HTTPURLResponse else { return CoachPing(status: nil, detail: "no http", body: "") }
            let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            let err = (obj?["error"] as? String) ?? (obj?["message"] as? String) ?? ""
            return CoachPing(status: http.statusCode, detail: String(err.prefix(60)), body: (obj?["text"] as? String) ?? "")
        } catch {
            return CoachPing(status: nil, detail: "url error \((error as NSError).code)", body: "")
        }
    }

    /// Generic food search through the `food-search` Edge Function (USDA FoodData Central).
    /// The USDA key lives on the server, never in the app. Only the search words are sent.
    /// Uses the public anon key, so it also works without an account. Returns [] on any problem.
    func searchFoodsUSDA(query: String) async -> [[String: Any]] {
        guard let url = URL(string: "\(baseURL)/functions/v1/food-search") else { return [] }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 12
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        // QA Dec 31: food-search now needs a signed-in user (security review), so send the user's own token.
        request.setValue("Bearer \(accessToken ?? anonKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["query": query])
        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse, http.statusCode == 200,
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }
        return (obj["foods"] as? [[String: Any]]) ?? []
    }

    // MARK: - Sign In with Apple (via Supabase OAuth)

    /// Exchanges the Apple ID credential (identity token) for a Supabase session.
    /// Supabase GoTrue accepts Apple's id_token directly via the
    /// `POST /auth/v1/token?grant_type=id_token` endpoint.
    ///
    /// Apple Review Guideline 4.8 requires Sign In with Apple whenever
    /// any other third-party auth method is offered.
    func signInWithApple(idToken: String, nonce: String, fullName: PersonNameComponents?) async throws {
        let url = URL(string: "\(baseURL)/auth/v1/token?grant_type=id_token")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(anonKey, forHTTPHeaderField: "apikey")

        var body: [String: Any] = [
            "provider": "apple",
            "id_token": idToken,
            "nonce": nonce
        ]

        // Apple sends the user's name only on the FIRST sign-in.
        // After that, the credential's fullName is nil. We pass it
        // to Supabase so it can store it in user_metadata.
        if let name = fullName {
            var meta: [String: String] = [:]
            if let given = name.givenName { meta["full_name"] = given }
            if let family = name.familyName {
                meta["full_name"] = (meta["full_name"].map { $0 + " " } ?? "") + family
            }
            if !meta.isEmpty {
                body["data"] = meta
            }
        }

        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw SyncError.networkError }

        if http.statusCode >= 400 {
            let authErr = try? decoder.decode(AuthError.self, from: data)
            throw SyncError.auth(authErr?.message ?? Tr.f("Apple sign-in failed (%lld)", http.statusCode))
        }

        let auth = try decoder.decode(AuthResponse.self, from: data)
        applySession(auth)
    }

    /// Sends Apple's one-time authorization code to the `apple-link` Edge Function,
    /// which stores the Apple refresh token so Delete Account can revoke it
    /// (App Store guideline 5.1.1(v)). Best effort: never blocks sign-in.
    func linkAppleAccount(authorizationCode: String) async {
        guard let token = accessToken else { return }
        let url = URL(string: "\(baseURL)/functions/v1/apple-link")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["authorization_code": authorizationCode])
        _ = try? await session.data(for: request)
    }

    func signOut() {
        accessToken = nil
        refreshToken = nil
        isSignedIn = false
        authState = .signedOut
        userId = nil
        userEmail = nil
        pendingConfirmationEmail = nil
        KeychainStore.set(nil, for: "supabase_access_token")
        KeychainStore.set(nil, for: "supabase_refresh_token")
        UserDefaults.standard.removeObject(forKey: "paya_guest_mode")
        Task { @MainActor in PurchaseManager.shared.clearRole() }   // roles belong to the account, not the device
    }

    // MARK: - Guest Mode

    /// Enter local-only mode — all features work, cloud sync is disabled.
    /// The user can create an account later from Settings.
    func enterGuestMode() {
        UserDefaults.standard.set(true, forKey: "paya_guest_mode")
        authState = .guest
    }

    /// Exit guest mode (called when user decides to create an account).
    /// Does NOT sign out — just clears the guest flag so the auth gate
    /// appears. Once they sign in/up, the normal flow resumes.
    func exitGuestMode() {
        UserDefaults.standard.removeObject(forKey: "paya_guest_mode")
        authState = .signedOut
    }

    /// Handle the deep link callback from Supabase email confirmation.
    /// Supabase redirects to: paya://auth/callback#access_token=...&refresh_token=...
    /// The tokens are in the URL fragment (after #), not query parameters.
    func handleAuthCallback(url: URL) async {
        // S-02: only accept a callback if THIS app started a sign-up / reset
        // in the last 24 h. A random paya:// link from another app is ignored.
        guard hasPendingAuthFlow else { return }
        guard url.scheme == "paya", url.host == "auth" else { return }

        // Supabase puts tokens in the fragment: #access_token=...&refresh_token=...&...
        guard let fragment = url.fragment else {
            if let code = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "code" })?.value {
                await exchangeCodeForSession(code: code)
            }
            return
        }

        let params = parseFragment(fragment)

        if let access = params["access_token"],
           let refresh = params["refresh_token"] {
            // S-02: ask the server who this token belongs to BEFORE storing
            // anything or changing any state. Nothing is trusted from the JWT.
            guard let verified = await verifyTokenWithServer(access), belongsToPendingFlow(verified.email) else {
                syncError = Tr.t("Failed to verify email confirmation")
                return
            }
            // QA Dec 31: Supabase marks a reset link with type=recovery in the fragment.
            let isRecovery = params["type"] == "recovery" || pendingFlowIsRecovery
            applySession(AuthResponse(accessToken: access, refreshToken: refresh, user: verified))
            pendingConfirmationEmail = nil
            clearPendingAuthFlow()
            if isRecovery { passwordRecoveryPending = true }
        } else if let errorDesc = params["error_description"] {
            syncError = errorDesc.removingPercentEncoding ?? errorDesc
        }
    }

    // MARK: - Pending auth flow (S-02)

    private static let pendingFlowKey = "paya_pending_auth_flow_at"

    private var hasPendingAuthFlow: Bool {
        guard let t = UserDefaults.standard.object(forKey: Self.pendingFlowKey) as? Date else { return false }
        return Date().timeIntervalSince(t) < 24 * 3600
    }
    /// QA Dec 31 (security review): the link must belong to the email this phone asked about. Before,
    /// any app could open paya://auth/callback with someone else's valid token during the 24 h window
    /// and sign this phone into that other account.
    private static let pendingEmailKey = "paya_pending_auth_email"
    private static let pendingRecoveryKey = "paya_pending_auth_recovery"   // QA Dec 31
    private func markPendingAuthFlow(email: String, recovery: Bool = false) {
        UserDefaults.standard.set(Date(), forKey: Self.pendingFlowKey)
        UserDefaults.standard.set(email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), forKey: Self.pendingEmailKey)
        UserDefaults.standard.set(recovery, forKey: Self.pendingRecoveryKey)
    }
    private var pendingFlowIsRecovery: Bool { UserDefaults.standard.bool(forKey: Self.pendingRecoveryKey) }
    private func clearPendingAuthFlow() {
        UserDefaults.standard.removeObject(forKey: Self.pendingFlowKey)
        UserDefaults.standard.removeObject(forKey: Self.pendingEmailKey)
        UserDefaults.standard.removeObject(forKey: Self.pendingRecoveryKey)
    }
    private func belongsToPendingFlow(_ email: String?) -> Bool {
        guard let want = UserDefaults.standard.string(forKey: Self.pendingEmailKey), !want.isEmpty,
              let got = email?.lowercased(), !got.isEmpty else { return false }
        return want == got
    }

    /// GET /auth/v1/user with the candidate token. Returns the user only if
    /// the server accepts the token.
    private func verifyTokenWithServer(_ token: String) async -> AuthUser? {
        guard let url = URL(string: "\(baseURL)/auth/v1/user") else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse, http.statusCode == 200,
              let user = try? decoder.decode(AuthUser.self, from: data) else { return nil }
        return user
    }

    /// Exchange an auth code (PKCE flow) for a session.
    private func exchangeCodeForSession(code: String) async {
        let url = URL(string: "\(baseURL)/auth/v1/token?grant_type=authorization_code")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        request.httpBody = try? JSONSerialization.data(withJSONObject: [
            "auth_code": code
        ])

        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse, http.statusCode < 400,
              let auth = try? decoder.decode(AuthResponse.self, from: data),
              belongsToPendingFlow(auth.user.email) else {   // QA Dec 31: same check as the token link
            syncError = Tr.t("Failed to verify email confirmation")
            return
        }
        let isRecovery = pendingFlowIsRecovery   // QA Dec 31: the code link carries no type, so use what this phone asked for
        applySession(auth)
        pendingConfirmationEmail = nil
        clearPendingAuthFlow()
        if isRecovery { passwordRecoveryPending = true }
    }

    private func parseFragment(_ fragment: String) -> [String: String] {
        var result: [String: String] = [:]
        let pairs = fragment.split(separator: "&")
        for pair in pairs {
            let kv = pair.split(separator: "=", maxSplits: 1)
            guard kv.count == 2 else { continue }
            result[String(kv[0])] = String(kv[1])
        }
        return result
    }

    private func applySession(_ auth: AuthResponse) {
        accessToken = auth.accessToken
        refreshToken = auth.refreshToken
        userId = auth.user.id
        userEmail = auth.user.email
        isSignedIn = true
        authState = .signedIn

        // Re-check developer Pro access now that we know the email.
        // configure() runs at app launch before sign-in, so isDeveloper
        // was false then — this catches the post-auth case.
        PurchaseManager.shared.checkDeveloperAccess(email: auth.user.email)
        Task { @MainActor in await PurchaseManager.shared.refreshRole() }
    }

    private func restoreSession() {
        guard let token = accessToken, !token.isEmpty else { return }
        // Decode JWT payload to check expiry and get user info
        let parts = token.split(separator: ".")
        guard parts.count == 3,
              let payload = base64Decode(String(parts[1])),
              let json = try? JSONSerialization.jsonObject(with: payload) as? [String: Any] else {
            signOut()
            return
        }

        if let exp = json["exp"] as? Double, Date(timeIntervalSince1970: exp) < .now {
            // Token expired — try refresh
            // QA Dec 31: the splash waited for this refresh (up to 30 s on a slow network). When we know
            // who was signed in, open the app at once and refresh in the background. API calls that hit
            // the old token refresh and retry on their own; the server saying no (4xx) still signs out.
            let knownUser = (json["sub"] as? String).flatMap(UUID.init(uuidString:))
                ?? UserDefaults.standard.string(forKey: "paya_last_signed_in_user").flatMap(UUID.init(uuidString:))
            if let uid = knownUser {
                userId = uid
                if let email = json["email"] as? String { userEmail = email }
                isSignedIn = true
                authState = .signedIn
                PurchaseManager.shared.checkDeveloperAccess(email: userEmail)
            }
            Task { await refreshAccessToken() }
            return
        }

        if let sub = json["sub"] as? String, let uid = UUID(uuidString: sub) {
            userId = uid
        }
        if let email = json["email"] as? String {
            userEmail = email
        }
        isSignedIn = true
        authState = .signedIn
        PurchaseManager.shared.checkDeveloperAccess(email: userEmail)
        Task { @MainActor in await PurchaseManager.shared.refreshRole() }
    }

    /// Dec 27: one token refresh at a time. Gym Duo now reads several tables side by side; with an expired
    /// token each read would refresh at once, and the server only accepts a refresh token once, so the
    /// second refresh could sign the person out. Everyone waits for the same refresh instead.
    private var refreshing: Task<Void, Never>? = nil

    private func refreshAccessToken() async {
        if let running = refreshing { await running.value; return }
        let t = Task { await self.refreshAccessTokenNow() }
        refreshing = t
        await t.value
        refreshing = nil
    }

    private func refreshAccessTokenNow() async {
        guard let refresh = refreshToken, !refresh.isEmpty else {
            signOut()
            return
        }

        let url = URL(string: "\(baseURL)/auth/v1/token?grant_type=refresh_token")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        request.httpBody = try? JSONSerialization.data(withJSONObject: [
            "refresh_token": refresh
        ])

        // Network failure (offline launch with an expired token) must NOT sign
        // the user out — only a server rejection of the refresh token does.
        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse else {
            if let uid = userId ?? (UserDefaults.standard.string(forKey: "paya_last_signed_in_user").flatMap(UUID.init(uuidString:))) {
                userId = uid
                isSignedIn = true
                authState = .signedIn   // offline: stay in, sync later
            } else {
                authState = .signedOut
            }
            return
        }
        // QA Dec 31: a server problem (5xx) is not a "no" to the refresh token. Treat it like being
        // offline (stay signed in, try again later) instead of signing everyone out during an outage.
        if http.statusCode >= 500 {
            if let uid = userId ?? (UserDefaults.standard.string(forKey: "paya_last_signed_in_user").flatMap(UUID.init(uuidString:))) {
                userId = uid
                isSignedIn = true
                authState = .signedIn
            } else {
                authState = .signedOut
            }
            return
        }
        guard http.statusCode < 400 else {
            signOut()
            return
        }

        if let auth = try? decoder.decode(AuthResponse.self, from: data) {
            applySession(auth)
        } else {
            signOut()
        }
    }

    private func base64Decode(_ str: String) -> Data? {
        var s = str
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        while s.count % 4 != 0 { s += "=" }
        return Data(base64Encoded: s)
    }

    // MARK: - REST API

    func upsertRaw(table: String, jsonData: Data) async throws {
        let url = URL(string: "\(baseURL)/rest/v1/\(table)")!
        var request = authorizedRequest(url: url, method: "POST")
        request.setValue("resolution=merge-duplicates", forHTTPHeaderField: "Prefer")
        request.httpBody = jsonData

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw SyncError.networkError }

        if http.statusCode == 401 {
            await refreshAccessToken()
            guard isSignedIn else { throw SyncError.auth("Session expired") }
            var retry = authorizedRequest(url: url, method: "POST")
            retry.setValue("resolution=merge-duplicates", forHTTPHeaderField: "Prefer")
            retry.httpBody = jsonData
            let (d2, r2) = try await session.data(for: retry)
            guard let h2 = r2 as? HTTPURLResponse else { throw SyncError.networkError }
            guard h2.statusCode < 400 else {
                throw SyncError.server(table: table, status: h2.statusCode, code: SyncError.code(in: d2))
            }
            return
        }

        if http.statusCode >= 400 {
            // S-21: never show the raw server body to the user.
            let code = SyncError.code(in: data)
            DebugLog.log("sync", "Upsert \(table) failed (\(http.statusCode)) code \(code ?? "-") body bytes: \(data.count)")
            throw SyncError.server(table: table, status: http.statusCode, code: code)
        }
    }

    func upsert<T: Encodable>(table: String, rows: [T]) async throws {
        guard !rows.isEmpty else { return }
        let url = URL(string: "\(baseURL)/rest/v1/\(table)")!
        var request = authorizedRequest(url: url, method: "POST")
        request.setValue("resolution=merge-duplicates", forHTTPHeaderField: "Prefer")
        request.httpBody = try encoder.encode(rows)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw SyncError.networkError }

        if http.statusCode == 401 {
            await refreshAccessToken()
            guard isSignedIn else { throw SyncError.auth("Session expired") }
            // Retry once
            var retry = authorizedRequest(url: url, method: "POST")
            retry.setValue("resolution=merge-duplicates", forHTTPHeaderField: "Prefer")
            retry.httpBody = try encoder.encode(rows)
            let (d2, r2) = try await session.data(for: retry)
            guard let h2 = r2 as? HTTPURLResponse else { throw SyncError.networkError }
            guard h2.statusCode < 400 else {
                throw SyncError.server(table: table, status: h2.statusCode, code: SyncError.code(in: d2))
            }
            return
        }

        if http.statusCode >= 400 {
            // S-21: never show the raw server body to the user; only its error code is kept.
            let code = SyncError.code(in: data)
            DebugLog.log("sync", "Upsert \(table) failed (\(http.statusCode)) code \(code ?? "-") body bytes: \(data.count)")
            throw SyncError.server(table: table, status: http.statusCode, code: code)
        }
    }

    func fetch<T: Decodable>(table: String, type: T.Type, query: String = "") async throws -> [T] {
        let urlStr = "\(baseURL)/rest/v1/\(table)?\(query)&select=*"
        guard let url = URL(string: urlStr) else { throw SyncError.networkError }
        let request = authorizedRequest(url: url, method: "GET")

        var (data, response) = try await session.data(for: request)
        // Dec 27: an expired token (about once an hour) made the first Gym Duo load fail until something
        // else refreshed it. Refresh once and try again, like the other calls here do.
        if let http = response as? HTTPURLResponse, http.statusCode == 401 {
            await refreshAccessToken()
            guard isSignedIn else { throw SyncError.auth("Session expired") }
            (data, response) = try await session.data(for: authorizedRequest(url: url, method: "GET"))
        }
        guard let http = response as? HTTPURLResponse else { throw SyncError.networkError }
        guard http.statusCode < 400 else {
            throw SyncError.server(table: table, status: http.statusCode, code: SyncError.code(in: data))
        }

        return try decoder.decode([T].self, from: data)
    }

    /// Backlog GG (Dec 26): calls a database function (POST /rest/v1/rpc/<name>) that returns true or false.
    /// Used to tell a group-challenge invite from a Gym Duo crew invite before joining.
    func rpcBool(_ name: String, params: [String: String]) async throws -> Bool {
        guard let url = URL(string: "\(baseURL)/rest/v1/rpc/\(name)") else { throw SyncError.networkError }
        var request = authorizedRequest(url: url, method: "POST")
        request.httpBody = try JSONSerialization.data(withJSONObject: params)
        var (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, http.statusCode == 401 {
            await refreshAccessToken()
            guard isSignedIn else { throw SyncError.auth("Session expired") }
            var retry = authorizedRequest(url: url, method: "POST")
            retry.httpBody = request.httpBody
            (data, response) = try await session.data(for: retry)
        }
        guard let http = response as? HTTPURLResponse else { throw SyncError.networkError }
        guard http.statusCode < 400 else {
            throw SyncError.server(table: "rpc/\(name)", status: http.statusCode, code: SyncError.code(in: data))
        }
        let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return text == "true"
    }

    /// Untyped paged GET used by CloudRestore. Returns raw JSON objects.
    /// Retries once after a token refresh on 401.
    func fetchRaw(table: String, query: String = "") async throws -> [[String: Any]] {
        let urlStr = "\(baseURL)/rest/v1/\(table)?\(query)&select=*"
        guard let url = URL(string: urlStr) else { throw SyncError.networkError }

        var (data, response) = try await session.data(for: authorizedRequest(url: url, method: "GET"))
        if let http = response as? HTTPURLResponse, http.statusCode == 401 {
            await refreshAccessToken()
            guard isSignedIn else { throw SyncError.auth("Session expired") }
            (data, response) = try await session.data(for: authorizedRequest(url: url, method: "GET"))
        }
        guard let http = response as? HTTPURLResponse else { throw SyncError.networkError }
        guard http.statusCode < 400 else {
            throw SyncError.server(table: table, status: http.statusCode, code: SyncError.code(in: data))
        }
        return (try JSONSerialization.jsonObject(with: data) as? [[String: Any]]) ?? []
    }

    private func authorizedRequest(url: URL, method: String) -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        if let token = accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    // MARK: - Sync State

    func markSynced() {
        let now = Date()
        lastSyncDate = now
        UserDefaults.standard.set(now, forKey: "supabase_last_sync")
    }

    // MARK: - Errors

    nonisolated enum SyncError: LocalizedError {
        case auth(String)
        case networkError
        case upload(String)
        case download(String)
        /// Dec 26 (Emin: "internet olsa da yalandan yoxdur deyir"): the server answered, with this
        /// HTTP status and PostgREST/Postgres code, so the phone is online and the screen must say the real cause.
        case server(table: String, status: Int, code: String?)

        var errorDescription: String? {
            switch self {
            case .auth(let msg): return msg
            case .networkError: return Tr.t("Network error — check your connection")
            case .upload(let msg): return msg
            case .download(let msg): return msg
            case .server: return ServerProblem.text(for: self)
            }
        }

        /// Reads the "code" field of a PostgREST error body (e.g. PGRST205 table missing, 42501 refused).
        static func code(in data: Data) -> String? {
            guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
            return obj["code"] as? String
        }
    }
}

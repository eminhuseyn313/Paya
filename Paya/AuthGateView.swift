import SwiftUI
import AuthenticationServices
import CryptoKit

// MARK: - Auth Gate View
//
// Full-screen sign-in / sign-up screen shown before the user can access
// the app. This is the first thing a new user sees after install.
//
// Apple Review Guideline 4.8: Sign In with Apple is required whenever
// an app offers any form of account creation or third-party auth.

struct AuthGateView: View {

    private var client = SupabaseClient.shared
    @State private var email = ""
    @State private var password = ""
    @State private var isSignUp = false
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var showCheckEmail = false
    @State private var showResetSent = false
    @State private var currentNonce: String?

    var body: some View {
        ZStack {
            // Background
            Pulse.canvasFallback.ignoresSafeArea()
            Circle()
                .fill(Pulse.hydration.opacity(0.06))
                .frame(width: 400, height: 400)
                .blur(radius: 100)
                .offset(y: -200)
                .ignoresSafeArea()

            if showResetSent {
                resetSentView
            } else if showCheckEmail {
                checkEmailView
            } else {
                formView
            }
        }
        .onChange(of: client.isSignedIn) { _, signedIn in
            // Deep link callback completed — view will disappear
            // as ContentView re-evaluates its body.
        }
    }

    // MARK: - Form View

    private var formView: some View {
        ScrollView {
            VStack(spacing: 22) {
                Spacer()
                    .frame(height: 8)

                // Logo + tagline
                VStack(spacing: 12) {
                    PayaMark(size: 76)

                    Text("Paya")
                        .font(.pulse(size: 42, weight: .black, design: .rounded))
                        .foregroundColor(Pulse.ink)

                    Text("Fitness, done right.")
                        .font(.pulse(size: 17, weight: .medium))
                        .foregroundColor(Pulse.textSecondary)
                }

                // MARK: Sign In with Apple (§ 4.8)
                AppleSignInButton { request in
                    let nonce = randomNonceString()
                    currentNonce = nonce
                    request.requestedScopes = [.email, .fullName]
                    request.nonce = sha256(nonce)
                } onCompletion: { result in
                    handleAppleSignIn(result)
                }
                .padding(.horizontal, 32)
                .disabled(isLoading)

                // Surface Apple sign-in problems right under the button — the
                // generic error banner sits below the fold and looked like
                // "nothing happened".
                if let error = errorMessage {
                    Text(error)
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.criticalText)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 40)
                }

                // Divider
                HStack(spacing: 12) {
                    Rectangle()
                        .fill(Pulse.ink.opacity(0.12))
                        .frame(height: 1)
                    Text("or")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                    Rectangle()
                        .fill(Pulse.ink.opacity(0.12))
                        .frame(height: 1)
                }
                .padding(.horizontal, 40)

                // Form fields
                VStack(spacing: 14) {
                    TextField("Email", text: $email)
                        .keyboardType(.emailAddress)
                        .textContentType(.emailAddress)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .padding(16)
                        .background(Pulse.ink.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .foregroundColor(Pulse.ink)

                    SecureField("Password", text: $password)
                        .textContentType(isSignUp ? .newPassword : .password)
                        .padding(16)
                        .background(Pulse.ink.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .foregroundColor(Pulse.ink)

                    if isSignUp {
                        Text("Minimum 6 characters")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textSecondary)
                    }
                }
                .padding(.horizontal, 32)

                // Error
                if let error = errorMessage {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(Pulse.warning)
                            .font(.pulse(.caption))
                        Text(error)
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.warning)
                            .multilineTextAlignment(.leading)
                    }
                    .padding(.horizontal, 32)
                }

                // Submit button
                Button {
                    Task { await submit() }
                } label: {
                    HStack(spacing: 8) {
                        if isLoading {
                            ProgressView()
                                .tint(Pulse.ink)
                        }
                        Text(isSignUp ? Tr.t("Create Account") : Tr.t("Sign In"))
                            .font(.pulse(size: 17, weight: .bold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(16)
                    .background(canSubmit ? Pulse.hydration : Pulse.hydration.opacity(0.3))
                    .foregroundColor(Pulse.onFill)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .disabled(!canSubmit || isLoading)
                .padding(.horizontal, 32)

                // Toggle sign in / sign up
                Button {
                    withAnimation { isSignUp.toggle() }
                    errorMessage = nil
                } label: {
                    Text(LocalizedStringKey(isSignUp
                         ? Tr.t("Already have an account? **Sign In**")
                         : Tr.t("Don't have an account? **Sign Up**")))
                        .font(.pulse(.bodySm))
                        .foregroundColor(Pulse.textSecondary)
                }

                // Forgot password
                if !isSignUp {
                    Button {
                        Task { await sendPasswordReset() }
                    } label: {
                        Text("Forgot password?")
                            .font(.pulse(.bodySm))
                            .foregroundColor(Pulse.hydrationText)
                    }
                    .disabled(email.isEmpty || isLoading)
                }

                // Guest mode — local-only, no cloud sync
                Button {
                    client.enterGuestMode()
                } label: {
                    Text("Try it without an account")
                        .font(.pulse(size: 16, weight: .semibold, design: .rounded))
                        .foregroundColor(Pulse.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(
                            RoundedRectangle(cornerRadius: 14)
                                .stroke(Pulse.ink.opacity(0.28), lineWidth: 1.2)
                        )
                }
                .padding(.top, 4)
                .padding(.horizontal, 32)
                .accessibilityHint("Starts Paya with data kept on this device only")

                Text("Your data stays on this device. You can create an account later.")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)

                Spacer()

                // Legal links
                HStack(spacing: 16) {
                    Link("Privacy Policy", destination: URL(string: "https://eminhuseyn313.github.io/Paya/privacy.html")!)
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                        .frame(minHeight: 44)
                    Text("·")
                        .foregroundColor(Pulse.textTertiary)
                    Link("Terms of Service", destination: URL(string: "https://eminhuseyn313.github.io/Paya/terms.html")!)
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                        .frame(minHeight: 44)
                }
                .padding(.bottom, 20)
            }
        }
        .scrollDismissesKeyboard(.interactively)
    }

    // MARK: - Check Email View

    private var checkEmailView: some View {
        VStack(spacing: 28) {
            Spacer()

            VStack(spacing: 16) {
                ZStack {
                    Circle()
                        .fill(Pulse.positive.opacity(0.15))
                        .frame(width: 80, height: 80)
                    Image(systemName: "envelope.badge.fill")
                        .font(.pulse(size: 34))
                        .foregroundColor(Pulse.positive)
                }

                Text("Check Your Email")
                    .font(.title.weight(.bold))
                    .foregroundColor(Pulse.ink)

                Text("We sent a confirmation link to\n**\(email)**\n\nTap the link to finish signing up,\nthen come back here.")
                    .font(.pulse(.bodySm))
                    .foregroundColor(Pulse.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
            }

            // Resend
            VStack(spacing: 12) {
                Text("Didn't get it? Check your spam folder.")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)

                Button {
                    Task {
                        isLoading = true
                        defer { isLoading = false }
                        do {
                            try await client.signUp(email: email, password: password)
                        } catch {
                            errorMessage = error.localizedDescription
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        if isLoading {
                            ProgressView()
                                .tint(Pulse.hydration)
                        }
                        Text("Resend Email")
                            .font(.pulse(size: 15, weight: .semibold))
                    }
                    .foregroundColor(Pulse.hydrationText)
                }
                .disabled(isLoading)
            }

            if let error = errorMessage {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(Pulse.warning)
                    Text(error)
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.warning)
                }
                .padding(.horizontal, 32)
            }

            // Sign in fallback
            VStack(spacing: 8) {
                Text("Already confirmed?")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)
                Button {
                    showCheckEmail = false
                    isSignUp = false
                } label: {
                    Text("Sign in instead")
                        .font(.pulse(size: 15, weight: .semibold))
                        .foregroundColor(Pulse.hydrationText)
                }
            }
            .padding(.top, 8)

            Spacer()
        }
    }

    // MARK: - Password Reset Sent View

    private var resetSentView: some View {
        VStack(spacing: 28) {
            Spacer()

            VStack(spacing: 16) {
                ZStack {
                    Circle()
                        .fill(Pulse.hydration.opacity(0.15))
                        .frame(width: 80, height: 80)
                    Image(systemName: "key.fill")
                        .font(.pulse(size: 34))
                        .foregroundColor(Pulse.hydration)
                }

                Text("Reset Link Sent")
                    .font(.title.weight(.bold))
                    .foregroundColor(Pulse.ink)

                Text("We sent a password reset link to\n**\(email)**\n\nTap the link to set a new password,\nthen come back and sign in.")
                    .font(.pulse(.bodySm))
                    .foregroundColor(Pulse.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
            }

            VStack(spacing: 12) {
                Text("Didn't get it? Check your spam folder.")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)

                Button {
                    Task { await sendPasswordReset() }
                } label: {
                    HStack(spacing: 6) {
                        if isLoading {
                            ProgressView()
                                .tint(Pulse.hydration)
                        }
                        Text("Resend Link")
                            .font(.pulse(size: 15, weight: .semibold))
                    }
                    .foregroundColor(Pulse.hydrationText)
                }
                .disabled(isLoading)
            }

            if let error = errorMessage {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(Pulse.warning)
                    Text(error)
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.warning)
                }
                .padding(.horizontal, 32)
            }

            VStack(spacing: 8) {
                Text("Remember your password?")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)
                Button {
                    showResetSent = false
                    errorMessage = nil
                } label: {
                    Text("Back to sign in")
                        .font(.pulse(size: 15, weight: .semibold))
                        .foregroundColor(Pulse.hydrationText)
                }
            }
            .padding(.top, 8)

            Spacer()
        }
    }

    // MARK: - Logic

    private var canSubmit: Bool {
        !email.isEmpty && password.count >= 8
    }

    private func submit() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            if isSignUp {
                let immediateSignIn = try await client.signUp(email: email, password: password)
                if !immediateSignIn {
                    withAnimation { showCheckEmail = true }
                }
                // If immediateSignIn == true, client.isSignedIn flips and
                // ContentView will navigate away from this view automatically.
            } else {
                try await client.signIn(email: email, password: password)
                // client.isSignedIn flips → ContentView navigates away.
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func sendPasswordReset() async {
        guard !email.isEmpty else {
            errorMessage = Tr.t("Enter your email address first")
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            try await client.resetPassword(email: email)
            withAnimation { showResetSent = true }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Sign In with Apple

    private func handleAppleSignIn(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .success(let authorization):
            guard let appleIDCredential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let identityTokenData = appleIDCredential.identityToken,
                  let idToken = String(data: identityTokenData, encoding: .utf8),
                  let nonce = currentNonce else {
                errorMessage = Tr.t("Could not process Apple credentials")
                return
            }

            isLoading = true
            errorMessage = nil

            Task {
                do {
                    try await client.signInWithApple(
                        idToken: idToken,
                        nonce: nonce,
                        fullName: appleIDCredential.fullName
                    )
                    if let codeData = appleIDCredential.authorizationCode,
                       let code = String(data: codeData, encoding: .utf8) {
                        await client.linkAppleAccount(authorizationCode: code)
                    }
                } catch {
                    errorMessage = error.localizedDescription
                }
                isLoading = false
            }

        case .failure(let error):
            // ASAuthorizationError.canceled means user dismissed the
            // sheet — don't show an error for that.
            if (error as? ASAuthorizationError)?.code == .canceled { return }
            errorMessage = error.localizedDescription
        }
    }

    /// Generate a random nonce string for Apple Sign In security.
    /// The nonce binds the Apple identity token to this specific
    /// sign-in attempt, preventing replay attacks.
    private func randomNonceString(length: Int = 32) -> String {
        let charset = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var result = ""
        var remainingLength = length
        while remainingLength > 0 {
            var randoms = [UInt8](repeating: 0, count: 16)
            _ = SecRandomCopyBytes(kSecRandomDefault, randoms.count, &randoms)
            for random in randoms {
                guard remainingLength > 0 else { break }
                if random < charset.count {
                    result.append(charset[Int(random)])
                    remainingLength -= 1
                }
            }
        }
        return result
    }

    /// SHA256 hash of the nonce, sent to Apple in the sign-in request.
    /// Apple returns the original nonce inside the identity token's claims,
    /// allowing Supabase to verify the token wasn't replayed.
    private func sha256(_ input: String) -> String {
        let data = Data(input.utf8)
        let hash = SHA256.hash(data: data)
        return hash.map { String(format: "%02x", $0) }.joined()
    }
}

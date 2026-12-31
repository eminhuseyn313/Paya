import SwiftUI
import AuthenticationServices

/// A plain SwiftUI button that starts Sign In with Apple.
/// Apple's own `SignInWithAppleButton` is a UIKit control; inside a ScrollView the
/// scroll view delays touches and a normal tap is swallowed (only a long press worked).
/// A SwiftUI Button taps instantly and follows Apple's button guidelines
/// (white style, Apple logo, "Continue with Apple").
struct AppleSignInButton: View {
    let onRequest: (ASAuthorizationAppleIDRequest) -> Void
    let onCompletion: (Result<ASAuthorization, Error>) -> Void

    @State private var coordinator: AppleSignInCoordinator?

    var body: some View {
        Button {
            let provider = ASAuthorizationAppleIDProvider()
            let request = provider.createRequest()
            onRequest(request)
            let c = AppleSignInCoordinator { result in
                onCompletion(result)
                coordinator = nil
            }
            coordinator = c
            let controller = ASAuthorizationController(authorizationRequests: [request])
            controller.delegate = c
            controller.presentationContextProvider = c
            controller.performRequests()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "applelogo")
                    .font(.system(size: 19, weight: .medium))
                Text(verbatim: Tr.t("Continue with Apple"))   // QA Dec 31: was English-only
                    .font(.system(size: 19, weight: .semibold))
            }
            .foregroundColor(.black)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            // QA Dec 31: Apple asks for an outline on a white button over a light background
            // (light mode canvas is F4F5F8, so the button had no visible edge).
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.black.opacity(0.18), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Tr.t("Continue with Apple"))
    }
}

final class AppleSignInCoordinator: NSObject, ASAuthorizationControllerDelegate,
                                    ASAuthorizationControllerPresentationContextProviding {
    private let completion: (Result<ASAuthorization, Error>) -> Void
    init(completion: @escaping (Result<ASAuthorization, Error>) -> Void) { self.completion = completion }

    func authorizationController(controller: ASAuthorizationController,
                                 didCompleteWithAuthorization authorization: ASAuthorization) {
        completion(.success(authorization))
    }
    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        completion(.failure(error))
    }
    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        guard let windowScene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first else {
            fatalError("Sign in presentation requires an active window scene.")  // preflight-ok: system button always has a window scene
        }
        return windowScene.windows.first { $0.isKeyWindow } ?? ASPresentationAnchor(windowScene: windowScene)
    }
}

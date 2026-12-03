//
//  AppleSignInRevoker.swift
//  MovieCollection
//
//  Purpose: Stops Movie Library's Sign in with Apple access when someone
//  deletes their friends account (App Store guideline 5.1.1(v)). It asks the
//  person to confirm with Apple, which gives a fresh one-time code, and
//  sends that code to the revoke-apple-signin function (in /supabase), which
//  holds the Sign in with Apple key and does the revoking.
//  Used in: SocialViewModel.deleteAccount().
//

import AuthenticationServices
import UIKit

protocol AppleSignInRevoking {
    /// Confirms with Apple and revokes the app's access.
    /// - Parameter expectedUserID: The Apple user who signed in to Friends.
    /// - Throws: `AppleRevokeError.canceled` if the person closes the Apple sheet.
    func revoke(expectedUserID: String) async throws
}

enum AppleRevokeError: LocalizedError, Equatable {
    case canceled
    case differentAppleAccount
    case server(String)

    var errorDescription: String? {
        switch self {
        case .canceled: "Deleting was canceled."
        case .differentAppleAccount: "That's a different Apple Account from the one you used for Friends."
        case .server(let message): message
        }
    }
}

final class AppleSignInRevoker: NSObject, AppleSignInRevoking {
    private let endpoint: URL
    private var continuation: CheckedContinuation<ASAuthorizationAppleIDCredential, any Error>?

    /// - Parameter endpoint: The deployed revoke-apple-signin function.
    init(endpoint: URL) {
        self.endpoint = endpoint
    }

    func revoke(expectedUserID: String) async throws {
        let credential = try await confirmWithApple()
        guard credential.user == expectedUserID else { throw AppleRevokeError.differentAppleAccount }
        guard let codeData = credential.authorizationCode, let code = String(data: codeData, encoding: .utf8) else {
            throw AppleRevokeError.server("Apple didn't return a code to revoke.")
        }

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(["authorizationCode": code])
        let (_, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw AppleRevokeError.server("Couldn't reach the server that removes Sign in with Apple.")
        }
    }

    /// Shows the Sign in with Apple sheet and waits for the person to confirm.
    private func confirmWithApple() async throws -> ASAuthorizationAppleIDCredential {
        let request = ASAuthorizationAppleIDProvider().createRequest()
        // No name or email needed, just a fresh code.
        request.requestedScopes = []
        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        controller.presentationContextProvider = self
        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            controller.performRequests()
        }
    }
}

extension AppleSignInRevoker: ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        if let credential = authorization.credential as? ASAuthorizationAppleIDCredential {
            continuation?.resume(returning: credential)
        } else {
            continuation?.resume(throwing: AppleRevokeError.server("Apple returned an unexpected sign-in."))
        }
        continuation = nil
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: any Error) {
        let canceled = (error as? ASAuthorizationError)?.code == .canceled
        continuation?.resume(throwing: canceled ? AppleRevokeError.canceled : error)
        continuation = nil
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let windows = scenes.flatMap(\.windows)
        if let window = windows.first(where: \.isKeyWindow) ?? windows.first { return window }
        // Deleting starts from a button on screen, so there's always a scene.
        guard let scene = scenes.first else { preconditionFailure("Sign in with Apple needs a window scene.") }
        return UIWindow(windowScene: scene)
    }
}

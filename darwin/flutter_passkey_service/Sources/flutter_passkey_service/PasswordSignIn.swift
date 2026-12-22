import AuthenticationServices
import Foundation

/// One request in a combined sign-in: the saved-password request or an assertion request.
enum SignInRequestKind: Equatable {
    case password
    case assertion(AuthenticatorKind)
}

/// The parts of a passkey request that decide which assertion kinds are built.
struct SignInPasskeyInputs: Equatable {
    var hints: [String]
    var allowTransports: [String]
}

/// Which requests a sign-in builds: password first, then the same assertion kinds `authenticate`
/// builds. Returns nil when neither passkey nor password was asked for.
func signInRequestKinds(passkey: SignInPasskeyInputs?, password: Bool) -> [SignInRequestKind]? {
    var kinds: [SignInRequestKind] = []
    if password { kinds.append(.password) }
    if let passkey = passkey {
        kinds += assertionKinds(hints: passkey.hints, allowTransports: passkey.allowTransports).map { .assertion($0) }
    }
    return kinds.isEmpty ? nil : kinds
}

func passwordCredentialData(user: String, password: String) -> PasswordCredentialData {
    PasswordCredentialData(username: user, password: password)
}

func passwordCredentialData(_ credential: ASPasswordCredential) -> PasswordCredentialData {
    passwordCredentialData(user: credential.user, password: credential.password)
}

/// `savePassword` needs `ASCredentialDataManager.save(password:)`: iOS 26.2+ only, never macOS.
func savePasswordSupported(os: OperatingSystemVersion, isMacOS: Bool) -> Bool {
    if isMacOS { return false }
    return os.majorVersion > 26 || (os.majorVersion == 26 && os.minorVersion >= 2)
}

/// Handles one combined sign-in: completes with a passkey assertion or a saved password.
@available(iOS 16.0, macOS 13.0, *)
class SignInController: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    private let window: ASPresentationAnchor
    private let preferImmediatelyAvailableCredentials: Bool
    private var completion: ((Result<SignInResponse, Error>) -> Void)?
    private var authorizationController: ASAuthorizationController? = nil

    init(window: ASPresentationAnchor,
         preferImmediatelyAvailableCredentials: Bool,
         completion: @escaping (Result<SignInResponse, Error>) -> Void) {
        self.window = window
        self.preferImmediatelyAvailableCredentials = preferImmediatelyAvailableCredentials
        self.completion = completion
    }

    func run(requests: [ASAuthorizationRequest]) {
        authorizationController = ASAuthorizationController(authorizationRequests: requests)
        authorizationController?.delegate = self
        authorizationController?.presentationContextProvider = self
        if preferImmediatelyAvailableCredentials {
            authorizationController?.performRequests(options: .preferImmediatelyAvailableCredentials)
        } else {
            authorizationController?.performRequests()
        }
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        switch authorization.credential {
        case let r as ASAuthorizationPublicKeyCredentialAssertion:
            completion?(.success(SignInResponse(passkey: AuthenticateController.assertionResponse(from: r))))
        case let p as ASPasswordCredential:
            completion?(.success(SignInResponse(password: passwordCredentialData(p))))
        default:
            // Never include credential contents in the error.
            completion?(.failure(pigeonError(PasskeyException(
                errorType: .unexpectedAuthorizationResponse,
                message: "Unexpected authorization response type",
                details: "Expected a passkey assertion or a password credential"
            ))))
        }
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        completion?(.failure(pigeonError(convertAuthorizationError(
            error,
            preferImmediatelyAvailableCredentials: preferImmediatelyAvailableCredentials
        ))))
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        #if os(macOS)
        self.window.makeKeyAndOrderFront(nil)
        #endif
        return self.window
    }
}

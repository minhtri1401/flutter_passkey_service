import Foundation
import AuthenticationServices
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

@available(iOS 16.0, macOS 13.0, *)
class PasskeyHostApiImpl: NSObject, PasskeyHostApi {
    private var passkeyService: PasskeyAuthService?

    override init() {
        super.init()
    }

    /// Returns the key window to anchor the system passkey sheet to, or nil if none is key.
    private func findPresentationAnchor() -> ASPresentationAnchor? {
        #if os(iOS)
        return UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }
        #elseif os(macOS)
        return NSApplication.shared.windows.first { $0.isKeyWindow }
        #endif
    }

    private func getOrCreatePasskeyService() -> PasskeyAuthService? {
        if passkeyService == nil {
            guard let window = findPresentationAnchor() else {
                return nil
            }
            passkeyService = PasskeyAuthServiceImpl(window: window)
        }
        return passkeyService
    }

    private func noWindowError() -> PigeonError {
        #if os(iOS)
        let platform = "iOS"
        #else
        let platform = "macOS"
        #endif
        let error = PasskeyException(
            errorType: .systemError,
            message: "Unable to initialize passkey service",
            details: "No key window found for presentation on \(platform)"
        )
        return pigeonError(error)
    }

    func register(options: RegisterGenerateOptionData, completion: @escaping (Result<CreatePasskeyResponseData, Error>) -> Void) {
        guard let service = getOrCreatePasskeyService() else {
            completion(.failure(noWindowError()))
            return
        }
        service.register(option: options, completion: completion)
    }

    func authenticate(request: AuthGenerateOptionResponseData, completion: @escaping (Result<GetPasskeyAuthenticationResponseData, Error>) -> Void) {
        guard let service = getOrCreatePasskeyService() else {
            completion(.failure(noWindowError()))
            return
        }
        service.authenticate(request: request, completion: completion)
    }

    func getClientCapabilities() throws -> ClientCapabilities {
        #if os(macOS)
        let isMacOS = true
        #else
        let isMacOS = false
        #endif
        #if targetEnvironment(simulator)
        let isSimulator = true
        #else
        let isSimulator = false
        #endif
        return ClientCapabilitiesBuilder.build(
            os: ProcessInfo.processInfo.operatingSystemVersion,
            isMacOS: isMacOS,
            isSimulator: isSimulator
        )
    }

    func registerConditionally(options: RegisterGenerateOptionData, completion: @escaping (Result<CreatePasskeyResponseData, Error>) -> Void) {
        // Check availability first so unsupported OS versions never touch the window or show UI.
        guard #available(iOS 18.0, macOS 15.0, *) else {
            completion(.failure(notSupportedError()))
            return
        }
        guard let service = getOrCreatePasskeyService() else {
            completion(.failure(noWindowError()))
            return
        }
        service.registerConditionally(option: options, completion: completion)
    }

    func signalUnknownCredential(rpId: String, credentialId: String, completion: @escaping (Result<Void, Error>) -> Void) {
        CredentialSignaler.signalUnknownCredential(rpId: rpId, credentialId: credentialId, completion: completion)
    }

    func signalAllAcceptedCredentials(rpId: String, userId: String, allAcceptedCredentialIds: [String], completion: @escaping (Result<Void, Error>) -> Void) {
        CredentialSignaler.signalAllAcceptedCredentials(rpId: rpId, userId: userId, allAcceptedCredentialIds: allAcceptedCredentialIds, completion: completion)
    }

    func signalCurrentUserDetails(rpId: String, userId: String, name: String, displayName: String, completion: @escaping (Result<Void, Error>) -> Void) {
        CredentialSignaler.signalCurrentUserDetails(rpId: rpId, userId: userId, name: name, displayName: displayName, completion: completion)
    }

    func signIn(passkey: AuthGenerateOptionResponseData?, password: Bool, completion: @escaping (Result<SignInResponse, Error>) -> Void) {
        guard let service = getOrCreatePasskeyService() else {
            completion(.failure(noWindowError()))
            return
        }
        service.signIn(passkey: passkey, password: password, completion: completion)
    }

    func savePassword(request: SavePasswordRequest, completion: @escaping (Result<Void, Error>) -> Void) {
        #if os(macOS)
        let isMacOS = true
        #else
        let isMacOS = false
        #endif
        // Check availability first so unsupported OS versions never touch the window or take a slot.
        guard savePasswordSupported(os: ProcessInfo.processInfo.operatingSystemVersion, isMacOS: isMacOS) else {
            completion(.failure(pigeonError(PasskeyException(
                errorType: .platformNotSupported,
                message: "Saving a password requires iOS 26.2",
                details: "savePassword is not available on this OS version"
            ))))
            return
        }
        guard let service = getOrCreatePasskeyService() else {
            completion(.failure(noWindowError()))
            return
        }
        service.savePassword(request: request, completion: completion)
    }

    private func notSupportedError() -> PigeonError {
        pigeonError(PasskeyException(
            errorType: .platformNotSupported,
            message: "Conditional registration requires iOS 18 / macOS 15",
            details: "registerConditionally is not available on this OS version"
        ))
    }
}

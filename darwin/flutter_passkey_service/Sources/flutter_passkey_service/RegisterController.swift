import AuthenticationServices
import CryptoKit
import LocalAuthentication
import Foundation

@available(iOS 16.0, macOS 13.0, *)
class RegisterController: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    public var completion: ((Result<CreatePasskeyResponseData, Error>) -> Void)?
    private let window: ASPresentationAnchor
    private let username: String
    private let isConditional: Bool
    private var authorizationController: ASAuthorizationController? = nil
    
    init(window: ASPresentationAnchor, username: String, isConditional: Bool = false, completion: @escaping ((Result<CreatePasskeyResponseData, Error>) -> Void)) {
        self.isConditional = isConditional
        self.completion = completion
        self.window = window
        self.username = username
    }
    
    func run(requests: [ASAuthorizationRequest]) {
        authorizationController = ASAuthorizationController(authorizationRequests: requests)
        authorizationController?.delegate = self
        authorizationController?.presentationContextProvider = self
        authorizationController?.performRequests()
    }
    
    /// Cancels the running request; the delegate then reports the cancellation exactly once.
    func cancel() {
        authorizationController?.cancel()
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        switch authorization.credential {
        case let r as ASAuthorizationPublicKeyCredentialRegistration:
            var prfOutput: PrfExtensionOutput? = nil
            if #available(iOS 18.0, macOS 15.0, *),
               let platformReg = r as? ASAuthorizationPlatformPublicKeyCredentialRegistration,
               let prfResult = platformReg.prf {
                var results: [String?: String?]? = nil
                if let first = prfResult.first {
                    results = ["first": first.withUnsafeBytes { Data($0) }.toBase64URL()]
                    if let second = prfResult.second {
                        results?["second"] = second.withUnsafeBytes { Data($0) }.toBase64URL()
                    }
                }
                prfOutput = PrfExtensionOutput(enabled: prfResult.isSupported, results: results)
            }

            var largeBlobOutput: LargeBlobExtensionRegistrationOutput? = nil
            if #available(iOS 17.0, macOS 14.0, *),
               let platformReg = r as? ASAuthorizationPlatformPublicKeyCredentialRegistration,
               let largeBlobResult = platformReg.largeBlob {
                largeBlobOutput = LargeBlobExtensionRegistrationOutput(supported: largeBlobResult.isSupported)
            }

            // Security-key results: cross-platform, transports from the authenticator when the OS
            // reports them (iOS 17.5 / macOS 14.5). The COSE algorithm is not exposed.
            let isSecurityKey = r is ASAuthorizationSecurityKeyPublicKeyCredentialRegistration
            var responseTransports: [String?]? = ["internal", "hybrid"]
            var responseAlgorithm: Int64? = -7
            if isSecurityKey {
                responseTransports = nil
                responseAlgorithm = nil
                if #available(iOS 17.5, macOS 14.5, *),
                   let skReg = r as? ASAuthorizationSecurityKeyPublicKeyCredentialRegistration {
                    responseTransports = transportStrings(from: skReg.transports)
                }
            }

            let response = CreatePasskeyResponseData(
                rawId: r.credentialID.toBase64URL(),
                authenticatorAttachment: isSecurityKey ? "cross-platform" : "platform",
                type: "public-key",
                id: r.credentialID.toBase64URL(),
                response: CreatePasskeyResponse(
                    clientDataJSON: r.rawClientDataJSON.toBase64URL(),
                    attestationObject: r.rawAttestationObject?.toBase64URL() ?? "",
                    // Apple passkeys are synced via iCloud Keychain, so they are reachable both
                    // locally and through the hybrid (cross-device) transport.
                    transports: responseTransports,
                    authenticatorData: nil,   // not exposed separately by AuthenticationServices
                    publicKeyAlgorithm: responseAlgorithm,   // platform: Apple authenticators only produce ES256
                    publicKey: nil            // not exposed separately by AuthenticationServices
                ),
                clientExtensionResults: CreatePasskeyExtension(
                    credProps: nil,
                    prf: prfOutput,
                    largeBlob: largeBlobOutput
                ),
                username: username
            )
            completion?(.success(response))
            break
        default:
            let error = PasskeyException(
                errorType: .unexpectedAuthorizationResponse,
                message: "Unexpected authorization response type",
                details: "Expected ASAuthorizationPublicKeyCredentialRegistration"
            )
            completion?(.failure(pigeonError(error)))
            break
        }
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        let passkeyError = isConditional
            ? convertConditionalCreateError(error)
            : convertAuthorizationError(error, preferImmediatelyAvailableCredentials: false)
        completion?(.failure(pigeonError(passkeyError)))
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        #if os(macOS)
        self.window.makeKeyAndOrderFront(nil)
        #endif
        return self.window
    }
}

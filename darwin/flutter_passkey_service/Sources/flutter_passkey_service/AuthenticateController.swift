import AuthenticationServices
import CryptoKit
import LocalAuthentication
import Foundation
#if os(iOS)
import Flutter
#elseif os(macOS)
import FlutterMacOS
#endif

@available(iOS 16.0, macOS 13.0, *)
class AuthenticateController: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    public var completion: ((Result<GetPasskeyAuthenticationResponseData, Error>) -> Void)?
    private let window: ASPresentationAnchor
    private let preferImmediatelyAvailableCredentials: Bool
    private var authorizationController: ASAuthorizationController? = nil

    init(window: ASPresentationAnchor,
         preferImmediatelyAvailableCredentials: Bool,
         completion: @escaping ((Result<GetPasskeyAuthenticationResponseData, Error>) -> Void)) {
        self.completion = completion
        self.window = window
        self.preferImmediatelyAvailableCredentials = preferImmediatelyAvailableCredentials
    }

    func run(requests: [ASAuthorizationRequest]) {
        authorizationController = ASAuthorizationController(authorizationRequests: requests)
        authorizationController?.delegate = self
        authorizationController?.presentationContextProvider = self

        if preferImmediatelyAvailableCredentials {
            // Only local passkeys; with none available the system reports .canceled without UI.
            authorizationController?.performRequests(options: .preferImmediatelyAvailableCredentials)
        } else {
            // Shows the QR / nearby-device option when no local passkey matches.
            authorizationController?.performRequests()
        }
    }
    
    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        switch authorization.credential {
        case let r as ASAuthorizationPublicKeyCredentialAssertion:
            var prfOutput: PrfExtensionOutput? = nil
            if #available(iOS 18.0, macOS 15.0, *) {
                if let platformAssertion = r as? ASAuthorizationPlatformPublicKeyCredentialAssertion, let prfResult = platformAssertion.prf {
                    prfOutput = PrfExtensionOutput(enabled: nil, results: [:])
                    prfOutput?.results?["first"] = prfResult.first.withUnsafeBytes { Data($0) }.toBase64URL()
                    if let second = prfResult.second {
                        prfOutput?.results?["second"] = second.withUnsafeBytes { Data($0) }.toBase64URL()
                    }
                }
            }

            var largeBlobOutput: LargeBlobExtensionAuthOutput? = nil
            if #available(iOS 17.0, macOS 14.0, *) {
                if let platformAssertion = r as? ASAuthorizationPlatformPublicKeyCredentialAssertion,
                   let largeBlobResult = platformAssertion.largeBlob {
                    switch largeBlobResult.result {
                    case .read(data: let data):
                        let blobData: FlutterStandardTypedData? = data.map { FlutterStandardTypedData(bytes: $0) }
                        largeBlobOutput = LargeBlobExtensionAuthOutput(
                            blob: blobData,
                            written: nil
                        )
                    case .write(success: let success):
                        largeBlobOutput = LargeBlobExtensionAuthOutput(
                            blob: nil,
                            written: success
                        )
                    @unknown default:
                        break
                    }
                }
            }

            // appid output: only security-key assertions report it, and only on iOS 17.5 / macOS 14.5+.
            var appidOutput: Bool? = nil
            if #available(iOS 17.5, macOS 14.5, *) {
                if let securityKeyAssertion = r as? ASAuthorizationSecurityKeyPublicKeyCredentialAssertion {
                    appidOutput = securityKeyAssertion.appID
                }
            }

            let response = GetPasskeyAuthenticationResponseData(
                authenticatorAttachment: r is ASAuthorizationSecurityKeyPublicKeyCredentialAssertion ? "cross-platform" : "platform", id: r.credentialID.toBase64URL(),
                rawId: r.credentialID.toBase64URL(),
                response: GetPasskeyAuthenticationResponse(
                    clientDataJSON: r.rawClientDataJSON.toBase64URL(),
                    authenticatorData: r.rawAuthenticatorData.toBase64URL(),
                    signature: r.signature.toBase64URL(),
                    userHandle: r.userID?.toBase64URL()
                ),
                type: "public-key",
                clientExtensionResults: AuthPasskeyExtensionResult(appid: appidOutput, prf: prfOutput, largeBlob: largeBlobOutput),
                username: ""
            )
            completion?(.success(response))
            break
        default:
            let passkeyError = PasskeyException(
                errorType: .unexpectedAuthorizationResponse,
                message: "Unexpected authorization response type",
                details: "Expected ASAuthorizationPublicKeyCredentialAssertion"
            )
            completion?(.failure(pigeonError(passkeyError)))
            break
        }
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        let passkeyError = convertAuthorizationError(
            error,
            preferImmediatelyAvailableCredentials: preferImmediatelyAvailableCredentials
        )
        completion?(.failure(pigeonError(passkeyError)))
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        #if os(macOS)
        self.window.makeKeyAndOrderFront(nil)
        #endif
        return self.window
    }
}


import AuthenticationServices
import Foundation

// MARK: - Pigeon wrapping

/// Wraps a PasskeyException in the PigeonError shape Dart unwraps into PasskeyException.
func pigeonError(_ exception: PasskeyException) -> PigeonError {
    PigeonError(code: "PASSKEY_ERROR", message: exception.message, details: exception)
}

// MARK: - Entry point

/// Maps any error from ASAuthorizationController to a typed PasskeyException.
/// - Parameter preferImmediatelyAvailableCredentials: whether the assertion was performed with
///   that option. It affects the error type (a `.canceled` error with a failure reason becomes
///   `.noCredentialsAvailable`) and the wording of that message.
func convertAuthorizationError(_ error: Error, preferImmediatelyAvailableCredentials: Bool) -> PasskeyException {
    if let asError = error as? ASAuthorizationError {
        return convertASAuthorizationError(asError, preferImmediatelyAvailableCredentials: preferImmediatelyAvailableCredentials)
    }
    return convertNSError(error as NSError)
}

// MARK: - ASAuthorizationError

@available(iOS 13.0, macOS 10.15, *)
func convertASAuthorizationError(_ error: ASAuthorizationError, preferImmediatelyAvailableCredentials: Bool) -> PasskeyException {
    let nsError = error as NSError

    switch error.code {
    case .unknown:
        return PasskeyException(
            errorType: .unknownError,
            message: error.localizedDescription,
            details: "Unknown authorization error"
        )

    case .canceled:
        // With .preferImmediatelyAvailableCredentials and no local passkey, the system reports
        // .canceled without showing UI, so the flag alone cannot distinguish that from a real cancel.
        if isNoCredentialsCancel(nsError, preferImmediatelyAvailableCredentials: preferImmediatelyAvailableCredentials) {
            return PasskeyException(
                errorType: .noCredentialsAvailable,
                message: preferImmediatelyAvailableCredentials
                    ? "No passkey available on this device"
                    : "No credentials available for login",
                details: error.localizedDescription
            )
        }
        return PasskeyException(
            errorType: .userCancelled,
            message: "User cancelled the operation",
            details: error.localizedDescription
        )

    case .invalidResponse:
        return PasskeyException(
            errorType: .invalidResponse,
            message: "Invalid response received",
            details: error.localizedDescription
        )

    case .notHandled:
        return PasskeyException(
            errorType: .notHandled,
            message: "Request not handled",
            details: error.localizedDescription
        )

    case .notInteractive:
        return PasskeyException(
            errorType: .notHandled,
            message: "Request could not be shown to the user",
            details: error.localizedDescription
        )

    case .failed:
        // Apple's message reads "... is not associated with domain ..."; the second needle catches other phrasings.
        if isDomainAssociationFailure(nsError) {
            return PasskeyException(
                errorType: .domainNotAssociated,
                message: "Domain not associated with app",
                details: error.localizedDescription
            )
        }
        return PasskeyException(
            errorType: .failed,
            message: "Operation failed",
            details: error.localizedDescription
        )

    default:
        if #available(iOS 18.0, macOS 15.0, *), error.code == .matchedExcludedCredential {
            return PasskeyException(
                errorType: .excludeCredentialsMatch,
                message: "A passkey for this account already exists on this device",
                details: error.localizedDescription
            )
        }
        return PasskeyException(
            errorType: .unknownError,
            message: error.localizedDescription,
            details: "Unhandled authorization error code \(nsError.code)"
        )
    }
}

/// True when a `.canceled` error means there was no credential to offer. In our tests the system
/// attached a failure reason in that case, and none when the sheet was closed by hand, when
/// `cancel()` was called, or after a failed Face ID. This is observed, not a documented guarantee.
/// The reason is localized in the device language, so its presence is checked, not its text.
/// Without the flag only the English text is matched.
private func isNoCredentialsCancel(_ error: NSError, preferImmediatelyAvailableCredentials: Bool) -> Bool {
    let reason = error.userInfo[NSLocalizedFailureReasonErrorKey] as? String ?? ""
    if preferImmediatelyAvailableCredentials && !reason.isEmpty { return true }
    return errorChainContains(error, "no credentials")
}

/// True when the error chain carries Apple's "not associated with domain" failure text.
private func isDomainAssociationFailure(_ error: NSError) -> Bool {
    errorChainContains(error, "not associated with domain") || errorChainContains(error, "associated domain")
}

/// Case-insensitively searches the error's description, failure reason, debug description and
/// up to four levels of NSUnderlyingErrorKey for `needle`.
private func errorChainContains(_ error: NSError, _ needle: String) -> Bool {
    var current: NSError? = error
    var depth = 0
    while let e = current, depth < 5 {
        let haystacks: [String] = [
            e.localizedDescription,
            e.localizedFailureReason ?? "",
            (e.userInfo[NSDebugDescriptionErrorKey] as? String) ?? ""
        ]
        if haystacks.contains(where: { $0.range(of: needle, options: .caseInsensitive) != nil }) {
            return true
        }
        current = e.userInfo[NSUnderlyingErrorKey] as? NSError
        depth += 1
    }
    return false
}

// MARK: - Conditional create

/// Maps any error from a conditional (background) registration to a PasskeyException.
/// A conditional request that the credential manager declines, or that is cancelled by a modal
/// request, is not a failure; it reports `.conditionalCreateNotPerformed`. Only a domain-association
/// failure and an excluded-credential match keep their specific mapping.
func convertConditionalCreateError(_ error: Error) -> PasskeyException {
    if let asError = error as? ASAuthorizationError {
        let nsError = asError as NSError
        if asError.code == .failed, isDomainAssociationFailure(nsError) {
            return convertASAuthorizationError(asError, preferImmediatelyAvailableCredentials: false)
        }
        if #available(iOS 18.0, macOS 15.0, *), asError.code == .matchedExcludedCredential {
            return convertASAuthorizationError(asError, preferImmediatelyAvailableCredentials: false)
        }
        return notPerformed(asError.localizedDescription)
    }
    return notPerformed(error.localizedDescription)
}

private func notPerformed(_ details: String) -> PasskeyException {
    PasskeyException(
        errorType: .conditionalCreateNotPerformed,
        message: "Conditional registration was not performed",
        details: details
    )
}

// MARK: - Other NSErrors

func convertNSError(_ error: NSError) -> PasskeyException {
    // iOS 16/17 report an excluded-credential match through WebKit's error domain.
    if error.domain == "WKErrorDomain" && error.code == 8 {
        return PasskeyException(
            errorType: .excludeCredentialsMatch,
            message: "A passkey for this account already exists on this device",
            details: error.localizedDescription
        )
    }
    return PasskeyException(
        errorType: .wkErrorDomain,
        message: error.localizedDescription,
        details: "Unhandled error: \(error.domain) \(error.code)"
    )
}

// MARK: - Plugin-internal errors

public enum CustomErrors: Error {
    case decodingChallenge
    case unexpectedAuthorizationResponse
    case unknown
}

func convertCustomError(_ error: CustomErrors) -> PasskeyException {
    switch error {
    case .decodingChallenge:
        return PasskeyException(
            errorType: .decodingChallenge,
            message: "Failed to decode challenge",
            details: "Challenge data could not be decoded"
        )
    case .unexpectedAuthorizationResponse:
        return PasskeyException(
            errorType: .unexpectedAuthorizationResponse,
            message: "Unexpected authorization response",
            details: "Received unexpected response type"
        )
    case .unknown:
        return PasskeyException(
            errorType: .unknownError,
            message: "Unknown custom error",
            details: "An unknown custom error occurred"
        )
    }
}

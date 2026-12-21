import Foundation

/// Computes the `ClientCapabilities` for Apple platforms from the OS version. Pure, so it is
/// unit-tested with synthetic versions. `nil` would mean "unknown"; every field is known here.
enum ClientCapabilitiesBuilder {
    static func build(os: OperatingSystemVersion, isMacOS: Bool, isSimulator: Bool) -> ClientCapabilities {
        func atLeast(_ major: Int, _ minor: Int = 0) -> Bool {
            os.majorVersion > major || (os.majorVersion == major && os.minorVersion >= minor)
        }
        // Floors: (iOS, macOS)
        let largeBlob = isMacOS ? atLeast(14) : atLeast(17)
        let prfAndConditional = isMacOS ? atLeast(15) : atLeast(18)
        let signal = atLeast(26)

        return ClientCapabilities(
            passkeyPlatformAuthenticator: true,
            securityKey: isMacOS ? true : !isSimulator,
            hybridTransport: true,
            conditionalCreate: prfAndConditional,
            conditionalGet: false,
            prf: prfAndConditional,
            largeBlob: largeBlob,
            signalUnknownCredential: signal,
            signalAllAcceptedCredentials: signal,
            signalCurrentUserDetails: signal,
            passwordSignIn: true,
            passwordSave: isMacOS ? false : atLeast(26, 2)
        )
    }
}

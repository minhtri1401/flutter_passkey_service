package com.example.flutter_passkey_service

/** Pure computation of [ClientCapabilities]; `null` means unknown / provider-dependent. */
object PasskeyCapabilities {
    private const val PASSKEY_MIN_SDK = 28

    fun compute(sdkInt: Int): ClientCapabilities {
        val passkeysAvailable = sdkInt >= PASSKEY_MIN_SDK
        return ClientCapabilities(
            passkeyPlatformAuthenticator = passkeysAvailable,
            securityKey = if (passkeysAvailable) null else false,
            hybridTransport = if (passkeysAvailable) null else false,
            conditionalCreate = null,
            conditionalGet = if (passkeysAvailable) false else null,
            prf = null,
            largeBlob = null,
            signalUnknownCredential = null,
            signalAllAcceptedCredentials = null,
            signalCurrentUserDetails = null,
            passwordSignIn = true,
            passwordSave = true,
        )
    }
}

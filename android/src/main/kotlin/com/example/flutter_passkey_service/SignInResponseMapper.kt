package com.example.flutter_passkey_service

/**
 * Pure mapping from plain credential values to the Pigeon [SignInResponse]. Holds no Android
 * types so it is JVM-testable. Never logs or echoes password values.
 */
object SignInResponseMapper {
    fun fromPassword(id: String, password: String): SignInResponse =
        SignInResponse(password = PasswordCredentialData(username = id, password = password))

    fun fromPublicKeyJson(json: String): SignInResponse =
        SignInResponse(passkey = PasskeyJson.parseGetResponse(json))

    /** Error for a credential type that is neither a password nor a public-key credential. */
    fun unexpectedCredential(type: String): PasskeyOperationException =
        PasskeyOperationException(
            errorType = PasskeyErrorType.UNEXPECTED_ERROR,
            message = "Unexpected credential type returned by provider",
            details = type,
        )

    /** At least one of passkey or password must be requested. */
    fun validateOptions(hasPasskey: Boolean, password: Boolean) {
        if (!hasPasskey && !password) {
            throw PasskeyOperationException(
                errorType = PasskeyErrorType.INVALID_PARAMETERS,
                message = "signIn needs a passkey request, a password request or both",
            )
        }
    }
}

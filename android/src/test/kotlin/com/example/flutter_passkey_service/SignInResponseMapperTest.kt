package com.example.flutter_passkey_service

import androidx.credentials.exceptions.CreateCredentialCancellationException
import androidx.credentials.exceptions.CreateCredentialNoCreateOptionException
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertNotNull
import kotlin.test.assertNull

class SignInResponseMapperTest {
    private val handler = PasskeyExceptionHandler()

    @Test
    fun fromPassword_setsPasswordAndNoPasskey() {
        val r = SignInResponseMapper.fromPassword("user@example.com", "pw")
        assertEquals(PasswordCredentialData("user@example.com", "pw"), r.password)
        assertNull(r.passkey)
    }

    @Test
    fun fromPublicKeyJson_setsPasskeyAndNoPassword() {
        val json = """
            {"id":"Y3JlZA","rawId":"Y3JlZA","type":"public-key","authenticatorAttachment":"platform",
             "response":{"clientDataJSON":"Y2xpZW50","authenticatorData":"YXV0aA","signature":"c2ln","userHandle":"dXNlcjEyMw"}}
        """.trimIndent()
        val r = SignInResponseMapper.fromPublicKeyJson(json)
        assertNull(r.password)
        assertNotNull(r.passkey)
        assertEquals("Y3JlZA", r.passkey?.id)
        assertEquals("c2ln", r.passkey?.response?.signature)
    }

    @Test
    fun unexpectedCredential_isUnexpectedError() {
        val e = SignInResponseMapper.unexpectedCredential("androidx.credentials.TYPE_X")
        assertEquals(PasskeyErrorType.UNEXPECTED_ERROR, e.passkeyException.errorType)
    }

    @Test
    fun validateOptions_neitherIsInvalidParameters() {
        val e = assertFailsWith<PasskeyOperationException> {
            SignInResponseMapper.validateOptions(hasPasskey = false, password = false)
        }
        assertEquals(PasskeyErrorType.INVALID_PARAMETERS, e.passkeyException.errorType)
    }

    @Test
    fun validateOptions_acceptsPasskeyPasswordOrBoth() {
        SignInResponseMapper.validateOptions(hasPasskey = true, password = false)
        SignInResponseMapper.validateOptions(hasPasskey = false, password = true)
        SignInResponseMapper.validateOptions(hasPasskey = true, password = true)
    }

    @Test
    fun savePassword_cancellation_mapsToUserCancelled() {
        val e = handler.handleSavePasswordException(CreateCredentialCancellationException("x"))
        assertEquals(PasskeyErrorType.USER_CANCELLED, e.passkeyException.errorType)
    }

    @Test
    fun savePassword_noCreateOption_mapsToOperationNotSupported() {
        val e = handler.handleSavePasswordException(CreateCredentialNoCreateOptionException("none"))
        assertEquals(PasskeyErrorType.OPERATION_NOT_SUPPORTED, e.passkeyException.errorType)
    }

    @Test
    fun registration_noCreateOption_mappingUnchanged() {
        val e = handler.handleRegistrationException(CreateCredentialNoCreateOptionException("none"))
        assertEquals(PasskeyErrorType.UNEXPECTED_ERROR, e.passkeyException.errorType)
    }
}

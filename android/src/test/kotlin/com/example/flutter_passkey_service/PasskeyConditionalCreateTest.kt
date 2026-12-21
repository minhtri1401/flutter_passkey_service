package com.example.flutter_passkey_service

import androidx.credentials.exceptions.CreateCredentialCancellationException
import androidx.credentials.exceptions.CreateCredentialNoCreateOptionException
import androidx.credentials.exceptions.CreateCredentialUnknownException
import androidx.credentials.exceptions.domerrors.NotAllowedError
import androidx.credentials.exceptions.publickeycredential.CreatePublicKeyCredentialDomException
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlin.coroutines.cancellation.CancellationException
import kotlin.test.Test
import kotlin.test.assertEquals

class PasskeyConditionalCreateTest {
    private val handler = PasskeyExceptionHandler()

    private fun type(e: Throwable) = handler.handleConditionalCreateException(e).passkeyException.errorType

    @Test
    fun conditional_cancellation_mapsToNotPerformed() {
        assertEquals(PasskeyErrorType.CONDITIONAL_CREATE_NOT_PERFORMED, type(CreateCredentialCancellationException("x")))
    }

    @Test
    fun conditional_coroutineCancellation_mapsToNotPerformed() {
        assertEquals(PasskeyErrorType.CONDITIONAL_CREATE_NOT_PERFORMED, type(CancellationException("x")))
    }

    @Test
    fun conditional_noCreateOption_mapsToNotPerformed() {
        assertEquals(PasskeyErrorType.CONDITIONAL_CREATE_NOT_PERFORMED, type(CreateCredentialNoCreateOptionException("x")))
    }

    @Test
    fun conditional_notAllowedDom_mapsToNotPerformed() {
        assertEquals(
            PasskeyErrorType.CONDITIONAL_CREATE_NOT_PERFORMED,
            type(CreatePublicKeyCredentialDomException(NotAllowedError(), "no")),
        )
    }

    @Test
    fun conditional_unknown_mapsToNotPerformed() {
        assertEquals(PasskeyErrorType.CONDITIONAL_CREATE_NOT_PERFORMED, type(CreateCredentialUnknownException("x")))
    }

    @Test
    fun conditional_illegalArgument_staysInvalidParameters() {
        assertEquals(PasskeyErrorType.INVALID_PARAMETERS, type(IllegalArgumentException("bad")))
    }

    @Test
    fun conditional_otherFailure_mapsToNotPerformed() {
        assertEquals(PasskeyErrorType.CONDITIONAL_CREATE_NOT_PERFORMED, type(RuntimeException("boom")))
    }

    @Test
    fun create_hintsAndCrossPlatformAttachment_arePreserved() {
        val option = RegisterGenerateOptionData(
            challenge = "Y2hhbGxlbmdl",
            rp = RegisterGenerateOptionRp(name = "My App", id = "example.com"),
            user = RegisterGenerateOptionUser(id = "dXNlcjEyMw", name = "u@example.com", displayName = "U"),
            pubKeyCredParams = listOf(RegisterGenerateOptionPublicKeyParams(alg = -7L, type = "public-key")),
            attestation = "none",
            excludeCredentials = emptyList(),
            authenticatorSelection = RegisterGenerateOptionAuthenticatorSelection(authenticatorAttachment = "cross-platform"),
            extensions = RegisterGenerateOptionExtension(credProps = true),
            hints = listOf("security-key"),
        )
        val json = Json.parseToJsonElement(PasskeyJson.buildCreateRequestJson(option)).jsonObject
        assertEquals(listOf("security-key"), json["hints"]!!.jsonArray.map { it.jsonPrimitive.content })
        assertEquals(
            "cross-platform",
            json["authenticatorSelection"]!!.jsonObject["authenticatorAttachment"]!!.jsonPrimitive.content,
        )
    }
}

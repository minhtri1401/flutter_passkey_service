package com.example.flutter_passkey_service

import androidx.credentials.exceptions.publickeycredential.SignalCredentialRateLimitExceededException
import androidx.credentials.exceptions.publickeycredential.SignalCredentialSecurityException
import androidx.credentials.exceptions.publickeycredential.SignalCredentialStateException
import androidx.credentials.exceptions.publickeycredential.SignalCredentialStateProviderConfigurationException
import androidx.credentials.exceptions.publickeycredential.SignalCredentialUnknownException
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals

class PasskeySignalTest {
    private val handler = PasskeyExceptionHandler()

    @Test
    fun unknownJson_hasExactKeys() {
        val o = Json.parseToJsonElement(PasskeyJson.buildSignalUnknownJson("example.com", "cred1")).jsonObject
        assertEquals(setOf("rpId", "credentialId"), o.keys)
        assertEquals("example.com", o["rpId"]!!.jsonPrimitive.content)
        assertEquals("cred1", o["credentialId"]!!.jsonPrimitive.content)
    }

    @Test
    fun allAcceptedJson_keepsOrderedList() {
        val o = Json.parseToJsonElement(
            PasskeyJson.buildSignalAllAcceptedJson("example.com", "u1", listOf("b", "a", "c"))
        ).jsonObject
        assertEquals(setOf("rpId", "userId", "allAcceptedCredentialIds"), o.keys)
        assertEquals("u1", o["userId"]!!.jsonPrimitive.content)
        assertEquals(listOf("b", "a", "c"), o["allAcceptedCredentialIds"]!!.jsonArray.map { it.jsonPrimitive.content })
    }

    @Test
    fun allAcceptedJson_emptyListStaysArray() {
        val o = Json.parseToJsonElement(
            PasskeyJson.buildSignalAllAcceptedJson("example.com", "u1", emptyList())
        ).jsonObject
        assertEquals(0, o["allAcceptedCredentialIds"]!!.jsonArray.size)
    }

    @Test
    fun currentUserJson_hasExactKeys() {
        val o = Json.parseToJsonElement(
            PasskeyJson.buildSignalCurrentUserJson("example.com", "u1", "alice", "Alice A")
        ).jsonObject
        assertEquals(setOf("rpId", "userId", "name", "displayName"), o.keys)
        assertEquals("example.com", o["rpId"]!!.jsonPrimitive.content)
        assertEquals("u1", o["userId"]!!.jsonPrimitive.content)
        assertEquals("alice", o["name"]!!.jsonPrimitive.content)
        assertEquals("Alice A", o["displayName"]!!.jsonPrimitive.content)
    }

    private fun type(e: Throwable) = handler.handleSignalException(e).passkeyException.errorType

    @Test
    fun rateLimit_mapsToSystemError() =
        assertEquals(PasskeyErrorType.SYSTEM_ERROR, type(SignalCredentialRateLimitExceededException(1000L, "m")))

    @Test
    fun security_mapsToSecurityViolation() =
        assertEquals(PasskeyErrorType.SECURITY_VIOLATION, type(SignalCredentialSecurityException("m")))

    @Test
    fun providerConfig_mapsToPlatformNotSupported() =
        assertEquals(PasskeyErrorType.PLATFORM_NOT_SUPPORTED, type(SignalCredentialStateProviderConfigurationException("m")))

    @Test
    fun unknown_mapsToUnknownError() =
        assertEquals(PasskeyErrorType.UNKNOWN_ERROR, type(SignalCredentialUnknownException("m")))

    @Test
    fun illegalArgument_mapsToInvalidParameters() =
        assertEquals(PasskeyErrorType.INVALID_PARAMETERS, type(IllegalArgumentException("bad json")))

    @Test
    fun plainRuntime_mapsToUnknownError() =
        assertEquals(PasskeyErrorType.UNKNOWN_ERROR, type(RuntimeException("x")))

    @Test
    fun messageIsKept() =
        assertEquals("boom", handler.handleSignalException(SignalCredentialSecurityException("boom")).passkeyException.details)
}

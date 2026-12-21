package com.example.flutter_passkey_service

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class PasskeyCapabilitiesTest {
    @Test
    fun compute_sdk27_matchesLegacyRow() {
        val c = PasskeyCapabilities.compute(27)
        assertEquals(false, c.passkeyPlatformAuthenticator)
        assertEquals(false, c.securityKey)
        assertEquals(false, c.hybridTransport)
        assertEquals(true, c.passwordSignIn)
        assertEquals(true, c.passwordSave)
        assertNull(c.conditionalCreate)
        assertNull(c.conditionalGet)
        assertNull(c.prf)
        assertNull(c.largeBlob)
        assertNull(c.signalUnknownCredential)
        assertNull(c.signalAllAcceptedCredentials)
        assertNull(c.signalCurrentUserDetails)
    }

    @Test
    fun compute_sdk34_matchesModernRow() {
        val c = PasskeyCapabilities.compute(34)
        assertEquals(true, c.passkeyPlatformAuthenticator)
        assertEquals(true, c.passwordSignIn)
        assertEquals(true, c.passwordSave)
        assertEquals(false, c.conditionalGet)
        assertNull(c.securityKey)
        assertNull(c.hybridTransport)
        assertNull(c.conditionalCreate)
        assertNull(c.prf)
        assertNull(c.largeBlob)
        assertNull(c.signalUnknownCredential)
        assertNull(c.signalAllAcceptedCredentials)
        assertNull(c.signalCurrentUserDetails)
    }

    @Test
    fun compute_boundaryAt28() {
        assertEquals(false, PasskeyCapabilities.compute(27).passkeyPlatformAuthenticator)
        assertEquals(true, PasskeyCapabilities.compute(28).passkeyPlatformAuthenticator)
        assertNull(PasskeyCapabilities.compute(28).securityKey)
    }
}

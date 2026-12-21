package com.example.flutter_passkey_service

import kotlinx.coroutines.Job
import kotlin.test.Test
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class PendingRequestSlotTest {
    @Test
    fun beforeModal_cancelsPendingConditionalJob() {
        val slot = PendingRequestSlot()
        val job = Job()
        slot.startConditional(job)
        slot.beforeModal()
        assertTrue(job.isCancelled)
    }

    @Test
    fun startConditional_cancelsPreviousConditional() {
        val slot = PendingRequestSlot()
        val first = Job()
        val second = Job()
        slot.startConditional(first)
        slot.startConditional(second)
        assertTrue(first.isCancelled)
        assertFalse(second.isCancelled)
    }

    @Test
    fun finish_clearsSlotSoModalDoesNotCancelCompletedJob() {
        val slot = PendingRequestSlot()
        val job = Job()
        slot.startConditional(job)
        slot.finish(job)
        slot.beforeModal()
        assertFalse(job.isCancelled)
    }
}

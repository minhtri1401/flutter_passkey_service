package com.example.flutter_passkey_service

import kotlinx.coroutines.Job

/**
 * Tracks the single pending conditional request so a modal request can cancel it.
 * Thread-safe; holds no Android types.
 */
class PendingRequestSlot {
    private var conditional: Job? = null

    /** Registers [job] as the pending conditional request, cancelling any previous one. */
    @Synchronized
    fun startConditional(job: Job) {
        val previous = conditional
        conditional = job
        if (previous !== job) previous?.cancel()
    }

    /** Clears [job] from the slot if it is still the pending one. */
    @Synchronized
    fun finish(job: Job) {
        if (conditional === job) conditional = null
    }

    /** Called before a modal register/authenticate: cancels the pending conditional job. */
    @Synchronized
    fun beforeModal() {
        conditional?.cancel()
        conditional = null
    }
}

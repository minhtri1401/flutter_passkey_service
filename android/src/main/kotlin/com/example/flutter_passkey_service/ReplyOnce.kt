package com.example.flutter_passkey_service

import java.util.concurrent.atomic.AtomicBoolean
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.single

/**
 * Guarantees a Flutter reply callback runs at most once. Later calls are ignored.
 * Thread-safe; holds no Android types.
 */
class ReplyOnce<T>(private val callback: (Result<T>) -> Unit) {
    private val replied = AtomicBoolean(false)

    fun reply(result: Result<T>) {
        if (replied.compareAndSet(false, true)) callback(result)
    }

    /**
     * Runs [block] and replies with its value, or with `Result.failure(mapError(e))` if it throws.
     * The reply itself happens outside the try, so a throwing callback is never re-invoked.
     */
    suspend fun completeWith(mapError: (Throwable) -> Throwable, block: suspend () -> T) {
        val result = try {
            Result.success(block())
        } catch (e: Throwable) {
            Result.failure(mapError(e))
        }
        reply(result)
    }

    /**
     * [completeWith] for a single-value Flow. Uses `single()`: `first()`/`take(1)` abort by
     * throwing out of `emit`, which the service flows would catch and remap as a failure.
     */
    suspend fun completeWithSingle(mapError: (Throwable) -> Throwable, flow: () -> Flow<T>) =
        completeWith(mapError) { flow().single() }
}

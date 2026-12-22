package com.example.flutter_passkey_service

import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class ReplyOnceTest {
    @Test
    fun secondReply_successThenFailure_isIgnored() {
        val got = mutableListOf<Result<Int>>()
        val r = ReplyOnce<Int> { got.add(it) }
        r.reply(Result.success(1))
        r.reply(Result.failure(IllegalStateException("x")))
        assertEquals(1, got.size)
        assertEquals(1, got[0].getOrNull())
    }

    @Test
    fun secondReply_failureThenSuccess_isIgnored() {
        val got = mutableListOf<Result<Int>>()
        val r = ReplyOnce<Int> { got.add(it) }
        r.reply(Result.failure(IllegalStateException("x")))
        r.reply(Result.success(1))
        assertEquals(1, got.size)
        assertTrue(got[0].isFailure)
    }

    @Test
    fun completeWith_callbackThrowingOnSuccess_isNotInvokedAgainWithFailure() {
        var calls = 0
        val r = ReplyOnce<Unit> {
            calls++
            throw RuntimeException("callback boom")
        }
        try {
            runBlocking { r.completeWith({ it }) { } }
        } catch (_: RuntimeException) {
        }
        assertEquals(1, calls)
    }

    @Test
    fun completeWith_blockThrowing_repliesFailureOnce() {
        val got = mutableListOf<Result<Unit>>()
        val r = ReplyOnce<Unit> { got.add(it) }
        runBlocking { r.completeWith({ IllegalArgumentException("mapped", it) }) { throw IllegalStateException("b") } }
        assertEquals(1, got.size)
        assertTrue(got[0].exceptionOrNull() is IllegalArgumentException)
    }

    /** Same shape as the service flows: emit inside a try that remaps every Exception. */
    private fun serviceFlow(block: suspend () -> Int): Flow<Int> = flow {
        try {
            emit(block())
        } catch (e: Exception) {
            throw IllegalStateException("mapped", e)
        }
    }

    @Test
    fun completeWithSingle_success_repliesOnce() {
        val got = mutableListOf<Result<Int>>()
        val r = ReplyOnce<Int> { got.add(it) }
        runBlocking { r.completeWithSingle({ it }) { serviceFlow { 1 } } }
        assertEquals(listOf(Result.success(1)), got)
    }

    @Test
    fun completeWithSingle_callbackThrowingOnSuccess_isInvokedOnce() {
        var calls = 0
        val r = ReplyOnce<Int> {
            calls++
            throw RuntimeException("callback boom")
        }
        try {
            runBlocking { r.completeWithSingle({ it }) { serviceFlow { 1 } } }
        } catch (_: RuntimeException) {
        }
        assertEquals(1, calls)
    }

    @Test
    fun completeWithSingle_flowThrowing_repliesMappedFailureOnce() {
        val got = mutableListOf<Result<Int>>()
        val r = ReplyOnce<Int> { got.add(it) }
        runBlocking {
            r.completeWithSingle({ IllegalArgumentException(it.message, it) }) {
                serviceFlow { throw RuntimeException("b") }
            }
        }
        assertEquals(1, got.size)
        assertTrue(got[0].exceptionOrNull() is IllegalArgumentException)
        assertEquals("mapped", got[0].exceptionOrNull()?.message)
    }

    @Test
    fun completeWithSingle_cancelledWhileSuspendedInFlow_repliesFailureOnce() {
        val got = mutableListOf<Result<Int>>()
        val r = ReplyOnce<Int> { got.add(it) }
        runBlocking {
            val started = CompletableDeferred<Unit>()
            val job = launch {
                r.completeWithSingle({ it }) {
                    serviceFlow {
                        started.complete(Unit)
                        awaitCancellation()
                    }
                }
            }
            started.await()
            job.cancelAndJoin()
        }
        assertEquals(1, got.size)
        assertTrue(got[0].isFailure)
    }
}

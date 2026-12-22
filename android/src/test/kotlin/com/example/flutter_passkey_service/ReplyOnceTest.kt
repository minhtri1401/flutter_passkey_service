package com.example.flutter_passkey_service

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
}

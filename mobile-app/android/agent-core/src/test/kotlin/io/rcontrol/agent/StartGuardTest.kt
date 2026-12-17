package io.rcontrol.agent

import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class StartGuardTest {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    @Test
    fun `stop during startup stops what was already created`() = runBlocking {
        val stopped = mutableListOf<String>()
        val errors = mutableListOf<Exception>()
        val g = StartGuard<String> { stopped += it }
        val registered = CompletableDeferred<Unit>()
        assertTrue(
            g.launch(scope, onError = { errors += it }) {
                register("çekirdek") // sunucu kuruldu, başlatma sürüyor
                registered.complete(Unit)
                awaitCancellation()
            },
        )
        withTimeout(2000) { registered.await() }
        g.stop()
        assertEquals(listOf("çekirdek"), stopped)
        assertTrue(errors.isEmpty(), "iptal hata sayılmaz: $errors")
        assertFalse(g.active)
    }

    @Test
    fun `stop before anything is created cancels startup`() = runBlocking {
        val stopped = mutableListOf<String>()
        val g = StartGuard<String> { stopped += it }
        val entered = CompletableDeferred<Unit>()
        var reachedRegister = false
        g.launch(scope, onError = {}) {
            entered.complete(Unit)
            kotlinx.coroutines.delay(10_000) // anahtar üretimi
            reachedRegister = true
            register("geç")
        }
        withTimeout(2000) { entered.await() }
        g.stop()
        assertFalse(reachedRegister)
        assertTrue(stopped.isEmpty())
    }

    @Test
    fun `second launch while starting is ignored`() = runBlocking {
        val g = StartGuard<String> {}
        assertTrue(g.launch(scope, onError = {}) { awaitCancellation() })
        assertFalse(g.launch(scope, onError = {}) { error("ikinci çekirdek") })
        g.stop()
        assertTrue(g.launch(scope, onError = {}) { awaitCancellation() }) // durdurulduktan sonra yeniden
        g.stop()
    }

    @Test
    fun `startup failure reports error`() = runBlocking {
        val g = StartGuard<String> {}
        val err = CompletableDeferred<Exception>()
        g.launch(scope, onError = { err.complete(it) }) { throw java.net.BindException("port meşgul") }
        assertTrue(withTimeout(2000) { err.await() } is java.net.BindException)
        g.stop()
    }
}

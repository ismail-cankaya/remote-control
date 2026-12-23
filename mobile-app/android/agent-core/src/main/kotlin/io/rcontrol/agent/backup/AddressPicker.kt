package io.rcontrol.agent.backup

import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.TimeUnit.NANOSECONDS
import javax.net.ssl.SSLException
import kotlin.concurrent.thread

/**
 * Bilgisayarın adreslerini birlikte yoklayıp ilk yanıt vereni seçer: adres sayısı sınırsızdır
 * (ADR-0062), kapalı adresler sırayla denense her biri zaman aşımı kadar bekletirdi.
 */
class AddressPicker(
    private val reachable: (Pair<String, Int>) -> Boolean,
    private val limitMs: Long = 10_000,
) {
    /** Dinleyen ama kimliği tutmayan adresler; eski adreste başka bir cihaz olabilir. */
    private val wrong = mutableSetOf<Pair<String, Int>>()

    /** Ulaşılan adres; yoksa null. Kimliği tutmayanlar ancak başka adres yoksa yeniden denenir. */
    fun pick(hosts: List<Pair<String, Int>>): Pair<String, Int>? {
        firstOpen(hosts.filter { it !in wrong })?.let { return it }
        val again = hosts.filter { it in wrong }
        wrong.clear()
        return firstOpen(again)
    }

    /** [address]'te bağlantı [e] ile düştü. */
    fun failed(address: Pair<String, Int>, e: Throwable) {
        if (generateSequence(e) { it.cause }.any { it is SSLException }) wrong += address
    }

    private fun firstOpen(hosts: List<Pair<String, Int>>): Pair<String, Int>? {
        val answers = LinkedBlockingQueue<Result<Pair<String, Int>>>()
        for (h in hosts) {
            thread(name = "address-probe", isDaemon = true) {
                answers.add(runCatching { h.also { check(reachable(it)) } })
            }
        }
        val deadline = System.nanoTime() + limitMs * 1_000_000
        repeat(hosts.size) {
            val answer = answers.poll(deadline - System.nanoTime(), NANOSECONDS) ?: return null
            answer.getOrNull()?.let { return it }
        }
        return null
    }
}

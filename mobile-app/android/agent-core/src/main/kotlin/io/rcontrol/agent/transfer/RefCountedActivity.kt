package io.rcontrol.agent.transfer

import java.util.concurrent.atomic.AtomicBoolean

/**
 * Sayaçlı [ActivityTracker]: ilk `begin` [onFirst]'ü (Android: `PARTIAL_WAKE_LOCK` al), son
 * tutuşun kapanması [onLast]'ı (bırak) çağırır. Tutuşlar eşleşmiş bağlı bağlantılar ve süren
 * aktarımlardır; hiçbiri yokken kilit tutulmaz. Bir tutuşu iki kez kapatmak etkisizdir.
 */
class RefCountedActivity(private val onFirst: () -> Unit, private val onLast: () -> Unit) : ActivityTracker {
    private val lock = Any()
    private var count = 0

    /** Açık tutuş sayısı. */
    val active: Int get() = synchronized(lock) { count }

    override fun begin(): AutoCloseable {
        synchronized(lock) { if (count++ == 0) onFirst() }
        val closed = AtomicBoolean(false)
        return AutoCloseable {
            if (closed.compareAndSet(false, true)) {
                synchronized(lock) { if (--count == 0) onLast() }
            }
        }
    }
}

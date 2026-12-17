package io.rcontrol.agent

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.launch

/**
 * Uzun süren başlatmayı (Keystore anahtarı, sunucu) durdurma isteğiyle yarıştırmadan yönetir:
 * başlatma sürerken gelen [stop] işi iptal edip bitmesini bekler, ardından o ana kadar
 * [register] edilmiş nesneyi [stopper] ile kapatır — "Durdur"dan sonra port açık kalmaz.
 * Başlatma sürerken ikinci [launch] yok sayılır; iptal hata sayılmaz.
 */
class StartGuard<T : Any>(private val stopper: suspend (T) -> Unit) {
    private val lock = Any()
    private var job: Job? = null
    private var created: T? = null

    /** Başlatma sürüyor ya da başlatılmış nesne var. */
    val active: Boolean get() = synchronized(lock) { job?.isActive == true || created != null }

    /** Başlatmayı başlatır; zaten etkinse false. [block] içinde oluşturulan nesne başlatılmadan önce [register] edilir. */
    fun launch(scope: CoroutineScope, onError: (Exception) -> Unit, block: suspend StartGuard<T>.() -> Unit): Boolean =
        synchronized(lock) {
            if (job?.isActive == true || created != null) return false
            job = scope.launch {
                try {
                    block()
                } catch (e: CancellationException) {
                    throw e
                } catch (e: Exception) {
                    onError(e)
                }
            }
            true
        }

    fun register(t: T) = synchronized(lock) { created = t }

    suspend fun stop() {
        val j = synchronized(lock) { job.also { job = null } }
        j?.cancelAndJoin()
        val c = synchronized(lock) { created.also { created = null } }
        if (c != null) runCatching { stopper(c) }
    }
}

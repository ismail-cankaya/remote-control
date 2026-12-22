package io.rcontrol.agent.notify

import io.rcontrol.agent.protocol.Event
import io.rcontrol.agent.server.ConnectionContext
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.launch
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/**
 * Paylaşılabilen açık bildirimler ve aboneler (ADR-0039). Yalnız telefonda o an açık olanlar
 * bellekte durur; paylaşım kapalıyken hiçbir şey tutulmaz. Android dinleyicisi [posted],
 * [removed] ve [refresh]'i ana iş parçacığından çağırır: hiçbiri ağ beklemez, her abonenin
 * olayları kendi işinde gönderilir.
 */
class NotificationHub(
    private val port: NotificationPort,
    private val own: String,
    private val scope: CoroutineScope,
) {
    private class Subscriber(val conn: ConnectionContext) {
        /** Anahtar başına bekleyen son durum; null: kaldırıldı. */
        val pending = LinkedHashMap<String, Item?>()
        val wake = Channel<Unit>(Channel.CONFLATED)
        var job: Job? = null
    }

    private val lock = Any()
    private val visible = LinkedHashMap<String, Item>()
    private val subscribers = LinkedHashMap<ConnectionContext, Subscriber>()

    fun settings() = port.settings()

    fun posted(n: PhoneNotification) {
        val s = port.settings()
        synchronized(lock) {
            if (n.shareable(s, own)) put(n, n.silent || (n.alertOnce && n.key in visible), s.actions) else drop(n.key)
        }
    }

    fun removed(key: String) = synchronized(lock) { drop(key) }

    /**
     * Dinleyici bağlanınca/kopunca ya da ayar değişince: listeyi telefondakiyle eşitler. Yeni
     * görünenler eski bildirimdir, sessiz gider. Paylaşım kapalıysa abonelikler de biter.
     */
    fun refresh() {
        val s = port.settings()
        synchronized(lock) {
            // Okuma kilit içinde: aynı anda gelen bildirim eski listeyle ezilmez.
            val now = if (s.enabled) port.active().filter { it.shareable(s, own) } else emptyList()
            val keys = now.mapTo(HashSet()) { it.key }
            visible.keys.filter { it !in keys }.forEach(::drop)
            now.forEach { put(it, silent = true, s.actions) }
            if (!s.enabled) subscribers.values.toList().forEach { finish(it) }
        }
    }

    /** Yeniden eskiye; en çok [MAX_ITEMS] ve [MAX_LIST_BYTES]. */
    internal fun list(): List<JsonObject> {
        val items = synchronized(lock) { visible.values.toList() }
        var bytes = 0
        return items.sortedByDescending { it.timeMs }.take(MAX_ITEMS).map { it.json() }.takeWhile {
            bytes += it.toString().toByteArray().size + 1
            bytes <= MAX_LIST_BYTES
        }
    }

    internal fun find(key: String): Item? = synchronized(lock) { visible[key] }

    fun cancel(key: String) = port.cancel(key)

    fun act(key: String, action: PhoneAction, text: String?) = port.act(key, action, text)

    /** Yalnız bildirimi görünen uygulamanın simgesi: yüklü uygulamalar yoklanamaz. */
    fun icon(packageName: String): ByteArray? {
        val shown = synchronized(lock) { visible.values.any { it.packageName == packageName } }
        return if (shown) port.icon(packageName)?.takeIf { it.size <= MAX_ICON_BYTES } else null
    }

    fun subscribe(conn: ConnectionContext) {
        val fresh = synchronized(lock) {
            if (conn in subscribers) return
            val s = Subscriber(conn)
            subscribers[conn] = s
            s.job = scope.launch { pump(s) }
            s
        }
        // Bağlantı bu arada kapandıysa da çağrılır (invokeOnClose geç kayıtta hemen çalışır).
        fresh.conn.invokeOnClose { unsubscribe(conn) }
    }

    fun unsubscribe(conn: ConnectionContext) {
        synchronized(lock) { subscribers.remove(conn) }?.job?.cancel()
    }

    /** Eşleştirmesi iptal edilen kumandanın abonelikleri hemen biter. */
    fun unsubscribeClient(clientId: String) {
        synchronized(lock) { subscribers.keys.filter { it.clientId == clientId } }.forEach(::unsubscribe)
    }

    fun unsubscribeAll() {
        synchronized(lock) { subscribers.keys.toList() }.forEach(::unsubscribe)
    }

    // --- kilit içinde çağrılanlar ---

    private fun put(n: PhoneNotification, silent: Boolean, actions: Boolean) {
        val item = n.toItem(silent, actions)
        val old = visible.put(item.key, item)
        // Yalnız zamanı ya da sessizliği değişen sessiz güncelleme gönderilmez. Eski kayıt durur:
        // o sırada bağlı olmayan kumanda bildirimin sesli olduğunu listeden öğrenir.
        if (old != null && silent && old.copy(timeMs = item.timeMs, silent = item.silent) == item) {
            visible[item.key] = old
            return
        }
        emit(item.key, item)
    }

    private fun drop(key: String) {
        if (visible.remove(key) != null) emit(key, null)
    }

    private fun emit(key: String, item: Item?) {
        subscribers.values.toList().forEach { s ->
            val waiting = s.pending.remove(key) // sıranın sonuna
            // Sesli olay gönderilmeden sessiz güncellendiyse uyarı kaybolmaz.
            s.pending[key] = if (item != null && waiting?.silent == false) item.copy(silent = false) else item
            if (s.pending.size > MAX_PENDING) {
                // Eksik listeyle sürmektense bağlantı kapanır; kumanda yeniden bağlanıp listeyi alır.
                subscribers.remove(s.conn)
                s.pending.clear()
                s.job?.cancel()
                scope.launch { runCatching { s.conn.close("bildirim kuyruğu doldu") } }
            } else {
                s.wake.trySend(Unit)
            }
        }
    }

    /** Aboneliği kapatır; bekleyen kaldırma olayları yine gider. */
    private fun finish(s: Subscriber) {
        subscribers.remove(s.conn)
        s.pending.entries.removeIf { it.value != null }
        s.wake.trySend(Unit)
        s.wake.close()
    }

    private suspend fun pump(s: Subscriber) {
        try {
            for (u in s.wake) {
                while (true) {
                    val e = synchronized(lock) {
                        val first = s.pending.entries.firstOrNull() ?: return@synchronized null
                        s.pending.remove(first.key)
                        first.value?.event() ?: removedEvent(first.key)
                    } ?: break
                    s.conn.send(e)
                }
            }
        } catch (e: CancellationException) {
            throw e
        } catch (_: Exception) {
            unsubscribe(s.conn) // bağlantı koptu
        }
    }

    internal companion object {
        const val REMOVED = "notification.removed"
        const val MAX_ITEMS = 100
        const val MAX_LIST_BYTES = 900 shl 10
        const val MAX_PENDING = 256

        /** 24 simge base64 ile 1 MiB mesaja sığar. */
        const val MAX_ICON_BYTES = 30 shl 10

        fun removedEvent(key: String) = Event(REMOVED, JsonObject(mapOf("key" to JsonPrimitive(key))))
    }
}

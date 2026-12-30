package io.rcontrol.agent.alerts

import io.rcontrol.agent.audio.PinnedTrust
import io.rcontrol.agent.backup.AddressPicker
import io.rcontrol.agent.backup.canConnect
import io.rcontrol.agent.store.SealedList
import io.rcontrol.agent.store.Sealer
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.io.File
import java.io.IOException
import java.net.URL
import java.net.URLEncoder
import java.security.SecureRandom
import javax.net.ssl.HttpsURLConnection
import javax.net.ssl.SSLContext
import kotlin.concurrent.thread

/** Bir bilgisayarın uyarılarına abonelik (ADR-0050). */
@Serializable
data class AlertSubscription(
    val deviceId: String,
    val name: String,
    val hosts: List<Pair<String, Int>>,
    val fingerprint: String,
    val token: String,
    /** disk, battery, job, rule, message, clock, ask, parent, guard, lock. */
    val kinds: Set<String>,
    /** Görülen son uyarı; ajan yeniden başlayınca [epoch] değişir ve numaralar baştan başlar. */
    val epoch: String = "",
    val after: Long = 0,
    /** unpaired: eşleştirme kalkmış; old: ajan uyarı vermiyor. */
    val error: String? = null,
    /** Ağdan ulaşılamayınca denenen eşli bilgisayar (ADR-0042). */
    val bluetoothAddress: String? = null,
    /** Bildirilen ya da okunan son mesaj; eskisi yeniden bildirilmez (ajan yeniden başlasa da). */
    val messageId: Long = 0,
)

@Serializable
data class PcAlert(
    val id: Long,
    val kind: String,
    val mount: String = "",
    val label: String = "",
    val freeBytes: Long = 0,
    val percent: Int = 0,
    /** Biten işlemin adı ve çıkış kodu. */
    val name: String = "",
    val exitCode: Long = 0,
    /** Çalışan otomasyonun eylemi (ADR-0055). */
    val action: String = "",
    val failed: Boolean = false,
    /** Ek süre isteyen hesap; [name] uygulama, boşsa bilgisayarın tamamı (ADR-0068). */
    val account: String = "",
    val request: Long = 0,
    /** Süre sınırı olan bilgisayarın saati ileri (yoksa geri) alındı (ADR-0068). */
    val forward: Boolean = false,
    /** parent: ebeveyn parolası sıfırlandı (reset) ya da [account] hesabında karartma kapatıldı (closed; ADR-0070). */
    val what: String = "",
    val minutes: Int = 0,
    /** Okunmamış en yeni mesaj, okunmamış sayısı ve metnin başı (sıkı modda boş; ADR-0066). */
    val messageId: Long = 0,
    val count: Int = 0,
    val text: String = "",
)

@Serializable
data class AlertReply(val epoch: String, val last: Long, val alerts: List<PcAlert>)

class AlertStore(file: File, sealer: Sealer) :
    SealedList<AlertSubscription>(file, sealer, AlertSubscription.serializer(), { it.deviceId }) {
    /** Eşleşmeleri kumandayla eşitler; [paired] yalnız ad, adres ve kimlik taşır. */
    fun sync(paired: List<AlertSubscription>) {
        val byId = paired.associateBy { it.deviceId }
        rewrite { s ->
            byId[s.deviceId]?.let {
                s.copy(
                    name = it.name, hosts = it.hosts, fingerprint = it.fingerprint, token = it.token,
                    bluetoothAddress = it.bluetoothAddress,
                    error = s.error.takeUnless { _ -> it.token != s.token },
                    // Yeniden eşleşince konuşma da numaralar da baştan başlayabilir.
                    messageId = if (it.token == s.token) s.messageId else 0,
                )
            }
        }
    }
}

/** Mesaj uyarısını en çok bir kez geçirir; başka uyarılar hep geçer. */
fun AlertStore.firstSeen(deviceId: String, a: PcAlert): Boolean {
    if (a.kind != "message") return true
    var first = false
    update(deviceId) {
        first = a.messageId > it.messageId
        if (first) it.copy(messageId = a.messageId) else it
    }
    return first
}

/** [upTo]'ya kadarki mesajlar okundu; geç gelen uyarısı gösterilmez. */
fun AlertStore.messagesRead(deviceId: String, upTo: Long) =
    update(deviceId) { it.copy(messageId = maxOf(it.messageId, upTo)) }

/** HTTP yanıtı 200 değil. */
class AlertRefused(val status: Int) : IOException("HTTP $status")

/** `GET /alerts` uzun yoklaması (protocol/README.md §13). */
class AlertClient(private val sub: AlertSubscription, private val address: Pair<String, Int>) {
    @Volatile
    private var current: HttpsURLConnection? = null

    fun cancel() {
        current?.disconnect()
    }

    fun poll(waitSeconds: Int): AlertReply {
        val q = listOf(
            "epoch" to sub.epoch, "after" to "${sub.after}", "kinds" to sub.kinds.joinToString(","), "wait" to "$waitSeconds",
        ).joinToString("&") { (k, v) -> "$k=${URLEncoder.encode(v, "UTF-8")}" }
        val c = URL("https", address.first, address.second, "/alerts?$q").openConnection() as HttpsURLConnection
        c.sslSocketFactory = SSLContext.getInstance("TLS")
            .apply { init(null, arrayOf(PinnedTrust(sub.fingerprint)), SecureRandom()) }.socketFactory
        c.setHostnameVerifier { _, _ -> true } // kimlik parmak iziyle doğrulanır
        c.connectTimeout = 8_000
        c.readTimeout = (waitSeconds + 20) * 1000
        c.instanceFollowRedirects = false
        c.useCaches = false
        c.setRequestProperty("Authorization", "Bearer ${sub.token}")
        current = c
        try {
            if (c.responseCode != 200) throw AlertRefused(c.responseCode)
            val body = c.inputStream.use { it.readNBytesCompat(MAX_BODY) }
            return JSON.decodeFromString(body.decodeToString())
        } catch (e: IllegalArgumentException) {
            throw IOException("yanıt tanınmadı", e)
        } finally {
            c.disconnect()
        }
    }

    private fun java.io.InputStream.readNBytesCompat(max: Int): ByteArray {
        val out = java.io.ByteArrayOutputStream()
        val buf = ByteArray(8192)
        while (true) {
            val n = read(buf)
            if (n < 0) return out.toByteArray()
            out.write(buf, 0, n)
            if (out.size() > max) throw IOException("yanıt çok uzun")
        }
    }

    private companion object {
        const val MAX_BODY = 256 * 1024
        val JSON = Json { ignoreUnknownKeys = true }
    }
}

/**
 * Tek bilgisayarı izler: bekleyen istek dönünce yenisini açar, ulaşılamazsa aralığı açarak
 * yeniden dener. [wake] beklemeyi keser (ağ değişti).
 */
class AlertWatcher(
    private val deviceId: String,
    private val store: AlertStore,
    private val onAlert: (AlertSubscription, PcAlert) -> Unit,
    private val waitSeconds: Int = 240,
    private val retryMs: List<Long> = listOf(10_000, 30_000, 120_000, 300_000, 900_000),
    reachable: (Pair<String, Int>) -> Boolean = ::canConnect,
    /** Bluetooth köprüsünün yerel kapısı; açılamazsa [IOException]. */
    private val tunnel: (String) -> Int = { throw IOException("Bluetooth yok") },
) {
    private val picker = AddressPicker(reachable)
    private val lock = Object()

    @Volatile
    private var stopped = false
    private var woken = false

    @Volatile
    private var client: AlertClient? = null

    fun start() = thread(name = "pc-alerts", isDaemon = true) { loop() }

    fun stop() {
        stopped = true
        wake()
    }

    /** Ağ ya da ayar değişti: süren istek bırakılıp hemen yeniden bağlanılır. */
    fun wake() {
        synchronized(lock) {
            woken = true
            lock.notifyAll()
        }
        client?.cancel()
    }

    private fun loop() {
        var failures = 0
        while (!stopped) {
            val sub = store.get(deviceId) ?: return
            if (sub.error == "unpaired") return
            val before = synchronized(lock) { woken.also { woken = false } }
            if (before) failures = 0
            var network: Pair<String, Int>? = null
            try {
                val address = picker.pick(sub.hosts)?.also { network = it }
                    ?: sub.bluetoothAddress?.let { "127.0.0.1" to tunnel(it) }
                    ?: throw IOException("ulaşılamadı")
                if (stopped) return
                val c = AlertClient(sub, address).also { client = it }
                val reply = c.poll(waitSeconds)
                failures = 0
                if (stopped) return
                for (a in reply.alerts) if (store.firstSeen(deviceId, a)) onAlert(sub, a)
                if (reply.epoch != sub.epoch || reply.last != sub.after || sub.error != null) {
                    store.update(deviceId) { it.copy(epoch = reply.epoch, after = reply.last, error = null) }
                }
            } catch (e: IOException) {
                network?.let { picker.failed(it, e) }
                val status = (e as? AlertRefused)?.status
                if (status == 401) {
                    store.update(deviceId) { it.copy(error = "unpaired") }
                    return
                }
                if (status == 404) store.update(deviceId) { it.copy(error = "old") }
                val delay = if (status == 404) retryMs.last() else retryMs[minOf(failures, retryMs.size - 1)]
                failures++
                synchronized(lock) { if (!woken && !stopped) lock.wait(delay) }
            }
        }
    }
}

package io.rcontrol.agent.alerts

import com.sun.net.httpserver.HttpsConfigurator
import com.sun.net.httpserver.HttpsServer
import io.rcontrol.agent.identity.FileKeyMaterial
import io.rcontrol.agent.store.Sealer
import org.junit.jupiter.api.AfterEach
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir
import java.net.InetSocketAddress
import java.nio.file.Path
import java.util.concurrent.Executors
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.TimeUnit.SECONDS
import javax.net.ssl.SSLContext

class PcAlertsTest {
    @TempDir
    lateinit var dir: Path
    private lateinit var server: HttpsServer
    private lateinit var store: AlertStore

    /** Sıradaki yanıtlar (durum, gövde); boşsa istek bekler. */
    private val replies = LinkedBlockingQueue<Pair<Int, String>>()
    private val queries = LinkedBlockingQueue<String>()
    private val seen = LinkedBlockingQueue<PcAlert>()

    private val plain = object : Sealer {
        override fun seal(plain: ByteArray) = plain
        override fun open(sealed: ByteArray) = sealed
    }

    @BeforeEach
    fun start() {
        val key = FileKeyMaterial.loadOrCreate(dir, "pc")
        server = HttpsServer.create(InetSocketAddress("127.0.0.1", 0), 0)
        server.httpsConfigurator =
            HttpsConfigurator(SSLContext.getInstance("TLS").apply { init(key.keyManagers, null, null) })
        server.executor = Executors.newCachedThreadPool()
        server.createContext("/alerts") { x ->
            queries.add(x.requestURI.query + " " + x.requestHeaders.getFirst("Authorization"))
            val (status, body) = replies.poll(20, SECONDS) ?: (500 to "")
            x.sendResponseHeaders(status, body.length.toLong())
            x.responseBody.use { it.write(body.toByteArray()) }
        }
        server.start()
        store = AlertStore(dir.resolve("alerts.bin").toFile(), plain)
        store.put(
            AlertSubscription(
                "pc", "Ev", listOf("127.0.0.1" to server.address.port),
                key.fingerprint.joinToString("") { "%02x".format(it) }, "tok", setOf("disk", "battery"),
            ),
        )
    }

    @AfterEach
    fun stop() = server.stop(0)

    private fun query() = queries.poll(10, SECONDS)!!

    @Test
    fun `uyariyi verir, numarayi saklar, kopunca yeniden dener`() {
        val w = AlertWatcher("pc", store, { _, a -> seen.add(a) }, 30, listOf(20))
        replies.add(200 to """{"epoch":"e1","last":12,"alerts":[{"id":7,"kind":"disk","mount":"C:","freeBytes":5,"yeni":1},{"id":8,"kind":"clock","forward":true},{"id":9,"kind":"ask","account":"cocuk","name":"Oyun","request":4},{"id":10,"kind":"parent","what":"closed","account":"ev"},{"id":11,"kind":"parent","what":"off","minutes":12},{"id":12,"kind":"ask","what":"app","account":"cocuk","name":"Oyun","request":1000000001}]}""")
        w.start()
        assertEquals("epoch=&after=0&kinds=disk,battery&wait=30 Bearer tok", query())
        assertEquals(PcAlert(7, "disk", "C:", freeBytes = 5), seen.poll(10, SECONDS))
        assertEquals(PcAlert(8, "clock", forward = true), seen.poll(10, SECONDS))
        assertEquals(PcAlert(9, "ask", account = "cocuk", name = "Oyun", request = 4), seen.poll(10, SECONDS))
        assertEquals(PcAlert(10, "parent", what = "closed", account = "ev"), seen.poll(10, SECONDS))
        assertEquals(PcAlert(11, "parent", what = "off", minutes = 12), seen.poll(10, SECONDS))
        assertEquals(PcAlert(12, "ask", what = "app", account = "cocuk", name = "Oyun", request = 1000000001), seen.poll(10, SECONDS))
        assertTrue(query().startsWith("epoch=e1&after=12&"))
        replies.add(500 to "x")
        assertTrue(query().startsWith("epoch=e1&after=12&"))
        // Ağ değişti: bekleyen istek bırakılır, yenisi açılır.
        w.wake()
        assertTrue(query().startsWith("epoch=e1&after=12&"))
        w.stop()
        assertEquals(12, store.get("pc")!!.after)
    }

    @Test
    fun `mesaj bir kez bildirilir, okunan bildirilmez`() {
        val w = AlertWatcher("pc", store, { _, a -> seen.add(a) }, 30, listOf(20))
        fun reply(epoch: String, last: Int, message: Int) =
            200 to """{"epoch":"$epoch","last":$last,"alerts":[{"id":$last,"kind":"message","messageId":$message,"count":2,"text":"selam"}]}"""
        replies.add(reply("e1", 1, 5))
        w.start()
        assertEquals(PcAlert(1, "message", messageId = 5, count = 2, text = "selam"), seen.poll(10, SECONDS))
        // Bilgisayar yeniden başladı: aynı mesaj yeni numarayla gelir.
        replies.add(reply("e2", 1, 5))
        query()
        query()
        store.messagesRead("pc", 6)
        replies.add(reply("e2", 2, 6)) // okunduktan sonra ulaşan uyarı
        query()
        replies.add(reply("e2", 3, 7))
        assertEquals(7, seen.poll(10, SECONDS)!!.messageId)
        assertNull(seen.poll())
        w.stop()
        store.sync(listOf(store.get("pc")!!.copy(token = "yeni")))
        assertEquals(0, store.get("pc")!!.messageId)
    }

    @Test
    fun `kilitli telefona bir gun ulasilamazsa bir kez bildirir`() {
        var ms = 100L * 24 * 60 * 60_000
        store.update("pc") { it.copy(phone = true, kinds = setOf("lock")) }
        fun watch(reachable: Boolean) = AlertWatcher(
            "pc", store, onAlert = { _, a -> seen.add(a) }, retryMs = listOf(20), reachable = { reachable }, now = { ms }, waitSeconds = 30,
        ).also { it.start() }
        replies.add(200 to """{"epoch":"e","last":1,"alerts":[{"id":1,"kind":"lock","what":"on"}]}""")
        var w = watch(true)
        assertEquals("on", seen.poll(10, SECONDS)!!.what)
        query()
        query() // ikinci istek: ilk yanıt işlendi
        w.stop()
        assertEquals(true, store.get("pc")!!.locked)
        w = watch(false)
        assertNull(seen.poll(200, java.util.concurrent.TimeUnit.MILLISECONDS))
        ms += 25L * 60 * 60_000
        assertEquals("lost", seen.poll(10, SECONDS)!!.what)
        assertNull(seen.poll(200, java.util.concurrent.TimeUnit.MILLISECONDS))
        w.stop()
        queries.clear()
        replies.add(500 to "x") // bırakılan isteğe gider
        replies.add(200 to """{"epoch":"e","last":2,"alerts":[{"id":2,"kind":"lock","what":"off"}]}""")
        w = watch(true)
        assertEquals("off", seen.poll(10, SECONDS)!!.what)
        query()
        query()
        w.stop()
        assertEquals(false, store.get("pc")!!.locked)
    }

    @Test
    fun `eslesme kalkmissa durur, yeni token ile surer`() {
        replies.add(401 to "x")
        val t = AlertWatcher("pc", store, { _, _ -> }, 30, listOf(20)).start()
        t.join(10_000)
        assertEquals(false, t.isAlive)
        assertEquals("unpaired", store.get("pc")!!.error)
        store.sync(listOf(store.get("pc")!!.copy(token = "yeni", kinds = emptySet())))
        val s = store.get("pc")!!
        assertNull(s.error)
        assertEquals(setOf("disk", "battery"), s.kinds)
        store.sync(emptyList())
        assertNull(store.get("pc"))
    }

    @Test
    fun `ag yoksa Bluetooth'tan dinler, ag varken acmaz`() {
        val opened = LinkedBlockingQueue<String>()
        val port = server.address.port
        store.update("pc") { it.copy(bluetoothAddress = "AA") }
        var lan = false
        val w = AlertWatcher("pc", store, { _, a -> seen.add(a) }, 30, listOf(20), { lan }) { opened.add(it); port }
        replies.add(200 to """{"epoch":"e1","last":1,"alerts":[{"id":1,"kind":"battery","percent":9}]}""")
        w.start()
        assertEquals(PcAlert(1, "battery", percent = 9), seen.poll(10, SECONDS))
        assertEquals("AA", opened.poll(10, SECONDS))
        query()
        query() // ikinci istek bekliyor
        lan = true
        opened.clear()
        w.wake()
        query()
        w.stop()
        assertNull(opened.poll())
    }

    @Test
    fun `yanlis parmak izinde istek gitmez`() {
        store.update("pc") { it.copy(fingerprint = "00".repeat(32)) }
        val w = AlertWatcher("pc", store, { _, _ -> }, 30, listOf(20))
        w.start()
        assertNull(queries.poll(1, SECONDS))
        w.stop()
    }
}

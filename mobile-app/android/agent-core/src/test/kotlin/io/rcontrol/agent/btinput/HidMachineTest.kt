package io.rcontrol.agent.btinput

import org.junit.jupiter.api.Assertions.assertArrayEquals
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

private const val PC = "AA"
private const val OTHER = "BB"
private val IDLE = mapOf(1 to byteArrayOf(0), 2 to byteArrayOf(0, 0))

private class FakePort : HidPort {
    override var present = true
    var permission = true
    var radio = true
    var profile = true
    var registerOk = true
    var connectOk = true
    var bonded = listOf(HidHost(PC, "SALON", true), HidHost(OTHER, "Kulaklık", false))
    val connected = mutableSetOf<String>()
    val log = mutableListOf<String>()
    var state = HidState()
    var now = 0L
    private val timers = mutableListOf<Pair<Long, () -> Unit>>()

    override fun permitted() = permission
    override fun askPermission() { log += "ask" }
    override fun enabled() = radio
    override fun openProfile(): Boolean { log += "profile"; return profile }
    override fun closeProfile() { log += "closeProfile" }
    override fun register(): Boolean { log += "register"; return registerOk }
    override fun unregister() { log += "unregister"; connected.clear() }
    override fun hosts() = bonded
    override fun isConnected(address: String) = address in connected
    override fun connect(address: String): Boolean { log += "connect $address"; return connectOk }
    override fun disconnect(address: String) { log += "disconnect $address"; connected -= address }
    override fun send(address: String, id: Int, report: ByteArray): Boolean {
        log += "send $address $id ${report.joinToString("")}"
        return address in connected
    }
    override fun after(ms: Long, block: () -> Unit): () -> Unit {
        val t = now + ms to block
        timers += t
        return { timers -= t }
    }
    var held = false
    override fun holding() = held
    override fun changed(state: HidState) { this.state = state }

    fun pass(ms: Long) {
        val end = now + ms
        while (true) {
            val t = timers.filter { it.first <= end }.minByOrNull { it.first } ?: break
            timers -= t
            now = t.first
            t.second()
        }
        now = end
    }
}

class HidMachineTest {
    private val p = FakePort()
    private val m = HidMachine(p)
    private val phase get() = p.state.phase
    private val releases = listOf("send $PC 1 0", "send $PC 2 00")

    private fun ready(known: String? = null) {
        m.onVisible()
        m.open(IDLE, known)
        m.onProfile()
        m.onRegistered(true)
        assertEquals(HidPhase.ready, phase)
    }

    private fun link(address: String = PC) {
        p.connected += address
        m.onConnection(address, true)
    }

    private fun live() {
        ready()
        m.connect(PC)
        link()
        assertEquals(HidPhase.connected, phase)
        p.log.clear()
    }

    @Test fun `bluetooth ya da profil yoksa desteklenmiyor`() {
        p.present = false
        m.onVisible(); m.open(IDLE, null)
        assertEquals(HidPhase.unsupported, phase)
        assertTrue(p.log.isEmpty())
        p.present = true
        p.profile = false
        m.retry()
        assertEquals(HidPhase.unsupported, phase)
    }

    @Test fun `profil 5 saniyede yanit vermezse desteklenmiyor`() {
        m.onVisible(); m.open(IDLE, null)
        assertEquals(HidPhase.starting, phase)
        p.pass(HidMachine.PROFILE_MS)
        assertEquals(HidPhase.unsupported, phase)
        m.onProfile() // geç geldi
        m.onRegistered(true)
        assertEquals(HidPhase.ready, phase)
    }

    @Test fun `izin bir kez istenir, verilince surer`() {
        p.permission = false
        m.onVisible(); m.open(IDLE, null)
        assertEquals(HidPhase.permission, phase)
        assertTrue(p.state.hosts.isEmpty())
        m.refresh()
        assertEquals(listOf("ask"), p.log)
        p.permission = true
        m.refresh()
        assertEquals(listOf("ask", "profile"), p.log)
    }

    @Test fun `bluetooth kapaliyken bekler, acilinca kaydolur`() {
        p.radio = false
        m.onVisible(); m.open(IDLE, null)
        assertEquals(HidPhase.off, phase)
        p.radio = true
        m.onRadio(true)
        m.onProfile()
        m.onRegistered(true)
        assertEquals(HidPhase.ready, phase)
    }

    @Test fun `kayit reddi ve yanitsizligi hata, yeniden denenir`() {
        p.registerOk = false
        m.onVisible(); m.open(IDLE, null); m.onProfile()
        assertEquals(HidPhase.failed, phase)
        p.registerOk = true
        m.retry()
        assertEquals(HidPhase.starting, phase)
        p.pass(HidMachine.REGISTER_MS)
        assertEquals(HidPhase.failed, phase)
        m.retry()
        m.onRegistered(true)
        assertEquals(HidPhase.ready, phase)
    }

    @Test fun `baska uygulama kaydi alirsa bir kez yeniden denenir`() {
        ready()
        p.log.clear()
        m.onRegistered(false)
        assertEquals(listOf("register"), p.log)
        m.onRegistered(true)
        m.onRegistered(false)
        assertEquals(HidPhase.failed, phase)
        assertEquals(listOf("register"), p.log)
    }

    @Test fun `secilen bilgisayara baglanir, yalniz ona gonderir`() {
        ready()
        assertFalse(m.send(1, byteArrayOf(5)))
        m.connect(PC)
        assertEquals(HidPhase.connecting, phase)
        assertFalse(m.send(1, byteArrayOf(5)))
        link()
        assertEquals("SALON", p.state.host?.name)
        assertTrue(m.send(1, byteArrayOf(5)))
        assertFalse(m.send(9, byteArrayOf(5)))
        assertEquals("send $PC 1 5", p.log.last())
        assertArrayEquals(byteArrayOf(5), m.report(PC, 1))
        assertArrayEquals(byteArrayOf(0, 0), m.report(PC, 2))
        assertNull(m.report(PC, 9))
        assertArrayEquals(byteArrayOf(0), m.report(OTHER, 1))
    }

    @Test fun `baglanamama ve kopma ayri bildirilir`() {
        ready()
        p.connectOk = false
        m.connect(PC)
        assertEquals(HidPhase.ready to HidNotice.connectFailed, phase to p.state.notice)
        p.connectOk = true
        m.connect(PC)
        p.pass(HidMachine.CONNECT_MS)
        assertEquals("disconnect $PC", p.log.last())
        assertEquals(HidNotice.connectFailed, p.state.notice)
        m.connect(PC)
        assertNull(p.state.notice)
        link()
        m.onConnection(PC, false)
        assertEquals(HidPhase.ready to HidNotice.lost, phase to p.state.notice)
        assertFalse(m.send(1, byteArrayOf(5)))
    }

    @Test fun `ulasilan bilgisayar klavyeyi reddederse esleme yenilenmeli`() {
        ready()
        m.connect(PC)
        m.onLink(PC, true)
        m.onConnection(PC, false)
        assertEquals(HidNotice.refused, p.state.notice)
        m.onLink(PC, false)
        // Kapalı bilgisayar: ulaşılamadı. Başka aygıtın bağlantısı sayılmaz.
        m.connect(PC)
        m.onLink(OTHER, true)
        m.onConnection(PC, false)
        assertEquals(HidNotice.connectFailed, p.state.notice)
        // Telsiz bağlantısı denemeden önce de durabilir (ses gibi); yanıt hiç gelmese de anlaşılır.
        m.onLink(PC, true)
        m.connect(PC)
        p.pass(HidMachine.CONNECT_MS)
        assertEquals(HidNotice.refused, p.state.notice)
        m.connect(PC)
        assertNull(p.state.notice)
        link()
        m.onConnection(PC, false)
        assertEquals(HidNotice.lost, p.state.notice)
    }

    @Test fun `kendiliginden baglanan onaysiz girdi almaz`() {
        ready()
        link()
        assertEquals(HidPhase.ready, phase)
        assertEquals(PC, p.state.pending?.address)
        assertFalse(m.send(1, byteArrayOf(5)))
        m.answer(false)
        assertEquals("disconnect $PC", p.log.last())
        m.onConnection(PC, false)
        assertNull(p.state.pending)
        link()
        m.answer(true)
        assertEquals(HidPhase.connected, phase)
        assertFalse("connect $PC" in p.log)
    }

    @Test fun `son secilen bilgisayar baglaninca sorulmaz, baskasi bagliyken kesilir`() {
        ready(known = PC)
        link()
        assertEquals(HidPhase.connected, phase)
        link(OTHER)
        assertEquals("disconnect $OTHER", p.log.last())
        assertNull(p.state.pending)
    }

    @Test fun `baglantiyi kesmeden once birakir`() {
        live()
        m.disconnect()
        assertEquals(releases, p.log)
        assertFalse(m.send(1, byteArrayOf(5)))
        p.pass(HidMachine.RELEASE_MS)
        assertEquals(releases + "disconnect $PC", p.log)
        assertEquals(HidPhase.ready to null, phase to p.state.notice)
        m.onConnection(PC, false)
        assertNull(p.state.notice)
    }

    @Test fun `kullanici kestikten sonra kendiliginden baglanirsa sorulur`() {
        live()
        m.disconnect()
        p.pass(HidMachine.RELEASE_MS)
        m.onConnection(PC, false)
        link()
        assertEquals(HidPhase.ready, phase)
        assertEquals(PC, p.state.pending?.address)
        assertFalse(m.send(1, byteArrayOf(5)))
    }

    @Test fun `baska bilgisayara gecerken eskisini birakir`() {
        live()
        m.connect(OTHER)
        assertEquals(HidPhase.connecting, phase)
        p.pass(HidMachine.RELEASE_MS)
        assertEquals(releases + "disconnect $PC", p.log) // önce eskisi kopar
        m.onConnection(PC, false)
        assertEquals(releases + "disconnect $PC" + "connect $OTHER", p.log)
        assertEquals(HidPhase.connecting to null, phase to p.state.notice)
        link(OTHER)
        assertEquals(HidPhase.connected, phase)
    }

    @Test fun `eskisinin koptugu haberi gelmezse de yenisine baglanir`() {
        live()
        m.connect(OTHER)
        p.pass(HidMachine.RELEASE_MS + HidMachine.CUT_MS)
        assertEquals("connect $OTHER", p.log.last())
    }

    @Test fun `onay bekleyen varken baskasi secilirse once o kopar`() {
        ready()
        link()
        p.log.clear()
        m.connect(OTHER)
        assertEquals(listOf("disconnect $PC"), p.log)
        m.onConnection(PC, false)
        assertEquals("connect $OTHER", p.log.last())
    }

    @Test fun `kesip hemen yeniden baglanma eski baglantiya guvenmez`() {
        live()
        m.disconnect()
        m.connect(PC)
        assertEquals(HidPhase.connecting, phase)
        p.pass(HidMachine.RELEASE_MS)
        m.onConnection(PC, false)
        assertEquals("connect $PC", p.log.last())
        assertEquals(HidPhase.connecting to null, phase to p.state.notice)
    }

    @Test fun `birakinca rapor sorgusu bos doner, fare hareketi yinelenmez`() {
        live()
        m.send(2, byteArrayOf(1, 9))
        assertArrayEquals(byteArrayOf(1, 0), m.report(PC, 2))
        m.send(1, byteArrayOf(5))
        m.onHidden()
        assertArrayEquals(byteArrayOf(0), m.report(PC, 1))
        m.onVisible()
        assertArrayEquals(byteArrayOf(0, 0), m.report(PC, 2))
    }

    @Test fun `bluetooth acilinca eski profil nesnesine guvenilmez`() {
        live()
        p.radio = false
        m.onRadio(false)
        assertEquals("closeProfile", p.log.last())
        p.radio = true
        p.registerOk = false // eski nesneyle kayıt tutmazdı
        m.onRadio(true)
        assertEquals("profile", p.log.last())
        assertEquals(HidPhase.starting, phase)
        p.registerOk = true
        m.onProfile()
        m.onRegistered(true)
        assertEquals(HidPhase.ready, phase)
    }

    @Test fun `onay beklerken gelen caps lock isigi kabulden sonra gecerlidir`() {
        ready()
        link()
        m.onLeds(PC, 2)
        assertFalse(p.state.capsLock)
        m.answer(true)
        assertTrue(p.state.capsLock)
    }

    @Test fun `istenirse arkada bagli kalir, tuslar birakilir`() {
        live()
        m.background = true
        p.held = true
        m.onHidden()
        assertEquals(releases, p.log)
        p.pass(60_000)
        assertFalse("unregister" in p.log)
        assertEquals(HidPhase.connected, phase)
        p.log.clear()
        m.tap(1, byteArrayOf(5))
        p.pass(HidMachine.TAP_MS)
        assertEquals(listOf("send $PC 1 5", "send $PC 1 0"), p.log)
        m.onVisible()
        assertEquals(HidPhase.connected, phase)
        assertFalse("register" in p.log)
    }

    @Test fun `servis calismiyorsa arkada kalinmaz`() {
        live()
        m.background = true
        m.onHidden()
        p.pass(1000)
        assertTrue("unregister" in p.log)
    }

    @Test fun `arkada kopunca kayit silinir, donunce yeniden baglanir`() {
        live()
        m.background = true
        p.held = true
        m.onHidden()
        m.onConnection(PC, false)
        p.pass(HidMachine.RELEASE_MS)
        assertTrue("unregister" in p.log)
        m.onRegistered(false)
        p.log.clear()
        p.pass(60_000)
        assertFalse("register" in p.log)
        m.onVisible()
        assertTrue("register" in p.log)
        m.onRegistered(true)
        assertTrue("connect $PC" in p.log)
    }

    @Test fun `bildirimden kesince donuste baglanilmaz`() {
        live()
        m.background = true
        p.held = true
        m.onHidden()
        m.disconnect()
        p.pass(1000)
        assertTrue("disconnect $PC" in p.log)
        assertTrue("unregister" in p.log)
        m.onRegistered(false)
        m.onVisible()
        m.onRegistered(true)
        assertFalse("connect $PC" in p.log)
    }

    @Test fun `arkadayken bluetooth kapanirsa ve sayfa kapanirsa birakilir`() {
        live()
        m.background = true
        p.held = true
        m.onHidden()
        p.radio = false
        m.onRadio(false)
        p.radio = true
        p.log.clear()
        m.onRadio(true)
        p.pass(1000)
        assertFalse("register" in p.log || "profile" in p.log)
        m.close()
        m.onVisible()
        assertFalse("register" in p.log || "profile" in p.log)
    }

    @Test fun `arka planda birakir ve kaydi siler, donunce ayni bilgisayara baglanir`() {
        live()
        m.onHidden()
        assertEquals(releases, p.log)
        assertEquals(HidPhase.starting, phase)
        assertFalse(m.send(1, byteArrayOf(5)))
        p.pass(HidMachine.RELEASE_MS)
        assertEquals("unregister", p.log.last())
        m.onRegistered(false)
        p.log.clear()
        m.onVisible()
        assertEquals(listOf("register"), p.log)
        m.onRegistered(true)
        assertEquals("connect $PC", p.log.last())
        assertEquals(HidPhase.connecting, phase)
        link()
        assertEquals(HidPhase.connected, phase)
    }

    @Test fun `hemen donulurse kayit ve baglanti surer`() {
        live()
        m.onHidden()
        m.onVisible()
        p.pass(5000)
        assertEquals(releases, p.log)
        assertEquals(HidPhase.connected, phase)
        assertTrue(m.send(1, byteArrayOf(5)))
        p.log.clear()
        m.onRegistered(false)
        m.onRegistered(true)
        assertEquals(listOf("register"), p.log) // eski dönüş isteği kalmaz
    }

    @Test fun `baglanirken gidip hemen donulurse yeniden baglanir`() {
        ready()
        m.connect(PC)
        m.onHidden()
        p.log.clear()
        m.onVisible()
        assertEquals(listOf("connect $PC"), p.log)
        assertEquals(HidPhase.connecting, phase)
    }

    @Test fun `silinme yaniti gelmeden yeniden kaydolunmaz`() {
        live()
        m.onHidden()
        p.pass(HidMachine.RELEASE_MS)
        m.onVisible()
        assertEquals("unregister", p.log.last())
        m.onRegistered(false)
        assertEquals("register", p.log.last())
        p.pass(HidMachine.LEAVE_MS)
        assertEquals(1, p.log.count { it == "register" })
    }

    @Test fun `silinme yaniti hic gelmezse de surer`() {
        live()
        m.onHidden()
        p.pass(HidMachine.RELEASE_MS)
        m.onVisible()
        p.pass(HidMachine.LEAVE_MS)
        assertEquals("register", p.log.last())
    }

    @Test fun `sistem kaydi kendisi silerse donuste yeniden kaydolur`() {
        live()
        m.onHidden()
        p.connected.clear()
        m.onRegistered(false)
        p.pass(5000)
        assertFalse("unregister" in p.log)
        m.onVisible()
        m.onRegistered(true)
        assertEquals("connect $PC", p.log.last())
    }

    @Test fun `sayfa kapaninca birakir, kaydi siler, geri donuste acilmaz`() {
        live()
        m.close()
        assertEquals(HidState(), p.state)
        p.pass(HidMachine.RELEASE_MS)
        assertEquals(releases + "unregister", p.log)
        m.onRegistered(false)
        m.onHidden(); m.onVisible()
        assertEquals("unregister", p.log.last())
        m.open(IDLE, PC)
        assertEquals("register", p.log.last())
        m.onRegistered(true)
        assertEquals(HidPhase.ready, phase) // kendiliğinden bağlanmaz
    }

    @Test fun `baglanirken sayfa kapanirsa istek birakilir`() {
        ready()
        m.connect(PC)
        p.log.clear()
        m.close()
        p.pass(HidMachine.CONNECT_MS)
        assertEquals(listOf("disconnect $PC", "unregister"), p.log)
    }

    @Test fun `bluetooth kapaninca baglanti gider, acilinca yeniden kaydolur`() {
        live()
        p.radio = false
        m.onRadio(false)
        assertEquals(HidPhase.off to HidNotice.lost, phase to p.state.notice)
        m.onProfileLost()
        p.radio = true
        m.onRadio(true)
        assertEquals("profile", p.log.last())
        m.onProfile()
        m.onRegistered(true)
        assertEquals(HidPhase.ready, phase)
    }

    @Test fun `caps lock isigi yalniz bagli bilgisayardan`() {
        live()
        m.onLeds(OTHER, 2)
        assertFalse(p.state.capsLock)
        m.onLeds(PC, 3)
        assertTrue(p.state.capsLock)
        m.onConnection(PC, false)
        assertFalse(p.state.capsLock)
    }
}

package io.rcontrol.agent.btinput

/** Telefonla eşlenmiş aygıt. */
data class HidHost(val address: String, val name: String, val computer: Boolean)

/** Adlar Dart `BtPhase` ile aynıdır. */
enum class HidPhase { starting, unsupported, permission, off, failed, ready, connecting, connected }

/** Adlar Dart `BtNotice` ile aynıdır. */
enum class HidNotice {
    connectFailed,

    /**
     * Bilgisayara ulaşıldı ama klavye kanalı kurulmadı: eşleme telefon klavye olarak kayıtlı
     * değilken yapılmış, Windows onu klavyesiz kaydetmiştir. Çaresi sayfa açıkken yeniden eşlemek.
     */
    refused,
    lost,
}

data class HidState(
    val phase: HidPhase = HidPhase.starting,
    val hosts: List<HidHost> = emptyList(),
    val host: HidHost? = null,
    val pending: HidHost? = null,
    val notice: HidNotice? = null,
    val capsLock: Boolean = false,
)

/** Android'in Bluetooth HID Device profili; çağrılar ana iş parçacığındadır. */
interface HidPort {
    /** Telefonda Bluetooth var. */
    val present: Boolean
    fun permitted(): Boolean
    fun askPermission()
    fun enabled(): Boolean

    /** Profili ister; yanıt [HidMachine.onProfile]. Profil yoksa false. */
    fun openProfile(): Boolean

    /** Profili bırakır; eski nesnenin geç yanıtı artık gelmez. */
    fun closeProfile()

    /** Yanıt [HidMachine.onRegistered]. */
    fun register(): Boolean
    fun unregister()
    fun hosts(): List<HidHost>
    fun isConnected(address: String): Boolean
    fun connect(address: String): Boolean
    fun disconnect(address: String)
    fun send(address: String, id: Int, report: ByteArray): Boolean

    /** [block]'u sonra çalıştırır; dönen işlev iptal eder. */
    fun after(ms: Long, block: () -> Unit): () -> Unit
    fun changed(state: HidState)

    /** Uygulama arkadayken Android'in kaydı silmesini önleyen servis çalışıyor (ADR-0092). */
    fun holding(): Boolean
}

/**
 * Bluetooth klavye, fare ve kolun ömrü (ADR-0041): izin, kayıt, bağlanma, arka plan ve bırakma.
 * Kayıt sayfa açık ve uygulama görünürken durur; [background] açıksa bağlıyken arkada da kalır. Girdi yalnız kullanıcının seçtiği
 * bilgisayara gider; ondan ayrılırken önce boş raporlar yollanır.
 */
class HidMachine(private val port: HidPort) {
    companion object {
        const val PROFILE_MS = 5000L
        const val REGISTER_MS = 5000L
        const val CONNECT_MS = 20_000L

        /** Boş raporların telsizden çıkması için kesmeden önce beklenen süre. */
        const val RELEASE_MS = 200L

        /** Silinen kaydın yanıtı gelmezse yeniden kayıt bu kadar bekler. */
        const val LEAVE_MS = 1000L

        /** Kesilen bilgisayarın koptuğu haberi gelmezse yenisine bu kadar sonra bağlanılır. */
        const val CUT_MS = 2000L
        private const val CAPS_BIT = 2

        /** Bildirimden basılan tuşun bırakılmasına kadar geçen süre. */
        const val TAP_MS = 40L

        /** Farenin rapor kimliği: hareketi görelidir, yinelenmez. */
        private const val MOUSE_ID = 2
    }

    private enum class Link { NONE, CONNECTING, CONNECTED }

    private var idle: Map<Int, ByteArray> = emptyMap()
    private val last = mutableMapOf<Int, ByteArray>()
    private var opened = false
    private var visible = false

    /** "Arka planda bağlı kal" seçili. */
    var background = false

    /** Uygulama arkada, bağlantı sürüyor. */
    private var parked = false

    private var profile = false
    private var profileMissing = false
    private var requested = false
    private var registered = false
    private var leaving = false
    private var failed = false
    private var retried = false

    private var selected: String? = null

    /** [selected] kendiliğinden bağlanırsa sorulmaz; kullanıcı bağlantıyı kesince biter. */
    private var trusted = false
    private var link = Link.NONE
    private var pending: String? = null
    private var resume: String? = null
    private var notice: HidNotice? = null

    /** Telsiz bağlantısı duran aygıtlar; hangi hizmet için olduğu bilinmez. */
    private val reachable = mutableSetOf<String>()

    /** Süren denemede seçili bilgisayara ulaşıldı. */
    private var reached = false

    /** Caps Lock ışığı yanan bilgisayarlar; onay bekleyenin ışığı da izlenir. */
    private val capsOn = mutableSetOf<String>()

    /** Kesilmekte olan bilgisayarlar ve bekleyen zamanlayıcıları. */
    private val cutting = mutableMapOf<String, () -> Unit>()

    /** Kesilme bitince bağlanılacak bilgisayar. */
    private var next: String? = null

    private var cancelStart: (() -> Unit)? = null
    private var cancelConnect: (() -> Unit)? = null
    private var cancelLeave: (() -> Unit)? = null
    private var cancelRelease: (() -> Unit)? = null

    private val active get() = opened && (visible || parked)

    // --- arayüz ---

    fun open(idle: Map<Int, ByteArray>, known: String?) {
        this.idle = idle
        opened = true
        failed = false
        retried = false
        profileMissing = false
        notice = null
        if (link == Link.NONE) selected = known
        trusted = true
        if (port.present && !port.permitted()) port.askPermission()
        step()
    }

    /** Sayfa kapandı: bırakır, keser, kaydı siler. */
    fun close() {
        if (!opened) return
        opened = false
        parked = false
        resume = null
        leave()
        port.changed(HidState())
    }

    fun onVisible() {
        visible = true
        parked = false
        retried = false
        step()
        // Kayıt daha silinmeden dönüldü: kopan ya da yarım kalan bağlantı yeniden kurulur.
        if (active && registered) {
            val to = resume
            resume = null
            if (to != null && link == Link.NONE) connect(to)
        }
    }

    fun onHidden() {
        if (!visible) return
        visible = false
        if (!opened) return
        if (background && link == Link.CONNECTED && port.holding()) {
            parked = true
            release()
            return emit()
        }
        if (link != Link.NONE) resume = selected
        leave()
        emit()
    }

    /** İzin, eşleme ya da ayar değişmiş olabilir. */
    fun refresh() = step()

    fun retry() {
        failed = false
        retried = false
        profileMissing = false
        step()
    }

    fun connect(address: String) {
        if (!active || !registered || leaving) return
        if (link != Link.NONE) {
            if (address == selected) return
            drop()
        }
        val other = pending
        pending = null
        if (other != null && other != address) cut(other, 0)
        selected = address
        trusted = true
        notice = null
        link = Link.CONNECTING
        reached = address in reachable
        cancelConnect = port.after(CONNECT_MS) {
            port.disconnect(address)
            fail(HidNotice.connectFailed)
        }
        if (cutting.isEmpty()) begin(address) else next = address
        emit()
    }

    private fun begin(address: String) {
        if (port.isConnected(address)) {
            connected()
        } else if (!port.connect(address)) {
            fail(HidNotice.connectFailed)
        }
    }

    /** Bilgisayarı [wait] ms sonra keser: boş raporların telsizden çıkması için. */
    private fun cut(address: String, wait: Long) {
        if (address in cutting) return
        fun now() {
            cutting[address] = port.after(CUT_MS) { cutDone(address) }
            port.disconnect(address)
        }
        if (wait == 0L) now() else cutting[address] = port.after(wait, ::now)
    }

    private fun cutDone(address: String) {
        cutting.remove(address)?.invoke()
        if (cutting.isNotEmpty()) return
        next?.let {
            next = null
            begin(it)
        }
        emit()
    }

    fun disconnect() {
        drop()
        trusted = false
        resume = null
        notice = null
        emit()
    }

    /** Kendiliğinden bağlanan bilgisayar için kullanıcının kararı. */
    fun answer(accept: Boolean) {
        val p = pending ?: return
        if (accept) return connect(p)
        pending = null
        cut(p, 0)
        emit()
    }

    fun send(id: Int, report: ByteArray): Boolean {
        val to = selected
        if (!active || link != Link.CONNECTED || to == null || id !in idle) return false
        val ok = port.send(to, id, report)
        if (ok) last[id] = if (id == MOUSE_ID) report.copyOf(1).copyOf(report.size) else report
        return ok
    }

    /** Bir tuşa basıp bırakır; bildirimdeki düğmeler. */
    fun tap(id: Int, report: ByteArray) {
        if (send(id, report)) port.after(TAP_MS) { idle[id]?.let { send(id, it) } }
    }

    /** Arkadayken bağlantı bittiyse kayıt da silinir: dinleyen bir sayfa yoktur. */
    private fun unpark() {
        if (!parked || link == Link.CONNECTED) return
        parked = false
        if (notice == HidNotice.lost) resume = selected
        leave()
    }

    /** Bilgisayar raporu kendisi isterse son durum; seçili olmayan yalnız boş rapor görür. */
    fun report(address: String, id: Int): ByteArray? =
        (if (address == selected && link == Link.CONNECTED) last[id] else null) ?: idle[id]

    // --- Android'den ---

    fun onProfile() {
        cancelStart?.invoke()
        profile = true
        profileMissing = false
        step()
    }

    /** Bluetooth hizmeti kapandı; kayıt da gitti. */
    fun onProfileLost() {
        profile = false
        lostAll()
        step()
    }

    fun onRadio(on: Boolean) {
        if (!on) {
            // Eski profil nesnesi açılışta hemen çalışmayabilir: yenisi istenir.
            profile = false
            profileMissing = false
            failed = false
            retried = false
            port.closeProfile()
            reachable.clear()
            lostAll()
        }
        step()
    }

    fun onRegistered(on: Boolean) {
        if (on) {
            if (leaving || !requested) return
            cancelStart?.invoke()
            registered = true
            resume?.let {
                resume = null
                return connect(it)
            }
            return step()
        }
        if (leaving) return left()
        if (!requested) return
        lostAll()
        // Dönüşte eski kaydın silinme haberi gecikebilir: bir kez yeniden denenir.
        if (active && retried) failed = true
        retried = true
        step()
    }

    fun onConnection(address: String, on: Boolean) {
        if (!on) {
            capsOn -= address
            if (address in cutting) return cutDone(address)
            if (address == pending) pending = null
            if (address == selected && link != Link.NONE) {
                fail(if (link == Link.CONNECTED) HidNotice.lost else HidNotice.connectFailed)
            }
            return emit()
        }
        if (address in cutting) return
        when {
            !active || leaving -> port.disconnect(address)
            address == selected && (trusted || link != Link.NONE) -> connected()
            link != Link.NONE -> port.disconnect(address)
            else -> pending = address
        }
        emit()
    }

    /** Aygıtla telsiz bağlantısı kuruldu ya da bitti; klavye kanalı bundan sonra kurulur. */
    fun onLink(address: String, on: Boolean) {
        if (on) reachable += address else reachable -= address
        if (on && address == selected && link == Link.CONNECTING) reached = true
    }

    /** Bilgisayarın klavye ışıkları. */
    fun onLeds(address: String, bits: Int) {
        if (bits and CAPS_BIT != 0) capsOn += address else capsOn -= address
        emit()
    }

    // --- iç ---

    private fun step() {
        unpark()
        if (active) {
            cancelRelease?.invoke()
            cancelRelease = null
            advance()
        }
        emit()
    }

    private fun advance() {
        if (!port.present || !port.permitted() || !port.enabled()) return
        if (failed || profileMissing || leaving || requested) return
        if (!profile) {
            cancelStart?.invoke()
            if (!port.openProfile()) {
                profileMissing = true
            } else if (!profile) {
                cancelStart = port.after(PROFILE_MS) {
                    profileMissing = true
                    emit()
                }
            }
            return
        }
        requested = true
        cancelStart?.invoke()
        cancelStart = port.after(REGISTER_MS) {
            port.unregister()
            lostAll()
            failed = true
            emit()
        }
        if (!port.register()) {
            lostAll()
            failed = true
        }
    }

    private fun connected() {
        cancelConnect?.invoke()
        link = Link.CONNECTED
        pending = null
        notice = null
        last.clear()
    }

    private fun fail(why: HidNotice) {
        cancelConnect?.invoke()
        link = Link.NONE
        last.clear()
        notice = if (why == HidNotice.connectFailed && reached) HidNotice.refused else why
        emit()
    }

    /** Boş raporlar; bağlantı kesilmeden hemen önce. */
    private fun release() {
        val to = selected ?: return
        if (link == Link.CONNECTED) idle.forEach { (id, r) -> port.send(to, id, r) }
        last.clear()
    }

    /** Seçili bilgisayardan ayrılır. */
    private fun drop() {
        val to = selected
        if (link == Link.NONE || to == null) return
        release()
        cancelConnect?.invoke()
        next = null
        val was = link
        link = Link.NONE
        if (was == Link.CONNECTED) cut(to, RELEASE_MS) else if (to !in cutting) port.disconnect(to)
    }

    /** Bırakır ve kısa süre sonra kaydı siler; arada dönülürse kayıt sürer. */
    private fun leave() {
        release()
        cancelConnect?.invoke()
        cancelStart?.invoke()
        cancelRelease?.invoke()
        pending?.let(port::disconnect)
        pending = null
        next = null
        if (link == Link.CONNECTING) {
            selected?.let(port::disconnect)
            link = Link.NONE
        }
        if (requested && !registered) return unregister()
        if (requested) cancelRelease = port.after(RELEASE_MS, ::unregister)
    }

    private fun unregister() {
        cancelRelease = null
        if (!requested) return
        leaving = true
        lostAll()
        cancelLeave = port.after(LEAVE_MS, ::left)
        port.unregister()
        emit()
    }

    private fun left() {
        cancelLeave?.invoke()
        leaving = false
        step()
    }

    private fun lostAll() {
        cancelStart?.invoke()
        cancelConnect?.invoke()
        if (link == Link.CONNECTED && active) notice = HidNotice.lost
        requested = false
        registered = false
        link = Link.NONE
        pending = null
        next = null
        cutting.values.forEach { it() }
        cutting.clear()
        capsOn.clear()
        last.clear()
    }

    private fun phase() = when {
        !port.present || profileMissing -> HidPhase.unsupported
        !port.permitted() -> HidPhase.permission
        !port.enabled() -> HidPhase.off
        failed -> HidPhase.failed
        !active || !registered -> HidPhase.starting
        link == Link.CONNECTING -> HidPhase.connecting
        link == Link.CONNECTED -> HidPhase.connected
        else -> HidPhase.ready
    }

    private fun emit() {
        unpark()
        if (!opened) return
        val hosts = if (port.present && port.permitted() && port.enabled()) port.hosts() else emptyList()
        fun host(address: String?) =
            address?.let { a -> hosts.firstOrNull { it.address == a } ?: HidHost(a, "", false) }
        val caps = link == Link.CONNECTED && selected in capsOn
        port.changed(
            HidState(phase(), hosts, hosts.firstOrNull { it.address == selected }, host(pending), notice, caps),
        )
    }
}

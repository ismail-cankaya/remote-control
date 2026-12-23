package io.rcontrol.agent.testagent

import io.rcontrol.agent.AgentCore
import io.rcontrol.agent.camera.CameraConfig
import io.rcontrol.agent.fs.Root
import io.rcontrol.agent.identity.FileKeyMaterial
import io.rcontrol.agent.identity.Identity
import io.rcontrol.agent.pairing.PairingSession
import io.rcontrol.agent.transfer.ActivityTracker
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import java.net.Inet4Address
import java.net.NetworkInterface
import java.nio.file.Files
import java.nio.file.Path
import java.security.SecureRandom
import java.util.HexFormat
import java.util.UUID
import kotlin.system.exitProcess

/**
 * JVM test ajanı: Go `rc-testagent` ile aynı bayraklar ve aynı hazır satırı. Android ajanının
 * çekirdeğini sahte platformla çalıştırır; stdin kapanınca durur. Yalnız testler içindir.
 */
fun main(args: Array<String>) {
    // Hazır satırı ve günlükler UTF-8 (Dart testleri UTF-8 okur; Windows varsayılanı değil).
    System.setOut(java.io.PrintStream(java.io.FileOutputStream(java.io.FileDescriptor.out), true, Charsets.UTF_8))
    System.setErr(java.io.PrintStream(java.io.FileOutputStream(java.io.FileDescriptor.err), true, Charsets.UTF_8))
    val opts = parseArgs(args)
    val dataDir = Path.of(opts["data"] ?: run {
        System.err.println("--data gerekli")
        exitProcess(2)
    }).toAbsolutePath()
    Files.createDirectories(dataDir)
    val host = opts["host"] ?: "127.0.0.1"
    val fsRoot = opts["fs-root"]?.let { Path.of(it).toRealPath() }

    val key = FileKeyMaterial.loadOrCreate(dataDir, "rc-testagent-jvm")
    val idFile = dataDir.resolve("device-id")
    if (!Files.exists(idFile)) Files.writeString(idFile, UUID.randomUUID().toString())
    val identity = Identity(Files.readString(idFile).trim(), "JVM Test Ajanı", appVersion = "0.4.0-test")

    val random = SecureRandom()
    val platform = FakePlatform(identity, allFiles = fsRoot != null)
    val noWake = object : ActivityTracker {
        override fun begin() = AutoCloseable {}
    }
    val hostIp = if (host == "0.0.0.0") lanIPv4() else host
    val core = AgentCore(
        dataDir = dataDir,
        key = key,
        platform = platform,
        roots = { listOfNotNull(fsRoot?.let { Root(it.toString(), "Test kökü", "drive", it.toFile().totalSpace, it.toFile().usableSpace) }) },
        activity = noWake,
        host = host,
        port = opts["port"]?.toInt() ?: 0,
        hostIp = { hostIp },
        random = random,
        screen = if (opts["screen-fake"] != null) FakeScreenPort() else null,
        camera = if (opts["camera-fake"] != null) FakeCameraPort() else null,
    )
    val session = core.session
    val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    runBlocking {
        val port = core.start()
        val adminToken = PairingSession.encode(ByteArray(32).also(random::nextBytes))
        val adminServer = LocalAdminServer(core.admin, opts["admin-port"]?.toInt() ?: 0, adminToken)
        val adminPort = adminServer.start()

        val offer = session.start()
        println(buildJsonObject {
            put("port", JsonPrimitive(port))
            put("adminPort", JsonPrimitive(adminPort))
            put("fingerprint", JsonPrimitive(HexFormat.of().formatHex(key.fingerprint)))
            put("deviceId", JsonPrimitive(identity.deviceId))
            put("deviceName", JsonPrimitive(identity.deviceName))
            put("code", JsonPrimitive(offer.code))
            put("qrSecret", JsonPrimitive(offer.qrSecret))
            put("adminToken", JsonPrimitive(adminToken))
        })
        System.out.flush()

        if ("auto-approve" in opts) {
            // SAS gösterilene kadar decide hata verir; PC adına onaylar.
            scope.launch {
                while (true) {
                    runCatching { session.decide(true) }
                    delay(50)
                }
            }
        }
        // Telefondaki "Kamerayı başlat" yerine: CAMERA_CLIENT eşleşince kamera ona açılır.
        core.camera?.let { cam ->
            scope.launch {
                while (core.store.list().none { it.clientId == CAMERA_CLIENT }) delay(50)
                cam.enable(CAMERA_CLIENT, CameraConfig())
            }
        }
        // stdin kapanınca dur.
        kotlinx.coroutines.withContext(Dispatchers.IO) { while (System.`in`.read() != -1) Unit }
        adminServer.stop()
        core.stop()
    }
    exitProcess(0)
}

/** `--camera-fake`: kamerayı görecek kumandanın kimliği. */
private const val CAMERA_CLIENT = "interop-camera"

private fun parseArgs(args: Array<String>): Map<String, String> {
    val out = mutableMapOf<String, String>()
    var i = 0
    while (i < args.size) {
        val a = args[i].removePrefix("--")
        if (a == "auto-approve" || a == "mdns" || a == "screen-fake" || a == "camera-fake") {
            out[a] = "true"
            i++
        } else {
            out[a] = args.getOrNull(i + 1) ?: error("--$a değer ister")
            i += 2
        }
    }
    return out
}

private fun lanIPv4(): String = NetworkInterface.getNetworkInterfaces().asSequence()
    .filter { it.isUp && !it.isLoopback }
    .flatMap { it.inetAddresses.asSequence() }
    .firstOrNull { it is Inet4Address && it.isSiteLocalAddress }?.hostAddress ?: "127.0.0.1"

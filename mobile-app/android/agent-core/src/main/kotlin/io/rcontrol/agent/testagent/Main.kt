package io.rcontrol.agent.testagent

import io.rcontrol.agent.device.DeviceRouter
import io.rcontrol.agent.fs.FsOps
import io.rcontrol.agent.fs.FsRouter
import io.rcontrol.agent.fs.Root
import io.rcontrol.agent.identity.FileKeyMaterial
import io.rcontrol.agent.identity.Identity
import io.rcontrol.agent.pairing.AdminApi
import io.rcontrol.agent.pairing.JsonFilePairedStore
import io.rcontrol.agent.pairing.PairingRouter
import io.rcontrol.agent.pairing.PairingSession
import io.rcontrol.agent.pairing.clientIdForToken
import io.rcontrol.agent.server.AgentServer
import io.rcontrol.agent.server.HelloHandler
import io.rcontrol.agent.server.ServerConfig
import io.rcontrol.agent.transfer.ActivityTracker
import io.rcontrol.agent.transfer.FilesHandler
import io.rcontrol.agent.transfer.UploadIndex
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
import java.time.Instant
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
    val store = JsonFilePairedStore(dataDir.resolve("paired.json"))
    val session = PairingSession(key.fingerprint, Instant::now, random)
    val platform = FakePlatform(identity, allFiles = fsRoot != null)
    val fs = FsOps(
        forbidden = listOf(dataDir),
        roots = { listOfNotNull(fsRoot?.let { Root(it.toString(), "Test kökü", "drive", it.toFile().totalSpace, it.toFile().usableSpace) }) },
    )
    val device = DeviceRouter(platform, FsRouter(fs, { platform.permissions().allFiles }))
    val router = PairingRouter(session, store, { identity }, Instant::now, device)
    val noWake = object : ActivityTracker {
        override fun begin() = AutoCloseable {}
    }
    val files = FilesHandler(fs, store, UploadIndex(dataDir.resolve("uploads.json")), noWake)
    val server = AgentServer(
        ServerConfig(host, opts["port"]?.toInt() ?: 0),
        key,
        HelloHandler({ identity }, store::clientIdForToken),
        router,
        files,
    )
    store.addRevokeListener(server::closeClient)
    val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    runBlocking {
        val port = server.start()
        val hostIp = if (host == "0.0.0.0") lanIPv4() else host
        val admin = AdminApi(session, store, { identity }, key.fingerprint, { hostIp }, port)
        val adminToken = PairingSession.encode(ByteArray(32).also(random::nextBytes))
        val adminServer = LocalAdminServer(admin, opts["admin-port"]?.toInt() ?: 0, adminToken)
        val adminPort = adminServer.start()
        scope.launch { device.broadcastCapabilityChanges { server.connections } }
        files.cleanup()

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
        // stdin kapanınca dur.
        kotlinx.coroutines.withContext(Dispatchers.IO) { while (System.`in`.read() != -1) Unit }
        adminServer.stop()
        server.stop()
    }
    exitProcess(0)
}

private fun parseArgs(args: Array<String>): Map<String, String> {
    val out = mutableMapOf<String, String>()
    var i = 0
    while (i < args.size) {
        val a = args[i].removePrefix("--")
        if (a == "auto-approve" || a == "mdns") {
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

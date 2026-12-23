package io.rcontrol.agent

import io.rcontrol.agent.fs.Root
import io.rcontrol.agent.identity.FileKeyMaterial
import io.rcontrol.agent.identity.Identity
import io.rcontrol.agent.protocol.ErrorCodes
import io.rcontrol.agent.pairing.PairedClient
import io.rcontrol.agent.server.RpcException
import io.rcontrol.agent.server.TestWs
import io.rcontrol.agent.server.pinnedClient
import io.rcontrol.agent.testagent.FakePlatform
import io.rcontrol.agent.transfer.RefCountedActivity
import kotlinx.coroutines.runBlocking
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.assertThrows
import org.junit.jupiter.api.io.TempDir
import java.nio.file.Files
import java.nio.file.Path
import java.time.Instant

class AgentCoreTest {
    @TempDir
    lateinit var tmp: Path

    @Test
    fun `data dir is forbidden and core starts`() = runBlocking {
        val data = tmp.resolve("RemoteControl")
        val files = Files.createDirectories(tmp.resolve("files"))
        val core = AgentCore(
            dataDir = data,
            key = FileKeyMaterial.loadOrCreate(data, "Test"),
            platform = FakePlatform(Identity("d", "Test", appVersion = "0"), allFiles = true),
            roots = { listOf(Root(files.toString(), "kök", "drive", 0, 0)) },
            activity = RefCountedActivity({}, {}),
            host = "127.0.0.1",
            port = 0,
            hostIp = { "127.0.0.1" },
        )
        try {
            assertTrue(core.start() > 0)
            val e = assertThrows<RpcException> { core.fs.list(data.toString(), false) }
            assertEquals(ErrorCodes.PERMISSION_DENIED, e.code)
            assertEquals(0, core.fs.list(files.toString(), false).entries.size)
            assertEquals(0, core.pairedCount.value)
        } finally {
            core.stop()
        }
    }

    @Test
    fun `Bluetooth kapısı yalnız kontrol kanalını kısıtlı verir`() = runBlocking {
        val key = FileKeyMaterial.loadOrCreate(tmp.resolve("k"), "Test")
        val core = AgentCore(
            dataDir = tmp.resolve("RemoteControl"),
            key = key,
            platform = FakePlatform(Identity("d", "Test", appVersion = "0"), allFiles = true),
            roots = { emptyList() },
            activity = RefCountedActivity({}, {}),
            host = "127.0.0.1",
            port = 0,
            hostIp = { "127.0.0.1" },
            bluetooth = true,
        )
        try {
            val lan = core.start()
            val bt = core.bluetoothPort
            assertTrue(bt > 0 && bt != lan)
            core.store.add(PairedClient("c1", "PC", "windows", Instant.now(), Instant.now()), "tok")
            val http = pinnedClient(key.fingerprint)
            fun status(port: Int) = http.newCall(
                okhttp3.Request.Builder().url("https://127.0.0.1:$port/files/x").build(),
            ).execute().use { it.code }
            assertEquals(403, status(bt))
            assertTrue(status(lan) != 403)

            fun open(port: Int) = TestWs(http, "wss://127.0.0.1:$port/ws").also { it.hello(token = "tok") }
            fun ask(ws: TestWs, m: String): String {
                ws.call(m)
                return ws.nextObject().toString()
            }
            val ws = open(bt)
            val caps = ask(ws, "device.capabilities")
            assertTrue("\"transport\":\"bluetooth\"" in caps && "\"fs.read\":\"transport_unsupported\"" in caps, caps)
            assertTrue("\"audio.volume\":\"available\"" in caps, caps)
            for (m in listOf("fs.roots", "screen.start", "clipboard.setImage")) {
                assertTrue("transport_unsupported" in ask(ws, m), m)
            }
            assertTrue("\"result\"" in ask(ws, "audio.get"))
            val wifi = ask(open(lan), "device.capabilities")
            assertTrue("\"transport\":\"lan\"" in wifi && "transport_unsupported" !in wifi, wifi)
            ws.call("audio.get", """{"x":"${"a".repeat(300_000)}"}""")
            ws.awaitClosed()
        } finally {
            core.stop()
        }
        Unit
    }
}

package io.rcontrol.agent

import io.rcontrol.agent.fs.Root
import io.rcontrol.agent.identity.FileKeyMaterial
import io.rcontrol.agent.identity.Identity
import io.rcontrol.agent.protocol.ErrorCodes
import io.rcontrol.agent.server.RpcException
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
}

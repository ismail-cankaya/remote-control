package io.rcontrol.agent.pairing

import io.rcontrol.agent.protocol.ErrorCodes
import io.rcontrol.agent.server.RpcException
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.assertThrows
import org.junit.jupiter.api.io.TempDir
import java.nio.file.Path
import java.time.Instant

/** Ajan kapalıyken "Bu cihaz" ekranı: eşleşmiş liste ve iptal dosyadan; eşleştirme yok. */
class OfflineAdminTest {
    @TempDir
    lateinit var dir: Path

    private val t = Instant.parse("2026-12-17T09:00:00Z")

    @Test
    fun `list and revoke work while agent is stopped`() {
        val store = JsonFilePairedStore(dir.resolve("paired.json")) { t }
        store.add(PairedClient("c1", "Masaüstü", "windows", t, t), "tok")
        val admin = OfflineAdmin(store)
        val list = admin.call("admin.devices.list", null).jsonObject["devices"]!!.jsonArray
        assertEquals("Masaüstü", list.single().jsonObject["name"]!!.jsonPrimitive.content)
        assertEquals("2026-12-17T09:00:00Z", list.single().jsonObject["pairedAt"]!!.jsonPrimitive.content)
        admin.call("admin.devices.revoke", JsonObject(mapOf("clientId" to JsonPrimitive("c1"))))
        assertTrue(store.list().isEmpty())
    }

    @Test
    fun `pairing needs a running agent`() {
        val admin = OfflineAdmin(JsonFilePairedStore(dir.resolve("paired.json")) { t })
        for (m in listOf("admin.pairing.start", "admin.pairing.cancel", "admin.pairing.decide")) {
            val e = assertThrows<RpcException> { admin.call(m, null) }
            assertEquals(ErrorCodes.UNAVAILABLE, e.code, m)
        }
    }
}

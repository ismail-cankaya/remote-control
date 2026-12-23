package io.rcontrol.agent.protocol

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.DynamicTest
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.TestFactory
import java.io.File

/** Ortak test vektörleri (protocol/vectors/README.md). */
class VectorsTest {
    private val root = File(System.getProperty("rc.vectors") ?: error("rc.vectors ayarlı değil"))

    private fun files(dir: String): List<File> =
        root.resolve(dir).listFiles { f -> f.name.endsWith(".json") }!!.sortedBy { it.name }

    private fun read(f: File): JsonObject = Json.parseToJsonElement(f.readText(Charsets.UTF_8)).jsonObject

    private fun kindOf(m: Message) = when (m) {
        is Request -> "request"
        is Response -> "response"
        is ErrorResponse -> "error"
        is Event -> "event"
    }

    @Test
    fun `vektör sayıları`() {
        assertEquals(54, files("valid").size)
        assertEquals(21, files("invalid").size)
    }

    @TestFactory
    fun valid() = files("valid").map { f ->
        DynamicTest.dynamicTest(f.name) {
            val v = read(f)
            val message = v["message"]!!
            val m = Codec.decode(message.toString())
            assertEquals(v["kind"]!!.jsonPrimitive.content, kindOf(m))
            val encoded = Codec.encode(m)
            assertEquals(v["canonical"] ?: message, Json.parseToJsonElement(encoded))
            assertEquals(m, Codec.decode(encoded))
        }
    }

    @TestFactory
    fun invalid() = files("invalid").map { f ->
        DynamicTest.dynamicTest(f.name) {
            val raw = read(f)["raw"]!!.jsonPrimitive.content
            val e = assertThrows(ProtocolException::class.java) { Codec.decode(raw) }
            assertEquals(ErrorCodes.INVALID_MESSAGE, e.code)
        }
    }

    @Test
    fun `kanonik çıktı Go ile aynı alan sırasında`() {
        assertEquals(
            """{"id":1,"method":"a.b","params":{}}""",
            Codec.encode(Request(1, "a.b", null)),
        )
        assertEquals("""{"event":"e","data":{}}""", Codec.encode(Event("e", null)))
        assertEquals(
            """{"id":2,"error":{"code":"internal","message":"x"}}""",
            Codec.encode(ErrorResponse(2, RpcError("internal", "x", null))),
        )
        assertEquals("""{"id":3,"result":null}""", Codec.encode(Response(3, kotlinx.serialization.json.JsonNull)))
    }

    @Test
    fun `kodlayıcı geçersiz mesajı reddeder`() {
        assertThrows(ProtocolException::class.java) { Codec.encode(Request(-1, "a", null)) }
        assertThrows(ProtocolException::class.java) { Codec.encode(Request(MAX_ID + 1, "a", null)) }
        assertThrows(ProtocolException::class.java) { Codec.encode(Request(1, "", null)) }
        assertThrows(ProtocolException::class.java) { Codec.encode(Event("", null)) }
        assertThrows(ProtocolException::class.java) { Codec.encode(ErrorResponse(1, RpcError("", "m"))) }
    }

    @Test
    fun `1 MiB üstü mesaj reddedilir`() {
        val big = buildJsonObject { put("id", JsonPrimitive(1)); put("result", JsonPrimitive("x".repeat(MAX_MESSAGE_BYTES))) }
        val e = assertThrows(ProtocolException::class.java) { Codec.decode(big.toString()) }
        assertEquals(ErrorCodes.INVALID_MESSAGE, e.code)
    }

    @Test
    fun `hata kodları §3 ile aynı`() {
        assertEquals(
            listOf(
                "invalid_message", "unknown_method", "invalid_params", "unauthorized", "permission_denied",
                "unsupported_version", "unavailable", "internal", "not_found", "conflict",
                "transport_unsupported", "too_large",
            ),
            ErrorCodes.ALL,
        )
    }
}

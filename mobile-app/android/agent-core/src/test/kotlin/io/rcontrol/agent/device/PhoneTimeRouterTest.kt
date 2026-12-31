package io.rcontrol.agent.device

import io.rcontrol.agent.protocol.Request
import io.rcontrol.agent.server.ConnectionContext
import io.rcontrol.agent.server.Router
import io.rcontrol.agent.server.RpcException
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.assertThrows
import java.time.Instant

class PhoneTimeRouterTest {
    private val log = mutableListOf<String>()
    private var ok = true
    private val port = object : PhoneTimePort {
        override var allowed = true
        override fun view() = JsonObject(mapOf("allowed" to JsonPrimitive(allowed)))
        override fun set(params: JsonObject) = ok.also { log += "set $params" }
        override fun give(minutes: Int) = ok.also { log += "give $minutes" }
        override fun free(on: Boolean) = ok.also { log += "free $on" }
        override fun apps() = listOf("a.b" to "Ders")
    }

    private fun ask(method: String, params: String = "{}", client: String? = "anne", guest: Instant? = null, p: PhoneTimePort? = port) = runBlocking {
        val c = ConnectionContext({ }, { }).apply { client?.let { markPaired(it, guest) } }
        PhoneTimeRouter(p, Router { _, _ -> JsonNull }).handle(c, Request(1, method, Json.parseToJsonElement(params).jsonObject))
    }

    private fun fails(code: String, method: String, params: String = "{}", client: String? = "anne", guest: Instant? = null) =
        assertEquals(code, assertThrows<RpcException> { ask(method, params, client, guest) }.code)

    @Test
    fun `istekler telefona geçer`() {
        val rule = """{"days":[60,60,60,60,60,0,0],"windows":[{"days":[1],"from":"09:00","to":"20:00"}],"closed":[6],"apps":["a.b"]}"""
        ask("balance.phone.set", rule)
        ask("balance.phone.give", """{"minutes":15}""")
        assertEquals("true", ask("balance.phone.free", """{"on":true}""").jsonObject["allowed"]!!.jsonPrimitive.content)
        assertEquals(listOf("set $rule", "give 15", "free true"), log)
        assertEquals("""{"apps":[{"id":"a.b","name":"Ders"}]}""", ask("balance.phone.apps").toString())
    }

    @Test
    fun `eşleşmemiş ve misafir giremez, kapalıyken değişmez`() {
        fails("unauthorized", "balance.phone.get", client = null)
        fails("unauthorized", "balance.phone.get", guest = Instant.MAX)
        port.allowed = false
        ask("balance.phone.get")
        fails("permission_denied", "balance.phone.give", """{"minutes":15}""")
        assertEquals(emptyList<String>(), log)
    }

    @Test
    fun `bozuk istek reddedilir`() {
        fails("invalid_params", "balance.phone.give")
        fails("unknown_method", "balance.phone.x")
        ok = false
        fails("invalid_params", "balance.phone.give", """{"minutes":15}""")
        fails("invalid_params", "balance.phone.set", """{"days":["x"]}""")
        assertEquals(JsonNull, ask("balance.phone.get", p = null))
        assertEquals(JsonNull, ask("lock.get"))
    }
}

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
        override fun set(days: List<Int>, from: Int, to: Int, apps: Set<String>) = ok.also { log += "set $days $from-$to $apps" }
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
        ask("balance.phone.set", """{"days":[60,60,60,60,60,0,0],"from":480,"to":1260,"apps":["a.b"]}""")
        ask("balance.phone.give", """{"minutes":15}""")
        assertEquals("true", ask("balance.phone.free", """{"on":true}""").jsonObject["allowed"]!!.jsonPrimitive.content)
        assertEquals(listOf("set [60, 60, 60, 60, 60, 0, 0] 480-1260 [a.b]", "give 15", "free true"), log)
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
        for (bad in listOf("{}", """{"days":["x"],"from":0,"to":0,"apps":[]}""", """{"days":[1],"from":0,"to":0,"apps":[1]}""", """{"days":[1],"to":0,"apps":[]}""")) {
            fails("invalid_params", "balance.phone.set", bad)
        }
        fails("invalid_params", "balance.phone.give")
        fails("unknown_method", "balance.phone.x")
        ok = false
        fails("invalid_params", "balance.phone.give", """{"minutes":15}""")
        assertEquals(JsonNull, ask("balance.phone.get", p = null))
        assertEquals(JsonNull, ask("lock.get"))
    }
}

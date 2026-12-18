package io.rcontrol.agent.screen

import io.rcontrol.agent.protocol.ErrorCodes
import io.rcontrol.agent.protocol.Request
import io.rcontrol.agent.server.ConnectionContext
import io.rcontrol.agent.server.Router
import io.rcontrol.agent.server.RpcException
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.assertThrows
import java.io.File

class ScreenRouterTest {
    private val conn = ConnectionContext({}, {}).apply { markPaired("c-1") }
    private val next = Router { _, req -> JsonPrimitive("next:${req.method}") }
    private val settings = object : ScreenSettings {
        override fun keepSharing() = false
        override fun autoConsent() = false
    }

    private fun req(method: String, params: String = "{}") = Request(1, method, Json.parseToJsonElement(params).jsonObject)

    private fun reason(e: RpcException) = (e.data as JsonObject)["reason"]!!.jsonPrimitive.content

    @Test
    fun monitorsMatchVector() = runTest {
        val r = ScreenRouter(ScreenManager(FakePort(), { true }, settings, backgroundScope, { 0 }), next)
        val vec = File(System.getProperty("rc.vectors")!!).resolve("valid/screen_monitors_android_result.json")
        val want = Json.parseToJsonElement(vec.readText()).jsonObject["message"]!!.jsonObject["result"]
        assertEquals(want, r.handle(conn, req("screen.monitors")))
    }

    @Test
    fun paramRules() = runTest {
        val r = ScreenRouter(ScreenManager(FakePort(), { true }, settings, backgroundScope, { 0 }), next)
        assertEquals(ErrorCodes.INVALID_PARAMS, assertThrows<RpcException> { r.handle(conn, req("screen.start", """{"monitor":1}""")) }.code)
        assertEquals(ErrorCodes.INVALID_PARAMS, assertThrows<RpcException> { r.handle(conn, req("screen.start", """{"quality":"ultra"}""")) }.code)
        val hide = assertThrows<RpcException> { r.handle(conn, req("screen.start", """{"hideIndicator":true}""")) }
        assertEquals(ErrorCodes.PERMISSION_DENIED, hide.code)
        assertEquals("indicator_not_allowed", reason(hide))
        assertEquals(ErrorCodes.UNKNOWN_METHOD, assertThrows<RpcException> { r.handle(conn, req("screen.elevate")) }.code)
        assertEquals(ErrorCodes.INVALID_PARAMS, assertThrows<RpcException> { r.handle(conn, req("screen.answer")) }.code)
        assertEquals("not_streaming", reason(assertThrows<RpcException> { r.handle(conn, req("screen.stop")) }))
        assertEquals(JsonPrimitive("next:fs.list"), r.handle(conn, req("fs.list")))
    }

    @Test
    fun withoutPortScreenIsUnsupported() = runTest {
        val r = ScreenRouter(null, next)
        val e = assertThrows<RpcException> { r.handle(conn, req("screen.monitors")) }
        assertEquals(ErrorCodes.UNAVAILABLE, e.code)
        assertEquals("unsupported", reason(e))
        assertEquals(JsonPrimitive("next:fs.list"), r.handle(conn, req("fs.list")))
    }
}

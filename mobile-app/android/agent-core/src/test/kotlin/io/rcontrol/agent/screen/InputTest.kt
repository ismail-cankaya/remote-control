package io.rcontrol.agent.screen

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNotNull
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.DynamicTest
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.TestFactory
import java.io.File

/** Giriş DataChannel'ı (protocol/README.md §10) — Go ve Dart ile aynı vektörler. */
class InputTest {
    private val root = File(System.getProperty("rc.vectors") ?: error("rc.vectors ayarlı değil")).resolve("input")

    private fun files(dir: File) = dir.listFiles { f -> f.name.endsWith(".json") }!!.sortedBy { it.name }

    @TestFactory
    fun valid() = files(root).map { f ->
        DynamicTest.dynamicTest(f.name) {
            val v = Json.parseToJsonElement(f.readText()).jsonObject
            assertNotNull(parseInput(v["message"]!!.toString()), f.name)
        }
    }

    @TestFactory
    fun invalid() = files(root.resolve("invalid")).map { f ->
        DynamicTest.dynamicTest(f.name) {
            val v = Json.parseToJsonElement(f.readText()).jsonObject
            assertNull(parseInput(v["raw"]!!.jsonPrimitive.content), f.name)
        }
    }

    @Test
    fun `değerler ve sıkıştırma`() {
        assertEquals(InputMsg.Move(1.0, 0.0), parseInput("""{"t":"move","x":1.7,"y":-2}"""))
        assertEquals(InputMsg.Button("right", true), parseInput("""{"t":"button","b":"right","down":true}"""))
        assertEquals(InputMsg.Wheel(0, -240), parseInput("""{"t":"wheel","dx":0,"dy":-240}"""))
        assertEquals(InputMsg.Key("Backspace", false), parseInput("""{"t":"key","code":"Backspace","down":false}"""))
        assertEquals(InputMsg.Text("ğü😀"), parseInput("""{"t":"text","s":"ğü😀"}"""))
        assertEquals(InputMsg.ReleaseAll, parseInput("""{"t":"releaseAll"}"""))
        assertNull(parseInput("""{"t":"wheel","dx":0.5,"dy":0}"""))
        assertNull(parseInput("""{"t":"text","s":"${"a".repeat(65)}"}"""))
        // 64 kod noktası: emoji iki UTF-16 birimi olsa da tek sayılır.
        assertNotNull(parseInput("""{"t":"text","s":"${"😀".repeat(64)}"}"""))
    }
}

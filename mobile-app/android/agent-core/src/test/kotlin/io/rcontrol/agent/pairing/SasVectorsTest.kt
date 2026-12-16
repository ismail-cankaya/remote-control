package io.rcontrol.agent.pairing

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.DynamicTest
import org.junit.jupiter.api.TestFactory
import java.io.File
import java.util.HexFormat

class SasVectorsTest {
    @TestFactory
    fun sas(): List<DynamicTest> {
        val dir = File(System.getProperty("rc.vectors")).resolve("sas")
        val files = dir.listFiles { f -> f.name.endsWith(".json") }!!.sortedBy { it.name }
        assertEquals(3, files.size)
        val hex = HexFormat.of()
        return files.map { f ->
            DynamicTest.dynamicTest(f.name) {
                val v = Json.parseToJsonElement(f.readText()).jsonObject
                fun s(k: String) = v[k]!!.jsonPrimitive.content
                val na = hex.parseHex(s("na"))
                assertEquals(s("commitment"), hex.formatHex(Sas.commitment(na)))
                assertEquals(s("sas"), Sas.code(na, hex.parseHex(s("nc")), hex.parseHex(s("fingerprint")), s("clientId")))
            }
        }
    }
}

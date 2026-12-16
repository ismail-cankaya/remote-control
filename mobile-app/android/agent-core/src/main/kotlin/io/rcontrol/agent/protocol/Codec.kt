package io.rcontrol.agent.protocol

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject

/**
 * Kanonik protokol kodlayıcı/çözücü (protocol/README.md §2). Çıktı Go `protocol.Encode`
 * ile aynı alan sırasındadır ve JSON olarak eşittir.
 */
object Codec {
    private val EMPTY = JsonObject(emptyMap())

    fun decode(raw: String): Message {
        // UTF-8 bayt sayısı UTF-16 birim sayısından küçük olamaz: önce ucuz denetim.
        if (raw.length > MAX_MESSAGE_BYTES || raw.toByteArray(Charsets.UTF_8).size > MAX_MESSAGE_BYTES) {
            throw invalid("mesaj $MAX_MESSAGE_BYTES baytı aşıyor")
        }
        checkDepth(raw)
        val root = try {
            Json.parseToJsonElement(raw)
        } catch (e: Exception) {
            throw invalid("JSON çözülemedi")
        }
        val f = root as? JsonObject ?: throw invalid("kök değer JSON nesnesi olmalı")

        val hasMethod = "method" in f
        val hasEvent = "event" in f
        if (hasMethod && hasEvent) throw invalid("method ve event birlikte olamaz")
        if (hasMethod) return Request(decodeId(f), decodeName(f, "method"), decodeObject(f, "params"))
        if (hasEvent) return Event(decodeName(f, "event"), decodeObject(f, "data"))

        val hasResult = "result" in f
        val hasError = "error" in f
        if (hasResult == hasError) throw invalid("yanıtta result veya error alanlarından tam olarak biri olmalı")
        val id = decodeId(f)
        if (hasResult) return Response(id, f.getValue("result"))
        return ErrorResponse(id, decodeError(f.getValue("error")))
    }

    fun encode(m: Message): String {
        validate(m)
        val obj = when (m) {
            is Request -> buildJsonObject {
                put("id", JsonPrimitive(m.id))
                put("method", JsonPrimitive(m.method))
                put("params", m.params ?: EMPTY)
            }
            is Response -> buildJsonObject {
                put("id", JsonPrimitive(m.id))
                put("result", m.result)
            }
            is ErrorResponse -> buildJsonObject {
                put("id", JsonPrimitive(m.id))
                put("error", buildJsonObject {
                    put("code", JsonPrimitive(m.error.code))
                    put("message", JsonPrimitive(m.error.message))
                    val d = m.error.data
                    if (d != null && d !is JsonNull) put("data", d)
                })
            }
            is Event -> buildJsonObject {
                put("event", JsonPrimitive(m.event))
                put("data", m.data ?: EMPTY)
            }
        }
        return obj.toString()
    }

    private fun validate(m: Message) {
        fun checkId(id: Long) {
            if (id < 0 || id > MAX_ID) throw invalid("geçersiz id: $id")
        }
        when (m) {
            is Request -> {
                checkId(m.id)
                if (m.method.isEmpty()) throw invalid("method boş olamaz")
            }
            is Response -> checkId(m.id)
            is ErrorResponse -> {
                checkId(m.id)
                if (m.error.code.isEmpty()) throw invalid("error.code boş olamaz")
            }
            is Event -> if (m.event.isEmpty()) throw invalid("event boş olamaz")
        }
    }

    private fun decodeId(f: JsonObject): Long {
        val v = f["id"] ?: throw invalid("id eksik")
        val p = v as? JsonPrimitive
        if (p == null || p.isString || p is JsonNull) throw invalid("id sayı olmalı")
        // "1.5", "1e3", true burada reddedilir (Go strconv.ParseInt ile aynı).
        val id = p.content.toLongOrNull() ?: throw invalid("geçersiz id: ${p.content}")
        if (id < 0 || id > MAX_ID) throw invalid("geçersiz id: $id")
        return id
    }

    private fun decodeName(f: JsonObject, key: String): String {
        val p = f[key] as? JsonPrimitive
        if (p == null || !p.isString || p.content.isEmpty()) throw invalid("$key boş olmayan string olmalı")
        return p.content
    }

    private fun decodeObject(f: JsonObject, key: String): JsonObject {
        val v = f[key] ?: return EMPTY
        return v as? JsonObject ?: throw invalid("$key JSON nesnesi olmalı")
    }

    private fun decodeError(v: JsonElement): RpcError {
        val f = v as? JsonObject ?: throw invalid("error JSON nesnesi olmalı")
        val code = string(f["code"]) ?: throw invalid("error.code string olmalı")
        val message = string(f["message"]) ?: throw invalid("error.message string olmalı")
        val data = f["data"]?.takeIf { it !is JsonNull }
        return RpcError(code, message, data)
    }

    private fun string(v: JsonElement?): String? = (v as? JsonPrimitive)?.takeIf { it.isString }?.content
}

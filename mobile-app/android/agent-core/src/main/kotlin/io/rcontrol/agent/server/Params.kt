package io.rcontrol.agent.server

import io.rcontrol.agent.protocol.ErrorCodes
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.longOrNull

/** `params` okuma yardımcıları; yanlış tip `invalid_params`. */
fun invalidParams(message: String) = RpcException(ErrorCodes.INVALID_PARAMS, message)

fun JsonObject?.optString(key: String): String? {
    val v = this?.get(key) ?: return null
    if (v is JsonPrimitive && v.isString) return v.content
    if (v is kotlinx.serialization.json.JsonNull) return null
    throw invalidParams("$key metin olmalı")
}

fun JsonObject?.string(key: String): String = optString(key) ?: throw invalidParams("$key gerekli")

fun JsonObject?.optBool(key: String): Boolean? {
    val v = this?.get(key) ?: return null
    if (v is kotlinx.serialization.json.JsonNull) return null
    return (v as? JsonPrimitive)?.takeIf { !it.isString }?.booleanOrNull ?: throw invalidParams("$key true/false olmalı")
}

fun JsonObject?.optLong(key: String): Long? {
    val v = this?.get(key) ?: return null
    if (v is kotlinx.serialization.json.JsonNull) return null
    return (v as? JsonPrimitive)?.takeIf { !it.isString }?.longOrNull ?: throw invalidParams("$key tam sayı olmalı")
}

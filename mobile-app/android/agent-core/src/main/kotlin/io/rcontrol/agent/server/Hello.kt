package io.rcontrol.agent.server

import io.rcontrol.agent.identity.Identity
import io.rcontrol.agent.protocol.ErrorCodes
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.intOrNull

/** Desteklenen protokol sürümü. */
const val PROTOCOL_VERSION = 1

/**
 * `hello` işleyicisi (protocol/README.md §4). [identity] her çağrıda okunur (ad değişebilir);
 * [findClient] token'a karşılık gelen eşleşmiş kumandanın `clientId`'sini döner, yoksa null.
 */
class HelloHandler(
    private val identity: () -> Identity,
    private val findClient: (token: String) -> String?,
) {
    class Result(val clientId: String?, val response: JsonObject)

    fun handle(params: JsonObject?): Result {
        val version = params?.get("protocolVersion").asPrimitive()?.takeIf { !it.isString }?.intOrNull
            ?: throw RpcException(ErrorCodes.INVALID_PARAMS, "protocolVersion gerekli", closeAfter = true)
        if (version != PROTOCOL_VERSION) {
            throw RpcException(ErrorCodes.UNSUPPORTED_VERSION, "desteklenen protokol sürümü 1", closeAfter = true)
        }
        val token = params?.get("token").asPrimitive()?.takeIf { it.isString }?.content.orEmpty()
        val clientId = if (token.isEmpty()) null else findClient(token)
        val id = identity()
        val res = buildJsonObject {
            put("protocolVersion", JsonPrimitive(PROTOCOL_VERSION))
            put("deviceId", JsonPrimitive(id.deviceId))
            put("deviceName", JsonPrimitive(id.deviceName))
            put("platform", JsonPrimitive(id.platform))
            put("appVersion", JsonPrimitive(id.appVersion))
            put("paired", JsonPrimitive(clientId != null))
            if (token.isNotEmpty() && clientId == null) put("tokenRejected", JsonPrimitive(true))
        }
        return Result(clientId, res)
    }
}

private fun JsonElement?.asPrimitive(): JsonPrimitive? = this as? JsonPrimitive

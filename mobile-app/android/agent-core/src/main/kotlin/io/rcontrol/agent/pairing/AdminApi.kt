package io.rcontrol.agent.pairing

import io.rcontrol.agent.identity.Identity
import io.rcontrol.agent.protocol.ErrorCodes
import io.rcontrol.agent.protocol.Event
import io.rcontrol.agent.server.RpcException
import io.rcontrol.agent.server.invalidParams
import io.rcontrol.agent.server.optBool
import io.rcontrol.agent.server.optLong
import io.rcontrol.agent.server.string
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.map
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import java.net.URLEncoder
import java.time.Duration
import java.time.Instant
import java.time.temporal.ChronoUnit
import java.util.HexFormat

/**
 * Yerel yönetim metotları (`admin.*`, protocol/README.md §5.3). Telefonda Flutter platform
 * kanalı, JVM test ajanında yerel WebSocket bunu kullanır.
 */
class AdminApi(
    private val session: PairingSession,
    private val store: PairedStore,
    private val identity: () -> Identity,
    fingerprint: ByteArray,
    private val hostIp: () -> String?,
    private val port: Int,
) {
    private val fpHex = HexFormat.of().formatHex(fingerprint)

    /** `admin.pairing.*` olayları protokol olayı olarak. */
    val events: Flow<Event> = session.events.map { e ->
        when (e) {
            is AdminEvent.SasPending -> Event("admin.pairing.sasPending", buildJsonObject {
                put("sas", JsonPrimitive(e.sas))
                put("clientName", JsonPrimitive(e.client.name))
                put("platform", JsonPrimitive(e.client.platform))
                put("guest", JsonPrimitive(e.client.guest != null))
            })
            is AdminEvent.Completed -> Event("admin.pairing.completed", buildJsonObject {
                put("clientId", JsonPrimitive(e.client.id))
                put("name", JsonPrimitive(e.client.name))
            })
            is AdminEvent.Failed -> Event("admin.pairing.failed", buildJsonObject {
                put("reason", JsonPrimitive(e.reason))
            })
        }
    }

    fun call(method: String, params: JsonObject?): JsonElement = when (method) {
        "admin.pairing.start" -> {
            val host = hostIp() ?: throw RpcException(ErrorCodes.UNAVAILABLE, "ağ adresi bulunamadı")
            val guest = params.optLong("guestMinutes")
            if (guest != null && guest !in 5..1440) throw invalidParams("guestMinutes 5-1440 arasında olmalı")
            val o = session.start(guest?.let(Duration::ofMinutes))
            buildJsonObject {
                put("code", JsonPrimitive(o.code))
                put("qrUri", JsonPrimitive(qrUri(host, o.qrSecret)))
                put("expiresAt", JsonPrimitive(rfc3339(o.expiresAt)))
            }
        }
        "admin.pairing.cancel" -> {
            session.cancel()
            EMPTY
        }
        "admin.pairing.decide" -> {
            val approve = params.optBool("approve") ?: throw invalidParams("approve gerekli")
            try {
                session.decide(approve)
            } catch (e: RpcException) {
                throw invalidParams("onay bekleyen eşleştirme yok")
            }
            EMPTY
        }
        else -> devicesCall(store, method, params)
    }

    /** §7 QR URI'si. */
    fun qrUri(host: String, secret: String): String {
        val id = identity()
        return "rcontrol://pair?v=1&host=${q(host)}&port=$port&id=${q(id.deviceId)}&fp=$fpHex&s=${q(secret)}&name=${q(id.deviceName)}"
    }

    private fun q(s: String) = URLEncoder.encode(s, Charsets.UTF_8)

    internal companion object {
        val EMPTY = JsonObject(emptyMap())
        fun rfc3339(t: Instant) = t.truncatedTo(ChronoUnit.SECONDS).toString()
    }
}

/** `admin.devices.*` (ajan açık veya kapalı, aynı biçim). */
internal fun devicesCall(store: PairedStore, method: String, params: JsonObject?): JsonElement = when (method) {
    "admin.devices.list" -> buildJsonObject {
        put("devices", JsonArray(store.all().map { d ->
            buildJsonObject {
                put("clientId", JsonPrimitive(d.clientId))
                put("name", JsonPrimitive(d.name))
                put("platform", JsonPrimitive(d.platform))
                put("pairedAt", JsonPrimitive(AdminApi.rfc3339(d.pairedAt)))
                put("lastSeenAt", JsonPrimitive(AdminApi.rfc3339(d.lastSeenAt)))
                d.guestUntil?.let { put("guestUntil", JsonPrimitive(AdminApi.rfc3339(it))) }
            }
        }))
    }
    "admin.devices.revoke" -> {
        if (!store.revoke(params.string("clientId"))) throw invalidParams("cihaz bulunamadı")
        JsonObject(emptyMap())
    }
    else -> throw RpcException(ErrorCodes.UNKNOWN_METHOD, "bilinmeyen metot: $method")
}

/**
 * Ajan kapalıyken telefondaki "Bu cihaz" ekranının yönetim çağrıları: eşleşmiş kumandalar
 * dosyadan listelenir ve iptal edilebilir; eşleştirme çalışan ajan ister (`unavailable`).
 */
class OfflineAdmin(private val store: PairedStore) {
    fun call(method: String, params: JsonObject?): JsonElement =
        if (method.startsWith("admin.pairing.")) {
            throw RpcException(ErrorCodes.UNAVAILABLE, "Önce ajanı açın")
        } else {
            devicesCall(store, method, params)
        }
}

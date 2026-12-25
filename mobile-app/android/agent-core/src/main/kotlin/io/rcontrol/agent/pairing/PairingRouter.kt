package io.rcontrol.agent.pairing

import io.rcontrol.agent.identity.Identity
import io.rcontrol.agent.protocol.ErrorCodes
import io.rcontrol.agent.protocol.Request
import io.rcontrol.agent.server.ConnectionContext
import io.rcontrol.agent.server.Router
import io.rcontrol.agent.server.RpcException
import io.rcontrol.agent.server.invalidParams
import io.rcontrol.agent.server.optString
import io.rcontrol.agent.server.rfc3339
import io.rcontrol.agent.server.string
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import java.security.SecureRandom
import java.time.Instant
import java.time.temporal.ChronoUnit
import java.util.Base64
import java.util.concurrent.ConcurrentHashMap
import kotlin.time.Duration
import kotlin.time.Duration.Companion.seconds

/**
 * `pairing.*` metotları (protocol/README.md §5.1); diğerleri [next]'e gider. Başarılı
 * eşleştirmede token üretilir, depoya eklenir ve **aynı bağlantı** eşleşmiş sayılır.
 */
class PairingRouter(
    private val session: PairingSession,
    private val store: PairedStore,
    private val identity: () -> Identity,
    private val now: () -> Instant,
    private val next: Router,
    private val confirmTimeout: Duration = 120.seconds,
    private val random: SecureRandom = SecureRandom(),
) : Router {
    private val flows = ConcurrentHashMap<ConnectionContext, PairingSession.PairingFlow>()

    override suspend fun handle(conn: ConnectionContext, req: Request): JsonElement = when (req.method) {
        "pairing.claim" -> {
            complete(conn, session.claim(req.params.string("secret"), client(req)))
        }
        "pairing.begin" -> {
            val c = client(req)
            val (flow, commitment) = session.begin(req.params.string("code"), c)
            if (flows.put(conn, flow) == null) conn.invokeOnClose { flows.remove(conn)?.abort() }
            buildJsonObject { put("commitment", JsonPrimitive(PairingSession.b64(commitment))) }
        }
        "pairing.reveal" -> {
            val flow = flows[conn] ?: throw invalidParams("önce pairing.begin çağrılmalı")
            val nc = runCatching { Base64.getUrlDecoder().decode(req.params.string("nonce")) }.getOrNull()
            if (nc == null || nc.size != 32) throw invalidParams("nonce 32 bayt base64url olmalı")
            buildJsonObject { put("nonce", JsonPrimitive(PairingSession.b64(flow.reveal(nc)))) }
        }
        "pairing.confirm" -> {
            val flow = flows[conn] ?: throw invalidParams("önce pairing.begin ve pairing.reveal çağrılmalı")
            val c = try {
                flow.confirm(confirmTimeout)
            } finally {
                flows.remove(conn, flow)
            }
            complete(conn, c)
        }
        else -> next.handle(conn, req)
    }

    private fun client(req: Request): PairingClient {
        val id = req.params.optOrEmpty("clientId")
        val name = req.params.optOrEmpty("clientName")
        val platform = req.params.optOrEmpty("platform")
        if (id.isEmpty() || id.length > 64 || name.isEmpty() || name.length > 200 ||
            (platform != "android" && platform != "windows")
        ) {
            throw invalidParams("clientId, clientName ve platform (android|windows) gerekli")
        }
        return PairingClient(id, name, platform)
    }

    private fun complete(conn: ConnectionContext, c: PairingClient): JsonElement {
        // Tam eşleşmiş cihaz misafir koduyla yetkisini yitirmez; kimliğini bilen biri de yerine geçemez.
        if (c.guest != null && store.list().any { it.clientId == c.id }) {
            throw RpcException(
                ErrorCodes.INVALID_PARAMS, "Bu cihaz zaten eşleşmiş; misafir kodu gerekmez",
                JsonObject(mapOf("reason" to JsonPrimitive("already_paired"))),
            )
        }
        val token = PairingSession.b64(ByteArray(32).also(random::nextBytes))
        val t = now()
        val until = c.guest?.let { t.plus(it).truncatedTo(ChronoUnit.SECONDS) }
        store.add(PairedClient(c.id, c.name, c.platform, t, t, until), token)
        conn.markPaired(c.id, until)
        val id = identity()
        return buildJsonObject {
            put("token", JsonPrimitive(token))
            put("deviceId", JsonPrimitive(id.deviceId))
            put("deviceName", JsonPrimitive(id.deviceName))
            until?.let { put("guestUntil", JsonPrimitive(rfc3339(it))) }
        }
    }

    private fun JsonObject?.optOrEmpty(key: String): String = runCatching { optString(key) }.getOrNull().orEmpty()
}

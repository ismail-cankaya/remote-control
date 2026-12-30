package io.rcontrol.agent.alerts

import io.ktor.http.ContentType
import io.ktor.http.HttpStatusCode
import io.ktor.server.application.ApplicationCall
import io.ktor.server.response.respondText
import io.ktor.server.routing.Route
import io.ktor.server.routing.get
import io.rcontrol.agent.protocol.ErrorCodes
import io.rcontrol.agent.server.HttpRoutes
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.selects.select
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.async
import kotlinx.coroutines.cancelChildren
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import java.time.Duration
import java.time.Instant
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap

/**
 * Telefonun kumandalara verdiği uyarılar: `GET /alerts` uzun yoklaması (protocol/README.md §13).
 * `guard` Güvenlik ağının, `lock` ayar kilidinin yöneticilerine gider.
 */
class AlertHub(
    private val auth: (token: String) -> String?,
    private val now: () -> Instant = Instant::now,
) : HttpRoutes {
    private class Item(val id: Long, val at: Instant, val to: Set<String>, val kind: String, val what: String, val account: String)

    private val epoch = UUID.randomUUID().toString()
    private val list = MutableStateFlow<List<Item>>(emptyList())
    private var last = 0L

    /** Kumanda başına tek bekleyen: ağ değişince eskisi asılı kalmasın. */
    private val waiting = ConcurrentHashMap<String, CompletableDeferred<Unit>>()

    fun guard(to: Set<String>, what: String) = add(to, "guard", what, "")

    /** [account] izin isteyen telefonun adı. */
    fun lock(to: Set<String>, what: String, account: String) = add(to, "lock", what, account)

    @Synchronized
    private fun add(to: Set<String>, kind: String, what: String, account: String) {
        list.value = (list.value + Item(++last, now(), to, kind, what, account)).takeLast(MAX)
    }

    override fun install(route: Route) {
        route.get("/alerts") { serve(call) }
    }

    private suspend fun serve(call: ApplicationCall) {
        val token = call.request.headers["Authorization"]?.takeIf { it.startsWith("Bearer ") }?.substring(7).orEmpty()
        val client = token.takeIf { it.isNotEmpty() }?.let(auth) ?: return unauthorized(call)
        val q = call.request.queryParameters
        val wait = q["wait"]?.toIntOrNull()?.takeIf { it >= 0 }
            ?: return fail(call, HttpStatusCode.BadRequest, ErrorCodes.INVALID_PARAMS, "Geçersiz wait")
        val after = if (q["epoch"] == epoch) q["after"]?.toLongOrNull() ?: 0 else 0
        val wanted = q["kinds"].orEmpty().split(',')
        fun mine(items: List<Item>) = items.filter {
            it.kind in wanted && it.id > after && client in it.to && Duration.between(it.at, now()) < KEEP
        }

        val me = CompletableDeferred<Unit>()
        waiting.put(client, me)?.complete(Unit)
        try {
            withTimeoutOrNull(minOf(wait, MAX_WAIT) * 1000L) {
                coroutineScope {
                    val news = async { list.first { mine(it).isNotEmpty() } }
                    select {
                        news.onAwait {}
                        me.onAwait {}
                    }
                    coroutineContext.cancelChildren()
                }
            }
        } finally {
            waiting.remove(client, me)
        }
        // Beklerken eşleştirme kaldırılmış olabilir.
        if (auth(token) == null) return unauthorized(call)
        val (items, upTo) = synchronized(this) { list.value to last }
        call.respondText(
            buildJsonObject {
                put("epoch", JsonPrimitive(epoch))
                put("last", JsonPrimitive(upTo))
                put("alerts", JsonArray(mine(items).map {
                    buildJsonObject {
                        put("id", JsonPrimitive(it.id))
                        put("at", JsonPrimitive(it.at.toString()))
                        put("kind", JsonPrimitive(it.kind))
                        put("what", JsonPrimitive(it.what))
                        if (it.account.isNotEmpty()) put("account", JsonPrimitive(it.account))
                    }
                }))
            }.toString(),
            ContentType.Application.Json,
        )
    }

    private suspend fun unauthorized(call: ApplicationCall) =
        fail(call, HttpStatusCode.Unauthorized, ErrorCodes.UNAUTHORIZED, "Eşleşme gerekli")

    private suspend fun fail(call: ApplicationCall, status: HttpStatusCode, code: String, message: String) = call.respondText(
        JsonObject(mapOf("code" to JsonPrimitive(code), "message" to JsonPrimitive(message))).toString(),
        ContentType.Application.Json, status,
    )

    private companion object {
        const val MAX = 50
        const val MAX_WAIT = 240
        val KEEP: Duration = Duration.ofHours(24)
    }
}

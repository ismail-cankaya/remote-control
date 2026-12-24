package io.rcontrol.agent.netguard

import io.rcontrol.agent.pairing.PairedStore
import io.rcontrol.agent.protocol.ErrorCodes
import io.rcontrol.agent.protocol.Request
import io.rcontrol.agent.server.ConnectionContext
import io.rcontrol.agent.server.Router
import io.rcontrol.agent.server.RpcException
import io.rcontrol.agent.server.invalidParams
import io.rcontrol.agent.server.optString
import io.rcontrol.agent.server.string
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.longOrNull
import java.io.IOException
import java.math.BigInteger
import java.security.GeneralSecurityException
import java.security.KeyFactory
import java.security.SecureRandom
import java.security.Signature
import java.security.interfaces.ECPublicKey
import java.security.spec.X509EncodedKeySpec
import java.util.Base64
import java.util.concurrent.ConcurrentHashMap

/**
 * `netguard.*` (protocol/README.md §5.24, ADR-0087). Kimlik, parola ve denetim günlüğü burada;
 * kurallar motorda. [bridge] null: bu ajanda köprü yok.
 */
class GuardRouter(
    private val bridge: GuardBridge?,
    private val vault: GuardVault,
    private val store: PairedStore,
    private val deviceId: () -> String,
    private val next: Router,
    private val nanos: () -> Long = System::nanoTime,
    private val random: SecureRandom = SecureRandom(),
) : Router {
    /** Bir bağlantının doğrulanmış kanıtı; on dakika kullanılmayınca biter. */
    private inner class Proof {
        private var from = 0L
        private var open = false

        @get:Synchronized
        val live get() = open && nanos() - from < IDLE

        /** Geçerliyse süresini uzatır. */
        @Synchronized
        fun use() = live.also { if (it) from = nanos() }

        @Synchronized
        fun set(on: Boolean) {
            open = on
            from = nanos()
        }
    }

    /** İsteyen; [id] boşsa telefonun başı. */
    private class By(val id: String, val name: String, val proof: Any) {
        val local get() = id.isEmpty()
    }

    private val proofs = ConcurrentHashMap<ConnectionContext, Proof>()
    private val localProof = Proof()
    private val nonces = ConcurrentHashMap<String, Pair<String, Long>>()

    override suspend fun handle(conn: ConnectionContext, req: Request): JsonElement {
        if (!req.method.startsWith("netguard.")) return next.handle(conn, req)
        val id = conn.clientId ?: throw RpcException(ErrorCodes.UNAUTHORIZED, "bu cihaz eşleşmemiş")
        val proof = proofs[conn] ?: Proof().let { new ->
            proofs.putIfAbsent(conn, new) ?: new.also { conn.invokeOnClose { proofs.remove(conn) } }
        }
        if (req.method == "netguard.password") throw unknown(req.method)
        return dispatch(By(id, nameOf(id) ?: "?", proof), req.method, req.params)
    }

    /** Telefonun başındaki uygulama: yalnız yönetici seçimi, parola ve günlük. Kuralları göremez. */
    suspend fun local(method: String, params: JsonObject?): JsonElement {
        if (method !in LOCAL) throw unknown(method)
        return dispatch(By("", "Bu telefon", localProof), method, params)
    }

    fun forget(client: String) {
        nonces.remove(client)
        vault.forget(client)
    }

    /** Motor kaldırıldı. */
    fun reset() {
        vault.reset()
        localProof.set(false)
        proofs.values.forEach { it.set(false) }
    }

    private fun nameOf(id: String) = store.list().firstOrNull { it.clientId == id }?.name

    private suspend fun dispatch(by: By, method: String, p: JsonObject?): JsonElement {
        val b = bridge ?: run {
            if (method == "netguard.status") return JsonObject(mapOf("state" to JsonPrimitive(GUARD_ABSENT)))
            throw error(GuardUnavailable())
        }
        val proof = by.proof as Proof
        when (method) {
            "netguard.status" -> return status(b, by)
            "netguard.lock" -> {
                proof.set(false)
                return EMPTY
            }
            "netguard.nonce" -> {
                val v = ByteArray(16).also(random::nextBytes).joinToString("") { "%02x".format(it) }
                nonces[by.id] = v to nanos()
                return JsonObject(mapOf("nonce" to JsonPrimitive(v)))
            }
            "netguard.unlock" -> {
                unlock(by, p)
                proof.set(true)
                return status(b, by)
            }
            "netguard.password" -> { // yalnız telefonun başında; ilki kanıtsız konur
                if (vault.passwordSet && !proof.use()) throw proofRequired()
                val next = p.string("password")
                if (next.length !in 4..MAX_PASSWORD) throw invalidParams("password 4-128 karakter olmalı")
                record(by, method, "allowed")
                withContext(Dispatchers.Default) { vault.setPassword(next) }
                proof.set(true)
                return status(b, by)
            }
        }
        if (method != "netguard.key" && method != "netguard.audit" && method !in FORWARD) throw unknown(method)
        if (!proof.use()) throw proofRequired()
        when (method) {
            "netguard.key" -> { // bundan sonra parola yerine parmak izi
                val der = decode(p.string("key"))
                if (der == null || der.size > 200 || der.isNotEmpty() && publicKey(der) == null) {
                    throw invalidParams("key P-256 açık anahtarı olmalı")
                }
                vault.setKey(by.id, der.takeIf { it.isNotEmpty() })
                return status(b, by)
            }
            "netguard.audit" -> {
                if (!by.local && !b.isManager(by.id)) throw error(GuardRefused("forbidden", ""))
                return JsonObject(mapOf("entries" to JsonArray(vault.audit().map {
                    buildJsonObject {
                        put("at", JsonPrimitive(it.at))
                        put("name", JsonPrimitive(it.name))
                        put("action", JsonPrimitive(it.action))
                        put("result", JsonPrimitive(it.result))
                        put("detail", JsonPrimitive(it.detail))
                    }
                })))
            }
        }
        val logged = FORWARD.getValue(method)
        val (params, detail) = prepare(method, p)
        if (logged) {
            val manager = by.local || b.isManager(by.id)
            record(by, method, if (manager) "allowed" else "denied", detail)
            if (!manager) throw error(GuardRefused("forbidden", ""))
        }
        return try {
            b.call(method, from(by, true), params)
        } catch (e: GuardRefused) {
            if (logged) record(by, method, "failed", e.code)
            throw error(e)
        } catch (e: GuardUnavailable) {
            if (logged) record(by, method, "failed", if (e.update) "update_required" else "guard_stopped")
            throw error(e)
        }
    }

    private fun from(by: By, proof: Boolean) =
        if (by.local) GuardFrom(local = true, proof = proof) else GuardFrom(by.id, by.name, proof = proof)

    /** Yönetici olmayana motor kurallardan söz etmez. */
    private suspend fun status(b: GuardBridge, by: By): JsonElement {
        val i = b.info
        val engine = if (i.state != GUARD_READY) null else try {
            b.call("netguard.status", from(by, false), null)
        } catch (_: GuardRefused) {
            null
        } catch (_: GuardUnavailable) {
            null
        }
        return buildJsonObject {
            put("state", JsonPrimitive(if (i.state == GUARD_READY && engine == null) GUARD_STOPPED else i.state))
            if (i.update.isNotEmpty()) put("update", JsonPrimitive(i.update))
            if (i.engine.isNotEmpty()) put("engine", JsonPrimitive(i.engine))
            put("unlocked", JsonPrimitive((by.proof as Proof).live))
            put("auth", buildJsonObject {
                put("parentPassword", JsonPrimitive(vault.passwordSet))
                put("key", JsonPrimitive(!by.local && vault.key(by.id) != null))
                put("setPassword", JsonPrimitive(true)) // Windows yöneticisi yok; parola telefonun başında konur
                put("audit", JsonPrimitive(true))
            })
            if (engine != null) put("status", engine) else put("manager", JsonPrimitive(!by.local && b.isManager(by.id)))
        }
    }

    private suspend fun unlock(by: By, p: JsonObject?) {
        val password = p.optString("password").orEmpty()
        val signature = p.optString("signature").orEmpty()
        if (password.length > MAX_PASSWORD || signature.length > 200) throw invalidParams("kanıt çok uzun")
        if (signature.isNotEmpty() && !by.local) {
            val nonce = nonces.remove(by.id)?.takeIf { nanos() - it.second < NONCE_TTL }?.first
            val ok = nonce != null && verify(vault.key(by.id), "rc-netguard-unlock\n${deviceId()}\n$nonce", signature)
            record(by, "netguard.unlock", if (ok) "allowed" else "denied")
            if (!ok) throw denied("Onay doğrulanamadı; yeniden deneyin", "bad_signature")
            return
        }
        if (password.isEmpty()) throw invalidParams("password gerekli")
        if (!vault.passwordSet) {
            throw RpcException(ErrorCodes.UNAVAILABLE, "Telefonda ebeveyn parolası belirlenmemiş", reason("no_password"))
        }
        val r = withContext(Dispatchers.Default) { vault.check(by.id.ifEmpty { "local" }, password) }
        record(by, "netguard.unlock", if (r is PasswordResult.Ok) "allowed" else "denied")
        when (r) {
            PasswordResult.Ok -> {}
            is PasswordResult.Wrong -> throw RpcException(
                ErrorCodes.PERMISSION_DENIED, "Parola yanlış",
                JsonObject(mapOf("reason" to JsonPrimitive("bad_password"), "remainingAttempts" to JsonPrimitive(r.remaining))),
            )
            is PasswordResult.Locked -> throw RpcException(
                ErrorCodes.UNAVAILABLE, "Çok fazla hatalı deneme; daha sonra yeniden deneyin",
                JsonObject(mapOf("reason" to JsonPrimitive("locked_out"), "retryAfter" to JsonPrimitive(r.retryAfterSeconds))),
            )
        }
    }

    /** Motora gidecek içerik ve günlük satırı. Site adı günlüğe yazılmaz. */
    private fun prepare(method: String, p: JsonObject?): Pair<JsonObject?, String> = when (method) {
        "netguard.managers.set" -> { // yalnız eşleşmiş cihaz; adı isteyenden alınmaz
            val id = p.string("id")
            val role = p.optString("role").orEmpty()
            if (role.length > 20) throw invalidParams("role")
            val name = nameOf(id) ?: throw invalidParams("cihaz eşleşmemiş")
            buildJsonObject {
                put("id", JsonPrimitive(id))
                put("name", JsonPrimitive(name))
                if (role.isNotEmpty()) put("role", JsonPrimitive(role))
            } to if (role.isEmpty()) name else "$name ($role)"
        }
        "netguard.managers.remove" -> p to nameOf(p.string("id")).orEmpty()
        "netguard.rules.put" -> {
            val list = p?.get("list") as? JsonObject ?: throw invalidParams("list gerekli")
            val seq = (list["seq"] as? JsonPrimitive)?.longOrNull ?: 0
            val mode = when ((list["mode"] as? JsonPrimitive)?.contentOrNull) {
                "free" -> "serbest"
                "list" -> "yasaklılar kapalı"
                "allowlist" -> "yalnız izinliler"
                "closed" -> "siteler kapalı"
                else -> "bilinmeyen kip"
            }
            p to "$seq. liste, $mode, ${(list["sites"] as? JsonArray).orEmpty().size} site"
        }
        else -> p to ""
    }

    private fun record(by: By, action: String, result: String, detail: String = "") = try {
        vault.record(vault.entry(by.id.ifEmpty { "local" }, by.name, action, result, detail))
    } catch (_: IOException) {
        throw RpcException(
            ErrorCodes.UNAVAILABLE, "Denetim günlüğü yazılamadığı için işlem yapılmadı", reason("audit_unavailable"),
        )
    }

    private companion object {
        const val IDLE = 10 * 60 * 1_000_000_000L
        const val NONCE_TTL = 2 * 60 * 1_000_000_000L
        const val MAX_PASSWORD = 128
        val EMPTY = JsonObject(emptyMap())

        /** Motora iletilenler; true: günlüğe yazılır ve yöneticiye aittir. */
        val FORWARD = mapOf(
            "netguard.rules.get" to false, "netguard.rules.put" to true, "netguard.check" to false,
            "netguard.log.get" to false, "netguard.log.clear" to true,
            "netguard.managers.get" to false, "netguard.managers.set" to true, "netguard.managers.remove" to true,
        )
        val LOCAL = setOf(
            "netguard.status", "netguard.unlock", "netguard.lock", "netguard.password", "netguard.audit",
            "netguard.managers.get", "netguard.managers.set", "netguard.managers.remove",
        )

        fun reason(r: String) = JsonObject(mapOf("reason" to JsonPrimitive(r)))
        fun denied(message: String, r: String) = RpcException(ErrorCodes.PERMISSION_DENIED, message, reason(r))
        fun proofRequired() = denied("Parola ya da parmak izi gerekli", "proof_required")
        fun unknown(m: String) = RpcException(ErrorCodes.UNKNOWN_METHOD, "bilinmeyen metot: $m")

        fun error(e: GuardUnavailable) = if (e.update) {
            RpcException(ErrorCodes.UNAVAILABLE, "Güvenlik ağı ile uygulamanın sürümleri uyuşmuyor", reason("update_required"))
        } else {
            RpcException(ErrorCodes.UNAVAILABLE, "Güvenlik ağı bu cihazda çalışmıyor", reason("guard_stopped"))
        }

        fun error(e: GuardRefused) = when (e.code) {
            "forbidden" -> denied("Bu cihaz Güvenlik ağının yöneticisi değil", "not_manager")
            "proof_required" -> proofRequired()
            "stale" -> RpcException(
                ErrorCodes.CONFLICT, "Cihazda daha yeni kurallar var",
                JsonObject(mapOf("reason" to JsonPrimitive("stale"), "seq" to (e.data?.get("seq") ?: JsonPrimitive(0)))),
            )
            "update_required", "unknown_method" ->
                RpcException(ErrorCodes.UNAVAILABLE, "Bu özellik Güvenlik ağının yeni sürümünü istiyor", reason("update_required"))
            "invalid" -> invalidParams(e.message.orEmpty())
            else -> RpcException(ErrorCodes.INTERNAL, "Güvenlik ağı isteği yapamadı")
        }

        fun decode(s: String): ByteArray? = try {
            Base64.getDecoder().decode(s)
        } catch (_: IllegalArgumentException) {
            null
        }

        /** P-256'nın asalı; başka eğri kabul edilmez. */
        val P256 = BigInteger("ffffffff00000001000000000000000000000000ffffffffffffffffffffffff", 16)

        fun publicKey(der: ByteArray): ECPublicKey? = try {
            (KeyFactory.getInstance("EC").generatePublic(X509EncodedKeySpec(der)) as? ECPublicKey)
                ?.takeIf { (it.params.curve.field as? java.security.spec.ECFieldFp)?.p == P256 }
        } catch (_: GeneralSecurityException) {
            null
        }

        fun verify(spki: ByteArray?, text: String, signature: String): Boolean = try {
            val key = spki?.let(::publicKey)
            val sig = decode(signature)
            key != null && sig != null && Signature.getInstance("SHA256withECDSA").run {
                initVerify(key)
                update(text.toByteArray())
                verify(sig)
            }
        } catch (_: GeneralSecurityException) {
            false
        }
    }
}

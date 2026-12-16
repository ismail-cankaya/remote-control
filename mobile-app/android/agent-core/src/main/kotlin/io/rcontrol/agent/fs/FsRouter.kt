package io.rcontrol.agent.fs

import io.rcontrol.agent.protocol.ErrorCodes
import io.rcontrol.agent.protocol.Request
import io.rcontrol.agent.server.ConnectionContext
import io.rcontrol.agent.server.RpcException
import io.rcontrol.agent.server.Router
import io.rcontrol.agent.server.invalidParams
import io.rcontrol.agent.server.optBool
import io.rcontrol.agent.server.string
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject

/**
 * `fs.*` metotları (§5.8, ADR-0026). Android'de Geri Dönüşüm yok: `permanent:false` isteğin
 * tamamı için `unavailable` + `no_recycle`. "Tüm dosyalara erişim" yoksa her `fs.*` reddedilir.
 */
class FsRouter(
    private val fs: FsOps,
    private val allFilesGranted: () -> Boolean,
    private val next: Router = Router { _, req -> throw RpcException(ErrorCodes.UNKNOWN_METHOD, "bilinmeyen metot: ${req.method}") },
) : Router {
    override suspend fun handle(conn: ConnectionContext, req: Request): JsonElement {
        if (!req.method.startsWith("fs.")) return next.handle(conn, req)
        if (!allFilesGranted()) {
            throw RpcException(
                ErrorCodes.PERMISSION_DENIED, "Telefonda \"Tüm dosyalara erişim\" izni verilmedi",
                JsonObject(mapOf("reason" to JsonPrimitive("all_files"))),
            )
        }
        val p = req.params
        return when (req.method) {
            "fs.roots" -> buildJsonObject {
                put("separator", JsonPrimitive(fs.separator))
                put("roots", JsonArray(fs.roots().map { it.toJson() }))
            }
            "fs.list" -> fitListing(fs.list(p.string("path"), p.optBool("showHidden") ?: false)).toJson()
            "fs.stat" -> {
                val (e, path) = fs.stat(p.string("path"))
                JsonObject(e.toJson() + ("path" to JsonPrimitive(path.toString())))
            }
            "fs.mkdir" -> {
                fs.mkdir(p.string("path"))
                EMPTY
            }
            "fs.rename" -> buildJsonObject { put("path", JsonPrimitive(fs.rename(p.string("path"), p.string("newName")))) }
            "fs.delete" -> delete(p)
            else -> throw RpcException(ErrorCodes.UNKNOWN_METHOD, "bilinmeyen metot: ${req.method}")
        }
    }

    private fun delete(p: JsonObject?): JsonElement {
        val paths = (p?.get("paths") as? JsonArray)?.map {
            (it as? JsonPrimitive)?.takeIf { x -> x.isString }?.content ?: throw invalidParams("paths metin listesi olmalı")
        } ?: throw invalidParams("paths gerekli")
        if (paths.isEmpty() || paths.size > MAX_DELETE_PATHS) throw invalidParams("paths 1-500 yol içermeli")
        if (p.optBool("permanent") != true) {
            throw RpcException(
                ErrorCodes.UNAVAILABLE, "Bu cihazda Geri Dönüşüm Kutusu yok; kalıcı silmeyi kullanın",
                JsonObject(mapOf("reason" to JsonPrimitive("no_recycle"))),
            )
        }
        val results = paths.map { path ->
            val code = try {
                fs.deletePermanent(path)
                null
            } catch (e: RpcException) {
                e.code
            }
            buildJsonObject {
                put("path", JsonPrimitive(path))
                put("ok", JsonPrimitive(code == null))
                code?.let { put("code", JsonPrimitive(it)) }
            }
        }
        return buildJsonObject { put("results", JsonArray(results)) }
    }

    private companion object {
        const val MAX_DELETE_PATHS = 500
        val EMPTY = JsonObject(emptyMap())
    }
}

package io.rcontrol.agent.fs

import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import java.time.Instant
import java.time.temporal.ChronoUnit

/** `fs.roots` girdisi; [kind] `drive|desktop|documents|downloads|pictures`. */
data class Root(val path: String, val label: String, val kind: String, val totalBytes: Long? = null, val freeBytes: Long? = null) {
    fun toJson(): JsonObject = buildJsonObject {
        put("path", JsonPrimitive(path))
        put("label", JsonPrimitive(label))
        put("kind", JsonPrimitive(kind))
        totalBytes?.let { put("totalBytes", JsonPrimitive(it)) }
        freeBytes?.let { put("freeBytes", JsonPrimitive(it)) }
    }
}

/** §5.8 Girdi. [type] `file|dir|link`; [linkTarget] bağda `file|dir`, kırık bağda null. */
data class Entry(
    val name: String,
    val type: String,
    val linkTarget: String?,
    val size: Long,
    val modified: Instant,
    val hidden: Boolean,
    val readOnly: Boolean,
) {
    fun toJson(): JsonObject = buildJsonObject {
        put("name", JsonPrimitive(name))
        put("type", JsonPrimitive(type))
        put("linkTarget", linkTarget?.let(::JsonPrimitive) ?: JsonNull)
        put("size", JsonPrimitive(size))
        put("modified", JsonPrimitive(modified.truncatedTo(ChronoUnit.SECONDS).toString()))
        put("hidden", JsonPrimitive(hidden))
        put("readOnly", JsonPrimitive(readOnly))
    }
}

/** `fs.list` sonucu. */
data class Listing(val path: String, val entries: List<Entry>, val truncated: Boolean) {
    fun toJson(): JsonObject = buildJsonObject {
        put("path", JsonPrimitive(path))
        put("entries", kotlinx.serialization.json.JsonArray(entries.map { it.toJson() }))
        put("truncated", JsonPrimitive(truncated))
    }
}

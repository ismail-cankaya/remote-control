package io.rcontrol.agent.protocol

import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject

/** Dört mesaj türü (protocol/README.md §2). */
sealed interface Message

/** İstek; çözülen istekte `params` yoksa boş nesnedir. */
data class Request(val id: Long, val method: String, val params: JsonObject?) : Message

/** Başarılı yanıt; `result` herhangi bir JSON değeri (`JsonNull` dahil). */
data class Response(val id: Long, val result: JsonElement) : Message

/**
 * Hata yanıtı. Çözülemeyen mesaja verilen yanıtta `id` 0'dır (Go ajanıyla aynı);
 * protokol `id`'yi zorunlu tutar.
 */
data class ErrorResponse(val id: Long, val error: RpcError) : Message

/** Olay; çözülen olayda `data` yoksa boş nesnedir. */
data class Event(val event: String, val data: JsonObject?) : Message

/** Hata gövdesi; `data: null` alan yokmuş gibi işlenir. */
data class RpcError(val code: String, val message: String, val data: JsonElement? = null)

package io.rcontrol.agent.server

import io.rcontrol.agent.protocol.ErrorCodes
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/**
 * Misafir (ADR-0097): süreli, yalnız ekranı izleyebilen kumanda. Listede olmayan metot ve olay
 * kendiliğinden kapalıdır; `/files` ve `/alerts` misafirin token'ını tanımaz.
 */
internal val GUEST_METHODS = setOf(
    "device.info", "device.capabilities",
    "screen.monitors", "screen.start", "screen.answer", "screen.configure", "screen.stop",
)

internal val GUEST_EVENTS = setOf(
    "screen.consentPending", "screen.resized", "screen.stopped", "device.capabilitiesChanged",
)

internal fun guestDenied() = RpcException(
    ErrorCodes.PERMISSION_DENIED, "Misafir yalnız ekranı izleyebilir",
    JsonObject(mapOf("reason" to JsonPrimitive("guest"))),
)

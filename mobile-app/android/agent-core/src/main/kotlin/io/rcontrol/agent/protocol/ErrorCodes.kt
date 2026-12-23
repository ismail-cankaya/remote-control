package io.rcontrol.agent.protocol

/** Hata kodları (protocol/README.md §3). */
object ErrorCodes {
    const val INVALID_MESSAGE = "invalid_message"
    const val UNKNOWN_METHOD = "unknown_method"
    const val INVALID_PARAMS = "invalid_params"
    const val UNAUTHORIZED = "unauthorized"
    const val PERMISSION_DENIED = "permission_denied"
    const val UNSUPPORTED_VERSION = "unsupported_version"
    const val UNAVAILABLE = "unavailable"
    const val INTERNAL = "internal"
    const val NOT_FOUND = "not_found"
    const val CONFLICT = "conflict"
    const val TRANSPORT_UNSUPPORTED = "transport_unsupported"
    const val TOO_LARGE = "too_large"

    val ALL: List<String> = listOf(
        INVALID_MESSAGE, UNKNOWN_METHOD, INVALID_PARAMS, UNAUTHORIZED, PERMISSION_DENIED,
        UNSUPPORTED_VERSION, UNAVAILABLE, INTERNAL, NOT_FOUND, CONFLICT,
        TRANSPORT_UNSUPPORTED, TOO_LARGE,
    )
}

/** Tipli protokol hatası; [code] §3'teki kodlardan biridir. */
class ProtocolException(val code: String, message: String) : Exception(message)

internal fun invalid(message: String) = ProtocolException(ErrorCodes.INVALID_MESSAGE, message)

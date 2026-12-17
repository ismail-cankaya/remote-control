package io.rcontrol.agent.identity

/** Ajanın `hello` / `device.info` kimliği (protocol/README.md §4). */
data class Identity(
    val deviceId: String,
    val deviceName: String,
    val platform: String = "android",
    val appVersion: String,
)

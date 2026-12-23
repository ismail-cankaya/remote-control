package io.rcontrol.agent.calls

/** Telefonun zil kipi; Android tarafı `app` modülünde. */
interface Ringer {
    /** `AudioManager.ringerMode` (0 sessiz, 1 titreşim, 2 normal). */
    var mode: Int

    /** Rahatsız Etmeyin açık mı; açıkken [mode] gerçek kipi göstermez. */
    val doNotDisturb: Boolean

    /** Kipi biz değiştirdik; süreç ölse de kalmalıdır. */
    var held: Boolean
}

/**
 * Arama süresince zili kısar, sonra geri getirir (ADR-0060 §4). Yalnız normal → titreşim: sessiz kip
 * Rahatsız Etmeyin'i de açar ve erişim arada geri alınırsa geri dönülemez.
 */
class RingerHold(private val ringer: Ringer) {
    /** Zil artık ses çıkarmıyorsa true. */
    @Synchronized
    fun quiet(): Boolean {
        if (ringer.mode != NORMAL) return true
        ringer.held = true // önce yazılır: süreç değiştirirken ölebilir
        runCatching { ringer.mode = VIBRATE }
        return ringer.mode != NORMAL
    }

    /** Kipi bu arada kullanıcı değiştirdiyse onunki kalır. */
    @Synchronized
    fun restore() {
        // Rahatsız Etmeyin açıkken kip değiştirmek onu kapatır; bitince yeniden çağrılır.
        if (!ringer.held || ringer.doNotDisturb) return
        if (ringer.mode == VIBRATE && runCatching { ringer.mode = NORMAL }.isFailure) return
        ringer.held = false
    }

    private companion object {
        const val VIBRATE = 1
        const val NORMAL = 2
    }
}

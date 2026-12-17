package io.rcontrol.agent.device

import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.asSharedFlow

/**
 * İzinleri her okumada tazeler: kullanıcı izni uygulamayı açmadan sistem Ayarları'ndan verip
 * geri alabilir; önbellekteki değer `fs.*` kapısını ve `device.capabilities`'i bayatlatırdı.
 * Önceki okumadan farklıysa [changes]'e yayar (→ `device.capabilitiesChanged`).
 */
class LivePermissions(private val read: () -> Permissions) {
    @Volatile
    private var last: Permissions = read()

    private val _changes = MutableSharedFlow<Unit>(extraBufferCapacity = 8)
    val changes: SharedFlow<Unit> = _changes.asSharedFlow()

    /** Taze okuma; değiştiyse yayar. */
    fun current(): Permissions {
        val p = read()
        val changed = synchronized(this) {
            (p != last).also { if (it) last = p }
        }
        if (changed) _changes.tryEmit(Unit)
        return p
    }
}

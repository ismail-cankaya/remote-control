package io.rcontrol.mobile.screen

import android.app.Activity
import android.content.Intent
import android.os.Bundle

/**
 * Ekran kaydı onayı için şeffaf etkinlik (ADR-0030 §1). Kilit ekranı üstünde açılır ve ekranı
 * uyandırır; sistemin onay penceresini başlatıp sonucu [ProjectionHolder]'a verir.
 */
class ConsentActivity : Activity() {
    private var delivered = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setShowWhenLocked(true)
        setTurnScreenOn(true)
        if (savedInstanceState == null) {
            @Suppress("DEPRECATION")
            startActivityForResult(ProjectionHolder.consentIntent(this), REQUEST)
        }
    }

    @Deprecated("Activity Result API Flutter dışı etkinlikte gereksiz")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQUEST) {
            delivered = true
            ProjectionHolder.onConsentResult(resultCode, data)
            finish()
        }
    }

    override fun onDestroy() {
        if (!delivered && isFinishing) ProjectionHolder.onConsentResult(RESULT_CANCELED, null)
        super.onDestroy()
    }

    private companion object {
        const val REQUEST = 4780
    }
}

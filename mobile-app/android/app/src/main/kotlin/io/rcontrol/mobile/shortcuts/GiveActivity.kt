package io.rcontrol.mobile.shortcuts

import android.app.Activity
import android.app.AlertDialog
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.os.Bundle
import android.util.Log
import android.widget.Toast
import io.rcontrol.agent.quick.QuickAction
import io.rcontrol.agent.quick.QuickClient
import io.rcontrol.agent.quick.QuickPerson
import io.rcontrol.agent.quick.QuickResult
import io.rcontrol.mobile.R
import io.rcontrol.mobile.agent.AgentService
import io.rcontrol.mobile.localized
import io.rcontrol.mobile.openBluetoothBridge
import java.util.Date
import kotlin.concurrent.thread

/**
 * "Bilgisayarı ver" düğmesinin penceresi (ADR-0102). Birden çok kişi varsa kime verildiğini sorar,
 * tek kişide sormadan verir. Flutter başlatılmaz.
 */
class GiveActivity : Activity() {
    private var dialog: AlertDialog? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Ekran dönünce ya da süreç yeniden kurulunca iş kendiliğinden yinelenmez.
        if (savedInstanceState != null) return finish()
        if (AgentService.lock(this).closed("app")) {
            Toast.makeText(this, localized(R.string.function_locked), Toast.LENGTH_SHORT).show()
            return finish()
        }
        give(null)
    }

    private fun give(kid: String?) {
        show { setMessage(localized(R.string.shortcut_busy)) }
        val app = applicationContext
        HomeShortcuts.show(app, HomeShortcuts.Status(QuickAction.CHILD, app.localized(R.string.shortcut_busy), null))
        thread(name = "give") {
            var people = emptyList<QuickPerson>()
            val result = try {
                HomeShortcuts.store(app).target()?.let { target ->
                    val version = app.packageManager.getPackageInfo(app.packageName, 0).versionName.orEmpty()
                    val client = QuickClient(target, version, tunnel = { openBluetoothBridge(app, it) })
                    client.run(QuickAction.CHILD, kid).also { people = client.people }
                }
            } catch (e: Exception) {
                Log.w("Shortcuts", "verilemedi", e)
                QuickResult.FAILED
            }
            runOnUiThread { done(app, result, people) }
        }
    }

    private fun done(app: Context, result: QuickResult?, people: List<QuickPerson>) {
        if (result == QuickResult.CHOOSE) {
            HomeShortcuts.targetChanged(app) // düğmede "Bağlanıyor" kalmasın
            if (!isFinishing && !isDestroyed) choose(people)
            return
        }
        val text = app.localized(if (result == null) R.string.shortcut_choose else HomeShortcuts.message(result))
        HomeShortcuts.show(app, HomeShortcuts.Status(QuickAction.CHILD, text, Date()))
        Toast.makeText(app, text, Toast.LENGTH_SHORT).show()
        finish()
    }

    private fun choose(people: List<QuickPerson>) = show {
        setTitle(localized(R.string.give_who))
        setItems(people.map { it.name }.toTypedArray()) { _, i -> give(people[i].id) }
        setNegativeButton(localized(R.string.give_cancel)) { _, _ -> finish() }
    }

    private fun show(build: AlertDialog.Builder.() -> Unit) {
        val night = resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
        val theme = if (night) android.R.style.Theme_DeviceDefault_Dialog_Alert else android.R.style.Theme_DeviceDefault_Light_Dialog_Alert
        dialog?.dismiss()
        dialog = AlertDialog.Builder(this, theme).apply(build).setOnCancelListener { finish() }.show()
    }

    override fun onDestroy() {
        dialog?.dismiss()
        super.onDestroy()
    }

    companion object {
        fun intent(ctx: Context): Intent = Intent(ctx, GiveActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
    }
}

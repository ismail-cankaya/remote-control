package io.rcontrol.mobile

import android.app.Activity
import android.app.KeyguardManager
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.os.Build
import android.os.CancellationSignal
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyInfo
import android.security.keystore.KeyPermanentlyInvalidatedException
import android.security.keystore.KeyProperties
import android.util.Base64
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.security.KeyFactory
import java.security.KeyPairGenerator
import java.security.KeyStore
import java.security.PrivateKey
import java.security.Signature
import java.security.spec.ECGenParameterSpec

/**
 * Hızlı işlemlerin parmak izi onayı (rc_ui `QuickApprover`, ADR-0076). Anahtar Keystore'dadır ve
 * her imzada parmak izi ya da ekran kilidi ister; bilgisayar imzayı doğrular.
 */
class ApproveChannel(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private var methods: MethodChannel? = null
    private var cancel: CancellationSignal? = null
    private val store by lazy { KeyStore.getInstance(KEYSTORE).apply { load(null) } }

    fun register(messenger: BinaryMessenger) {
        methods = MethodChannel(messenger, "rc/approve").also { it.setMethodCallHandler(this) }
    }

    fun dispose() {
        methods?.setMethodCallHandler(null)
        methods = null
        cancel?.cancel()
        cancel = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val alias = PREFIX + (call.argument<String>("deviceId") ?: "")
        try {
            when (call.method) {
                "available" -> result.success(available())
                "has" -> result.success(store.containsAlias(alias))
                "fingerprint" -> result.success(fingerprint())
                "pin" -> result.success(Build.VERSION.SDK_INT >= 30 && available())
                "create" -> result.success(create(alias, call.argument<Boolean>("onlyFingerprint") == true))
                "delete" -> {
                    store.deleteEntry(alias)
                    result.success(null)
                }
                "sign" -> sign(
                    alias, call.argument<String>("text")!!, call.argument<String>("title")!!,
                    call.argument<String>("subtitle"), call.argument<String>("cancel")!!, result,
                )
                else -> result.notImplemented()
            }
        } catch (e: KeyPermanentlyInvalidatedException) {
            store.deleteEntry(alias) // parmak izi ya da ekran kilidi değişti
            result.error("invalidated", null, null)
        } catch (e: Exception) {
            Log.w(TAG, "onay yapılamadı", e)
            result.error("failed", null, null)
        }
    }

    private fun available(): Boolean = if (Build.VERSION.SDK_INT >= 30) {
        activity.getSystemService(KeyguardManager::class.java).isDeviceSecure
    } else {
        fingerprint()
    }

    /** Anahtar açabilecek güçte bir parmak izi kayıtlı. */
    private fun fingerprint(): Boolean {
        val m = activity.getSystemService(BiometricManager::class.java)
        @Suppress("DEPRECATION")
        val state = if (Build.VERSION.SDK_INT >= 30) m.canAuthenticate(BiometricManager.Authenticators.BIOMETRIC_STRONG) else m.canAuthenticate()
        return state == BiometricManager.BIOMETRIC_SUCCESS
    }

    private fun create(alias: String, onlyFingerprint: Boolean): String {
        val spec = KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_SIGN)
            .setAlgorithmParameterSpec(ECGenParameterSpec("secp256r1"))
            .setDigests(KeyProperties.DIGEST_SHA256)
            .setUserAuthenticationRequired(true)
        // 0: her imzada yeniden. Android 10'da varsayılan da budur, yalnız parmak iziyle. Yalnız parmak
        // iziyle açılan anahtar, telefona yeni parmak izi eklenince geçersiz olur.
        if (Build.VERSION.SDK_INT >= 30) {
            val pin = if (onlyFingerprint) 0 else KeyProperties.AUTH_DEVICE_CREDENTIAL
            spec.setUserAuthenticationParameters(0, KeyProperties.AUTH_BIOMETRIC_STRONG or pin)
        }
        val keys = KeyPairGenerator.getInstance(KeyProperties.KEY_ALGORITHM_EC, KEYSTORE)
        keys.initialize(spec.build())
        return Base64.encodeToString(keys.generateKeyPair().public.encoded, Base64.NO_WRAP)
    }

    /** Anahtar telefon şifresiyle de açılıyor; onay penceresi anahtarın kuralına uymalıdır. */
    private fun takesPin(key: PrivateKey): Boolean = Build.VERSION.SDK_INT >= 30 &&
        KeyFactory.getInstance(key.algorithm, KEYSTORE).getKeySpec(key, KeyInfo::class.java)
            .userAuthenticationType and KeyProperties.AUTH_DEVICE_CREDENTIAL != 0

    private fun sign(alias: String, text: String, title: String, subtitle: String?, cancelLabel: String, result: MethodChannel.Result) {
        val key = store.getKey(alias, null) as? PrivateKey ?: return result.error("invalidated", null, null)
        val signature = Signature.getInstance("SHA256withECDSA").apply { initSign(key) }
        val prompt = BiometricPrompt.Builder(activity).setTitle(title)
        if (!subtitle.isNullOrEmpty()) prompt.setSubtitle(subtitle)
        val signal = CancellationSignal()
        if (Build.VERSION.SDK_INT >= 30 && takesPin(key)) {
            prompt.setAllowedAuthenticators(BiometricManager.Authenticators.BIOMETRIC_STRONG or BiometricManager.Authenticators.DEVICE_CREDENTIAL)
        } else {
            if (Build.VERSION.SDK_INT >= 30) prompt.setAllowedAuthenticators(BiometricManager.Authenticators.BIOMETRIC_STRONG)
            prompt.setNegativeButton(cancelLabel, activity.mainExecutor) { _, _ -> signal.cancel() }
        }
        cancel?.cancel()
        cancel = signal
        prompt.build().authenticate(
            BiometricPrompt.CryptoObject(signature), signal, activity.mainExecutor,
            object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(r: BiometricPrompt.AuthenticationResult) {
                    try {
                        val s = r.cryptoObject!!.signature!!
                        s.update(text.toByteArray())
                        result.success(Base64.encodeToString(s.sign(), Base64.NO_WRAP))
                    } catch (e: Exception) {
                        Log.w(TAG, "imzalanamadı", e)
                        result.error("failed", null, null)
                    }
                }

                // Vazgeçme, çok deneme, sensör yok. Tanınmayan parmakta pencere açık kalır.
                override fun onAuthenticationError(code: Int, message: CharSequence?) = result.success(null)
            },
        )
    }

    private companion object {
        const val TAG = "RcApprove"
        const val KEYSTORE = "AndroidKeyStore"
        const val PREFIX = "rc-approve-"
    }
}

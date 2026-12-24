package io.rcontrol.mobile.agent

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.content.pm.PackageManager
import android.os.Binder
import android.os.IBinder
import android.os.Parcel
import android.os.Process
import android.os.RemoteException
import io.rcontrol.agent.netguard.GuardConnection
import io.rcontrol.agent.netguard.GuardEngine
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import java.io.IOException

/**
 * Ayrı uygulamadaki Güvenlik ağı motoruna Binder bağlantısı (ADR-0087). İki yanda da imza
 * denetlenir; bağlı kaldıkça Android motorun sürecini ayakta tutar.
 */
class BinderGuardEngine(private val ctx: Context) : GuardEngine {
    override fun installed(): Boolean = try {
        ctx.packageManager.getPackageInfo(PACKAGE, 0)
        true
    } catch (_: PackageManager.NameNotFoundException) {
        false
    }

    override suspend fun connect(onEvent: (String) -> Unit): GuardConnection {
        if (ctx.packageManager.checkSignatures(ctx.packageName, PACKAGE) != PackageManager.SIGNATURE_MATCH) {
            throw IOException("motor yok ya da başka anahtarla imzalı")
        }
        val bound = CompletableDeferred<IBinder?>()
        val lost = CompletableDeferred<Unit>()
        val sc = object : ServiceConnection {
            override fun onServiceConnected(name: ComponentName, b: IBinder) {
                bound.complete(b)
            }

            override fun onServiceDisconnected(name: ComponentName) = end()
            override fun onBindingDied(name: ComponentName) = end()
            override fun onNullBinding(name: ComponentName) = end()

            private fun end() {
                bound.complete(null)
                lost.complete(Unit)
            }
        }
        val c = Connection(ctx, sc, lost)
        val ok = try {
            ctx.bindService(Intent(ACTION).setPackage(PACKAGE), sc, Context.BIND_AUTO_CREATE)
        } catch (e: SecurityException) {
            false
        }
        try {
            if (!ok) throw IOException("bağlanılamadı")
            c.binder = withTimeoutOrNull(BIND_MS) { bound.await() } ?: throw IOException("motor açılmadı")
            c.listen(onEvent)
            return c
        } catch (e: Throwable) {
            c.close() // başarısız bağlamada da çözülmeli
            throw e
        }
    }

    private class Connection(
        private val ctx: Context, private val sc: ServiceConnection, private val gone: CompletableDeferred<Unit>,
    ) : GuardConnection {
        lateinit var binder: IBinder

        override suspend fun lost() = gone.await()

        override fun close() {
            runCatching { ctx.unbindService(sc) }
        }

        override suspend fun call(line: String): String =
            transact(CALL) { writeByteArray(line.toByteArray()) }.let { String(it ?: throw IOException("boş yanıt")) }

        suspend fun listen(onEvent: (String) -> Unit) {
            transact(LISTEN) {
                writeStrongBinder(object : Binder() {
                    override fun onTransact(code: Int, data: Parcel, reply: Parcel?, flags: Int): Boolean {
                        if (code != CALL) return super.onTransact(code, data, reply, flags)
                        data.enforceInterface(DESCRIPTOR)
                        // Bu Binder yalnız motora verildi; yine de yalnız aynı imzadan alınır.
                        val same = ctx.packageManager.checkSignatures(Process.myUid(), getCallingUid())
                        if (same == PackageManager.SIGNATURE_MATCH) data.createByteArray()?.let { onEvent(String(it)) }
                        return true
                    }
                })
            }
        }

        private suspend fun transact(code: Int, write: Parcel.() -> Unit): ByteArray? = withContext(Dispatchers.IO) {
            val data = Parcel.obtain()
            val reply = Parcel.obtain()
            try {
                data.writeInterfaceToken(DESCRIPTOR)
                data.write()
                if (!binder.transact(code, data, reply, 0)) throw IOException("bilinmeyen işlem")
                reply.readException()
                if (code == CALL) reply.createByteArray() else null
            } catch (e: RemoteException) { // süreç bitti ya da mesaj Binder sınırını aştı
                throw IOException("motora ulaşılamadı", e)
            } catch (e: RuntimeException) { // imza uyuşmuyor ya da motorda hata
                throw IOException("motor reddetti", e)
            } finally {
                data.recycle()
                reply.recycle()
            }
        }
    }

    companion object {
        const val PACKAGE = "io.networkguard.engine"

        /** VPN iznini isteyen ekran. */
        const val SETUP = "io.networkguard.engine.SETUP"
        private const val ACTION = "io.networkguard.engine.BRIDGE"
        private const val DESCRIPTOR = "io.networkguard.engine.Bridge"
        private const val CALL = IBinder.FIRST_CALL_TRANSACTION
        private const val LISTEN = IBinder.FIRST_CALL_TRANSACTION + 1
        private const val BIND_MS = 10_000L
    }
}

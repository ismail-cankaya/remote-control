package io.rcontrol.agent.sync

import io.rcontrol.agent.backup.AddressPicker
import io.rcontrol.agent.backup.BackupRefused
import io.rcontrol.agent.backup.BackupTarget
import io.rcontrol.agent.backup.canConnect
import java.io.File
import java.io.FileNotFoundException
import java.io.IOException
import java.net.URL
import java.net.URLConnection
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter

data class SyncProgress(
    val total: Int = 0,
    val done: Int = 0,
    /** Bilgisayara giden, telefona gelen, çöpe taşınan ve iki sürümü de tutulan dosyalar. */
    val sent: Int = 0,
    val received: Int = 0,
    val trashed: Int = 0,
    val conflicts: Int = 0,
    /** Yapılamayan ya da o sırada değiştiği için sonraki eşitlemeye kalan. */
    val failed: Int = 0,
    /** Bilgisayarda olamayacak adlar. */
    val skipped: Int = 0,
    val name: String = "",
    val fraction: Double = 0.0,
    val finished: Boolean = false,
    /**
     * connection, unpaired, forbidden, folder (bilgisayardaki klasör yok), local (telefondaki klasör
     * yok), no_space, phone_space, too_many, mass_delete, cancelled.
     */
    val error: String? = null,
    /** `mass_delete`: onay bekleyen silme sayısı. */
    val ask: Int = 0,
)

/** Bir klasör çiftini bir kez eşitler (ADR-0095). Yarıda kesilirse sonraki çalışma sürdürür. */
class SyncRun(
    private val target: BackupTarget,
    private val local: LocalFolder,
    private val state: SyncState,
    /** Kullanıcı toplu silmeyi onayladı. */
    private val allowMass: Boolean,
    private val onProgress: (SyncProgress) -> Unit,
    /** Telefonda yerine konan ya da kaldırılan dosya (medya taraması için). */
    private val onLocalChange: (File) -> Unit = {},
    private val retryDelaysMs: List<Long> = listOf(2_000, 5_000, 15_000),
    reachable: (Pair<String, Int>) -> Boolean = ::canConnect,
    private val connect: (URL) -> URLConnection = URL::openConnection,
    private val now: () -> LocalDateTime = LocalDateTime::now,
) {
    private val picker = AddressPicker(reachable)
    private var address: Pair<String, Int>? = null

    @Volatile
    private var cancelled = false

    @Volatile
    private var remote: SyncRemote? = null
    private val sleeper = Object()
    private var p = SyncProgress()

    private class Unreachable : IOException()

    fun cancel() {
        cancelled = true
        remote?.cancel()
        synchronized(sleeper) { sleeper.notifyAll() }
    }

    fun run(): SyncProgress {
        publish(p)
        val error = try {
            work()
        } catch (e: BackupRefused) {
            e.code
        } catch (_: FolderUnreadable) {
            "local"
        } catch (_: Unreachable) {
            if (cancelled) "cancelled" else "connection"
        } finally {
            state.save()
        }
        publish(p.copy(finished = true, error = error, name = "", fraction = 0.0))
        return p
    }

    private fun work(): String? {
        local.list() // klasör yoksa bilgisayara hiç bağlanma
        val there = retry { it.list() }
        // Yerel liste sonra okunur: uzak liste sürerken değişen dosya kaçmasın.
        val here = local.list()
        val plan = planSync(here, there, state.all())
        val mass = massDelete(plan, here.count { !syncIgnored(it.path) }, there.count { !syncIgnored(it.path) }, state.size)
        if (mass > 0 && !allowMass) {
            p = p.copy(ask = mass)
            return "mass_delete"
        }
        plan.adopted.forEach(state::put)
        plan.forgotten.forEach(state::remove)
        publish(p.copy(total = plan.ops.size, skipped = plan.skipped.size))
        for (op in plan.ops) {
            if (cancelled) return "cancelled"
            publish(p.copy(name = op.path.substringAfterLast('/'), fraction = 0.0))
            try {
                apply(op)
            } catch (e: BackupRefused) {
                if (e.code in FATAL) throw e
                p = p.copy(failed = p.failed + 1)
            } catch (e: Unreachable) {
                throw e
            } catch (e: FolderUnreadable) {
                p = p.copy(failed = p.failed + 1)
            } catch (_: IOException) { // dosya arada değişti, silindi ya da telefonda yazılamadı
                p = p.copy(failed = p.failed + 1)
            } catch (_: IllegalArgumentException) { // geçersiz ad
                p = p.copy(failed = p.failed + 1)
            }
            publish(p.copy(done = p.done + 1, fraction = 1.0))
            state.saveSometimes()
        }
        local.purge()
        return null
    }

    private fun apply(op: SyncOp) {
        when (op) {
            is SyncOp.TrashRemote -> {
                if (local.stamp(op.path) != null) throw FileChanged(op.path) // yeniden oluştu
                retry { it.trash(op.remote) }
                state.remove(op.path)
                p = p.copy(trashed = p.trashed + 1)
            }
            is SyncOp.TrashLocal -> {
                local.trash(op.path, op.local.stamp)
                onLocalChange(local.file(op.path))
                state.remove(op.path)
                p = p.copy(trashed = p.trashed + 1)
            }
            is SyncOp.Upload -> upload(op.path, op.local, op.old)
            is SyncOp.Download -> download(op.path, op.remote, op.old)
            is SyncOp.Compare -> compare(op)
        }
    }

    private fun upload(path: String, f: SyncFile, old: SyncFile?) {
        val there = retry { r -> r.upload(path, f, old, { local.file(f.path).inputStream() }, step(f.size)) }
        state.put(Known(path, f.stamp, there))
        p = p.copy(sent = p.sent + 1)
    }

    private fun download(path: String, f: SyncFile, old: SyncFile?) {
        if (local.freeSpace() < f.size + KEEP_FREE) throw BackupRefused("phone_space")
        val part = local.part(f)
        if (part.length() != f.size || f.size == 0L) retry { it.download(f, part, step(f.size)) }
        val here = try {
            local.place(part, f, path, old)
        } catch (e: FileChanged) {
            part.delete()
            throw e
        }
        onLocalChange(local.file(path))
        state.put(Known(path, here, f.stamp))
        p = p.copy(received = p.received + 1)
    }

    private fun compare(op: SyncOp.Compare) {
        if (op.local.size == op.remote.size && local.hash(op.local.path) == retry { it.hash(op.remote.path) }) {
            state.put(Known(op.path, op.local.stamp, op.remote.stamp))
            return
        }
        // Bilgisayardaki adını korur, telefondaki yeni adla iki yanda da durur.
        val stamp = now().format(STAMP)
        val aside = local.setAside(op.local.path, op.local.stamp, stamp)
        onLocalChange(local.file(op.local.path))
        onLocalChange(local.file(aside))
        p = p.copy(conflicts = p.conflicts + 1)
        download(op.path, op.remote, null)
        upload(aside, op.local.copy(path = aside), null)
    }

    private var shown = 0L

    private fun step(size: Long) = { at: Long ->
        val t = System.nanoTime() / 1_000_000
        if (t - shown >= STEP_MS) {
            shown = t
            publish(p.copy(fraction = if (size == 0L) 1.0 else at.toDouble() / size))
        }
    }

    /** Bağlantı koparsa yeniden dener; olmazsa [Unreachable]. */
    private fun <T> retry(block: (SyncRemote) -> T): T {
        var attempt = 0
        while (!cancelled) {
            val r = remote ?: picker.pick(target.hosts)?.let {
                address = it
                SyncRemote(target, it, connect)
            }?.also { remote = it }
            if (cancelled) break
            if (r != null) {
                try {
                    return block(r)
                } catch (e: BackupRefused) {
                    throw e
                } catch (e: FileChanged) {
                    throw e
                } catch (e: FolderUnreadable) {
                    throw e
                } catch (e: FileNotFoundException) { // telefondan silinmiş ya da okunamıyor
                    throw e
                } catch (e: IOException) {
                    address?.let { picker.failed(it, e) }
                    remote = null
                }
            }
            if (cancelled || attempt >= retryDelaysMs.size) break
            synchronized(sleeper) { if (!cancelled) sleeper.wait(retryDelaysMs[attempt]) }
            attempt++
        }
        throw Unreachable()
    }

    private fun publish(s: SyncProgress) {
        p = s
        onProgress(s)
    }

    private companion object {
        const val STEP_MS = 200L

        /** Telefonda her zaman boş bırakılan yer. */
        const val KEEP_FREE = 100L * 1024 * 1024
        val STAMP: DateTimeFormatter = DateTimeFormatter.ofPattern("yyyy-MM-dd HH.mm")
        val FATAL = setOf("unpaired", "forbidden", "folder", "no_space", "phone_space")
    }
}

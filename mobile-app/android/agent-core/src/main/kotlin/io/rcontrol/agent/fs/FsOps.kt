package io.rcontrol.agent.fs

import io.rcontrol.agent.protocol.ErrorCodes
import io.rcontrol.agent.protocol.MAX_MESSAGE_BYTES
import io.rcontrol.agent.server.RpcException
import java.io.File
import java.io.IOException
import java.nio.file.AccessDeniedException
import java.nio.file.FileAlreadyExistsException
import java.nio.file.FileVisitResult
import java.nio.file.Files
import java.nio.file.InvalidPathException
import java.nio.file.LinkOption
import java.nio.file.NoSuchFileException
import java.nio.file.Path
import java.nio.file.SimpleFileVisitor
import java.nio.file.attribute.BasicFileAttributes
import java.time.Instant

private val NOFOLLOW = arrayOf(LinkOption.NOFOLLOW_LINKS)
private val WINDOWS = File.separatorChar == '\\'
private const val MAX_PATH_LEN = 32767

/**
 * Dosya işlemleri (protocol/README.md §5.8, ADR-0026). Yollar mutlak olmalı; bağlar çözüldükten
 * sonra [forbidden] köklerine (ve gerçek yollarına) eşit veya altındaki her yol `permission_denied`.
 * Gizli = adı `.` ile başlayan girdi. [onChanged] eklenen/silinen yollar için (medya taraması).
 */
class FsOps(
    private val forbidden: List<Path>,
    private val roots: () -> List<Root>,
    private val maxEntries: Int = 10_000,
    private val onChanged: (List<Path>) -> Unit = {},
    val separator: String = File.separator,
) {
    fun roots(): List<Root> = roots.invoke()

    /** Aktarım gibi dış işlemlerin değiştirdiği yolları bildirir (medya taraması). */
    fun changed(paths: List<Path>) = onChanged(paths)

    /** Biçim kuralları; gerçek yol çözümlemesi yapmaz. */
    fun clean(p: String): Path {
        if (p.isEmpty() || p.length > MAX_PATH_LEN || p.contains('\u0000')) throw invalid()
        if (WINDOWS && !(p.length >= 3 && p[0].isLetter() && p[1] == ':' && (p[2] == '\\' || p[2] == '/'))) throw invalid()
        val path = try {
            Path.of(p)
        } catch (e: InvalidPathException) {
            throw invalid()
        }
        if (!path.isAbsolute) throw invalid()
        val rootLen = path.root.toString().length
        val parts = p.substring(rootLen).split(if (WINDOWS) Regex("[\\\\/]") else Regex("/"))
        parts.forEachIndexed { i, c ->
            if (c.isEmpty() && i != parts.lastIndex) throw invalid()
            if (c == "." || c == "..") throw invalid()
        }
        return path
    }

    /** Bağları izleyerek gerçek yola çözer (gezinme, indirme). */
    fun resolve(p: String): Path {
        val c = clean(p)
        checkForbidden(c)
        val real = io { c.toRealPath() }
        checkForbidden(real)
        return real
    }

    /** Son bileşeni izlemeden çözer: gerçek üst klasör + ad (silme, ad değiştirme, oluşturma). */
    fun resolveEntry(p: String): Path {
        val c = clean(p)
        checkForbidden(c)
        val parent = c.parent ?: return resolve(p)
        val e = io { parent.toRealPath() }.resolve(c.fileName.toString())
        checkForbidden(e)
        return e
    }

    fun list(p: String, showHidden: Boolean): Listing {
        val dir = resolve(p)
        if (!Files.isDirectory(dir)) throw invalid()
        val out = ArrayList<Entry>()
        var truncated = false
        io {
            Files.newDirectoryStream(dir).use { ds ->
                for (child in ds) {
                    val name = child.fileName.toString()
                    if (!showHidden && name.startsWith(".")) continue
                    if (out.size == maxEntries) {
                        truncated = true
                        break
                    }
                    entry(child)?.let(out::add)
                }
            }
        }
        return Listing(dir.toString(), out, truncated)
    }

    /** Girdi ve çözülmüş yol. */
    fun stat(p: String): Pair<Entry, Path> {
        val e = resolveEntry(p)
        val entry = if (e.fileName == null) {
            Entry(e.toString(), "dir", null, 0, Instant.EPOCH, false, false)
        } else {
            entry(e) ?: throw notFound()
        }
        return entry to e
    }

    fun mkdir(p: String) {
        val e = resolveEntry(p)
        if (Files.exists(e, *NOFOLLOW)) throw conflict()
        io { Files.createDirectory(e) }
        onChanged(listOf(e))
    }

    /** Yeni tam yolu döner. */
    fun rename(p: String, newName: String): String {
        if (!validName(newName)) throw invalid()
        val src = resolveEntry(p)
        if (!Files.exists(src, *NOFOLLOW)) throw notFound()
        val dst = (src.parent ?: throw invalid()).resolve(newName)
        checkForbidden(dst)
        if (Files.exists(dst, *NOFOLLOW) && !isSameFile(src, dst)) throw conflict()
        io { Files.move(src, dst, LinkOption.NOFOLLOW_LINKS) }
        onChanged(listOf(src, dst))
        return dst.toString()
    }

    /**
     * Kalıcı silme: klasörler içeriğiyle, bağların içine inilmez. Yasak bir klasöre rastlanırsa
     * ona dokunulmaz ve sonuç `permission_denied` olur.
     */
    fun deletePermanent(p: String) {
        val target = resolveEntry(p)
        if (!Files.exists(target, *NOFOLLOW)) throw notFound()
        var blocked = false
        io {
            Files.walkFileTree(target, object : SimpleFileVisitor<Path>() {
                override fun preVisitDirectory(dir: Path, attrs: BasicFileAttributes): FileVisitResult {
                    if (isForbidden(dir)) {
                        blocked = true
                        return FileVisitResult.SKIP_SUBTREE
                    }
                    return FileVisitResult.CONTINUE
                }

                override fun visitFile(file: Path, attrs: BasicFileAttributes): FileVisitResult {
                    Files.delete(file)
                    return FileVisitResult.CONTINUE
                }

                override fun postVisitDirectory(dir: Path, exc: IOException?): FileVisitResult {
                    if (exc != null) throw exc
                    if (!blocked || !isAncestorOfForbidden(dir)) {
                        Files.delete(dir)
                    }
                    return FileVisitResult.CONTINUE
                }
            })
        }
        onChanged(listOf(target))
        if (blocked) throw RpcException(ErrorCodes.PERMISSION_DENIED, "Bu konuma erişim yasak")
    }

    private fun entry(p: Path): Entry? {
        val attrs = try {
            Files.readAttributes(p, BasicFileAttributes::class.java, *NOFOLLOW)
        } catch (e: IOException) {
            return null // liste okunurken silinmiş
        }
        val name = p.fileName.toString()
        val (type, target) = when {
            attrs.isSymbolicLink -> "link" to runCatching {
                if (Files.isDirectory(p)) "dir" else if (Files.exists(p)) "file" else null
            }.getOrNull()
            attrs.isDirectory -> "dir" to null
            else -> "file" to null
        }
        return Entry(
            name = name,
            type = type,
            linkTarget = target,
            size = if (type == "file") attrs.size() else 0,
            modified = attrs.lastModifiedTime().toInstant(),
            hidden = name.startsWith("."),
            readOnly = type != "link" && !Files.isWritable(p),
        )
    }

    private fun forbiddenRoots(): List<Path> =
        forbidden.flatMap { f -> listOfNotNull(f.normalize(), runCatching { f.toRealPath() }.getOrNull()) }

    private fun isForbidden(p: Path): Boolean = forbiddenRoots().any { p.normalize().startsWith(it) }

    private fun isAncestorOfForbidden(p: Path): Boolean = forbiddenRoots().any { it.startsWith(p.normalize()) }

    private fun checkForbidden(p: Path) {
        if (isForbidden(p)) throw RpcException(ErrorCodes.PERMISSION_DENIED, "Bu konuma erişim yasak")
    }

    private fun isSameFile(a: Path, b: Path) = runCatching { Files.isSameFile(a, b) }.getOrDefault(false)

    private fun validName(n: String): Boolean {
        if (n.isEmpty() || n == "." || n == ".." || n.toByteArray().size > 255) return false
        if (n.contains('/') || n.contains('\u0000')) return false
        if (WINDOWS && (n.any { it in "\\:*?\"<>|" } || n.endsWith(".") || n.endsWith(" "))) return false
        return true
    }

    private inline fun <T> io(f: () -> T): T = try {
        f()
    } catch (e: NoSuchFileException) {
        throw notFound()
    } catch (e: FileAlreadyExistsException) {
        throw conflict()
    } catch (e: AccessDeniedException) {
        throw RpcException(ErrorCodes.PERMISSION_DENIED, "İşletim sistemi erişime izin vermedi")
    } catch (e: SecurityException) {
        throw RpcException(ErrorCodes.PERMISSION_DENIED, "İşletim sistemi erişime izin vermedi")
    } catch (e: IOException) {
        throw RpcException(ErrorCodes.INTERNAL, "Dosya işlemi başarısız")
    }

    private companion object {
        fun invalid() = RpcException(ErrorCodes.INVALID_PARAMS, "Geçersiz yol")
        fun notFound() = RpcException(ErrorCodes.NOT_FOUND, "Bulunamadı")
        fun conflict() = RpcException(ErrorCodes.CONFLICT, "Bu adla bir öğe zaten var")
    }
}

/** Faz 3 Go kuralı: yanıt 1 MiB'a (4 KB zarf payıyla) sığana kadar girdileri keser. */
fun fitListing(l: Listing, maxBytes: Int = MAX_MESSAGE_BYTES): Listing {
    val budget = maxBytes - ENVELOPE_RESERVE
    fun size(n: Int) = Listing(l.path, l.entries.subList(0, n), true).toJson().toString().toByteArray().size
    if (size(l.entries.size) <= budget) return l
    var lo = 0
    var hi = l.entries.size
    while (lo < hi) {
        val mid = (lo + hi + 1) / 2
        if (size(mid) <= budget) lo = mid else hi = mid - 1
    }
    return Listing(l.path, l.entries.subList(0, lo).toList(), true)
}

private const val ENVELOPE_RESERVE = 4 shl 10

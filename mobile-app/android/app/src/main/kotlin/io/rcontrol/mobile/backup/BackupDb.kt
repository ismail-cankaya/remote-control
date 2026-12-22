package io.rcontrol.mobile.backup

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import io.rcontrol.agent.backup.BackupItem
import io.rcontrol.agent.backup.BackupLog

/** Hangi fotoğrafın hangi bilgisayara yedeklendiği. Uygulama verisiyle birlikte silinir. */
class BackupDb private constructor(ctx: Context) :
    SQLiteOpenHelper(ctx, ctx.noBackupFilesDir.resolve("photo-backup.db").path, null, 2), BackupLog {

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL(
            "CREATE TABLE done (device TEXT NOT NULL, key TEXT NOT NULL, path TEXT NOT NULL, " +
                "at INTEGER NOT NULL, PRIMARY KEY (device, key))",
        )
        createPending(db)
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        if (oldVersion < 2) createPending(db)
    }

    /** Başlatılıp bitmemiş yedeğin kalanı. */
    private fun createPending(db: SQLiteDatabase) =
        db.execSQL("CREATE TABLE pending (device TEXT NOT NULL, key TEXT NOT NULL, PRIMARY KEY (device, key))")

    fun pending(deviceId: String): Set<String> =
        readableDatabase.rawQuery("SELECT key FROM pending WHERE device = ?", arrayOf(deviceId)).use { c ->
            buildSet { while (c.moveToNext()) add(c.getString(0)) }
        }

    fun setPending(deviceId: String, keys: List<String>) {
        val db = writableDatabase
        db.beginTransaction()
        try {
            db.delete("pending", "device = ?", arrayOf(deviceId))
            for (k in keys) {
                db.insertWithOnConflict(
                    "pending", null, ContentValues().apply { put("device", deviceId); put("key", k) },
                    SQLiteDatabase.CONFLICT_IGNORE,
                )
            }
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
    }

    /** Bu bilgisayara yedeklenenler, yeniden eskiye. */
    fun history(deviceId: String, limit: Int): List<Map<String, Any?>> = readableDatabase.rawQuery(
        "SELECT key, path, at FROM done WHERE device = ? ORDER BY at DESC, rowid DESC LIMIT ?", arrayOf(deviceId, "$limit"),
    ).use { c ->
        buildList {
            while (c.moveToNext()) {
                val (name, size) = c.getString(0).substringBeforeLast('|').let { it.substringBeforeLast('|') to it.substringAfterLast('|') }
                add(mapOf("name" to name, "size" to (size.toLongOrNull() ?: 0L), "path" to c.getString(1), "at" to c.getLong(2)))
            }
        }
    }

    override fun contains(deviceId: String, key: String): Boolean =
        readableDatabase.rawQuery("SELECT 1 FROM done WHERE device = ? AND key = ?", arrayOf(deviceId, key))
            .use { it.moveToFirst() }

    fun keys(deviceId: String): Set<String> =
        readableDatabase.rawQuery("SELECT key FROM done WHERE device = ?", arrayOf(deviceId)).use { c ->
            buildSet { while (c.moveToNext()) add(c.getString(0)) }
        }

    override fun add(deviceId: String, item: BackupItem, path: String) {
        val v = ContentValues().apply {
            put("device", deviceId)
            put("key", item.key)
            put("path", path)
            put("at", System.currentTimeMillis())
        }
        writableDatabase.insertWithOnConflict("done", null, v, SQLiteDatabase.CONFLICT_REPLACE)
        writableDatabase.delete("pending", "device = ? AND key = ?", arrayOf(deviceId, item.key))
    }

    companion object {
        @Volatile
        private var instance: BackupDb? = null

        fun get(ctx: Context): BackupDb =
            instance ?: synchronized(this) { instance ?: BackupDb(ctx.applicationContext).also { instance = it } }
    }
}

package io.rcontrol.mobile.backup

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import io.rcontrol.agent.backup.BackupItem
import io.rcontrol.agent.backup.BackupLog

/** Hangi fotoğrafın hangi bilgisayara yedeklendiği. Uygulama verisiyle birlikte silinir. */
class BackupDb private constructor(ctx: Context) :
    SQLiteOpenHelper(ctx, ctx.noBackupFilesDir.resolve("photo-backup.db").path, null, 1), BackupLog {

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL(
            "CREATE TABLE done (device TEXT NOT NULL, key TEXT NOT NULL, path TEXT NOT NULL, " +
                "at INTEGER NOT NULL, PRIMARY KEY (device, key))",
        )
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) = Unit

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
    }

    companion object {
        @Volatile
        private var instance: BackupDb? = null

        fun get(ctx: Context): BackupDb =
            instance ?: synchronized(this) { instance ?: BackupDb(ctx.applicationContext).also { instance = it } }
    }
}

package com.mycleaningmemories.my_cleaning_memories

import android.app.PendingIntent
import android.content.ContentUris
import android.content.Context
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.net.Uri
import android.os.Bundle
import android.os.Environment
import android.os.StatFs
import android.provider.MediaStore
import android.provider.MediaStore.MediaColumns as Columns

internal enum class TrashAnswer { APPROVED, CANCELLED, NOT_LAUNCHED, LOST }

internal fun trashStatus(answer: TrashAnswer, trashed: Boolean?): String = when {
    answer == TrashAnswer.NOT_LAUNCHED -> "failed"
    answer == TrashAnswer.CANCELLED -> if (trashed == true) "unknown" else "cancelled"
    trashed == true -> "trashed"
    trashed == false && answer == TrashAnswer.APPROVED -> "failed"
    else -> "unknown"
}

internal fun mayContinue(answer: TrashAnswer, statuses: List<String>) =
    answer == TrashAnswer.APPROVED && statuses.isNotEmpty() && statuses.all { it == "trashed" }

internal class TrashStore(private val db: SQLiteDatabase, private val context: Context) {
    companion object { const val LIMIT = 40 }

    init {
        db.execSQL("""CREATE TABLE IF NOT EXISTS trash_run (
            slot INTEGER PRIMARY KEY, operation TEXT NOT NULL, session TEXT NOT NULL,
            started INTEGER NOT NULL, finished INTEGER, before_bytes INTEGER, after_bytes INTEGER)""")
        db.execSQL("""CREATE TABLE IF NOT EXISTS trash_items (
            position INTEGER PRIMARY KEY, volume TEXT NOT NULL, media_id INTEGER NOT NULL,
            video INTEGER NOT NULL, version TEXT NOT NULL, size INTEGER NOT NULL,
            generation INTEGER NOT NULL, added INTEGER, status TEXT NOT NULL, keeper_check INTEGER,
            UNIQUE(volume,media_id))""")
    }

    private fun available(): Long? = try {
        val volume = Environment.getExternalStorageDirectory().canonicalFile
        if (Environment.getExternalStorageState(volume) in
            listOf(Environment.MEDIA_MOUNTED,Environment.MEDIA_MOUNTED_READ_ONLY))
            StatFs(volume.absolutePath).availableBytes.takeIf { it >= 0 } else null
    } catch (_: Exception) { null }

    fun requireIdle() {
        if (current() != null) throw ReviewDenied("cleanup_pending")
    }

    private fun current(): String? = db.rawQuery(
        "SELECT operation FROM trash_run WHERE slot=1 AND finished IS NULL",null
    ).use { if (it.moveToFirst()) it.getString(0) else null }

    private fun Cursor.uri(): Uri {
        val volume = text("volume")!!
        val collection = if (number("video") == 1L) MediaStore.Video.Media.getContentUri(volume)
            else MediaStore.Images.Media.getContentUri(volume)
        return ContentUris.withAppendedId(collection,number("media_id")!!)
    }

    // Trash changes GENERATION_MODIFIED. Bind the result to the original insertion instead.
    private fun Cursor.probe(before: Boolean): Pair<Long,Boolean>? {
        val volume = text("volume")!!
        val version = text("version")!!
        if (MediaStore.getVersion(context,volume) != version) return null
        val projection = arrayOf(Columns._ID,Columns.GENERATION_ADDED,Columns.GENERATION_MODIFIED,
            Columns.SIZE,Columns.IS_PENDING,Columns.IS_TRASHED,Columns.IS_FAVORITE,
            Columns.DISPLAY_NAME,Columns.MIME_TYPE)
        val args = Bundle().apply {
            putInt(MediaStore.QUERY_ARG_MATCH_TRASHED,MediaStore.MATCH_INCLUDE)
        }
        return context.contentResolver.query(uri(),projection,args,null)?.use {
            if (!it.moveToFirst() || it.number(Columns._ID) != number("media_id") ||
                it.number(Columns.SIZE) != number("size") || it.number(Columns.IS_PENDING) != 0L)
                return null
            if (before && !DocumentPolicy.canCleanMedia(number("video"),it.text(Columns.DISPLAY_NAME),
                    it.text(Columns.MIME_TYPE))) throw ReviewDenied("not_media")
            val added = it.number(Columns.GENERATION_ADDED) ?: return null
            val trashed = it.number(Columns.IS_TRASHED) ?: return null
            if (added < 0 || trashed !in 0L..1L || (!before && added != number("added"))) return null
            if (before && (it.number(Columns.GENERATION_MODIFIED) != number("generation") ||
                it.number(Columns.IS_FAVORITE) != 0L || trashed != 0L)) return null
            if (MediaStore.getVersion(context,volume) != version) return null
            added to (trashed == 1L)
        }
    }

    private fun start(plan: CleanupPlan) {
        if (current() != null) throw ReviewDenied("cleanup_pending")
        db.delete("trash_items",null,null)
        db.execSQL("""INSERT OR REPLACE INTO trash_run(slot,operation,session,started,before_bytes)
            VALUES(1,?,?,?,?)""",arrayOf<Any?>(plan.id,plan.session,System.currentTimeMillis(),available()))
        db.execSQL("""INSERT INTO trash_items(volume,media_id,video,version,size,generation,status,keeper_check)
            SELECT volume,media_id,video,source_version,size,generation,'waiting',CASE WHEN copies IS NOT NULL THEN 0 END
            FROM cleanup_candidates WHERE session=? ORDER BY volume,media_id""",arrayOf(plan.session))
        db.rawQuery("SELECT COUNT(*),SUM(size) FROM trash_items",null).use {
            check(it.moveToFirst() && it.getLong(0) == plan.count && it.getLong(1) == plan.bytes)
        }
    }

    fun arm(plan: CleanupPlan, offset: Long, guard: () -> Unit): PendingIntent = db.atomic {
        if (offset == 0L) start(plan)
        check(current() == plan.id)
        val uris = mutableListOf<Uri>()
        val added = mutableListOf<Long>()
        db.rawQuery("""SELECT t.* FROM trash_items t JOIN cleanup_candidates f USING(volume,media_id)
            WHERE t.status='waiting' AND f.session=? AND f.decision='select' AND f.favorite=0 AND f.receipt_locked=0
            AND f.generation=t.generation AND f.video=t.video AND f.size=t.size AND f.source_version=t.version
            ORDER BY t.position LIMIT ?""",arrayOf(plan.session,LIMIT.toString())).use {
            while (it.moveToNext()) {
                check(it.number("position") == offset + uris.size + 1)
                added.add(it.probe(true)?.first ?: throw ReviewDenied("source_changed"))
                uris.add(it.uri())
            }
        }
        check(uris.size.toLong() == minOf(LIMIT.toLong(),plan.count-offset) && uris.isNotEmpty())
        val request = MediaStore.createTrashRequest(context.contentResolver,uris,true)
        for ((index,value) in added.withIndex()) {
            db.execSQL("""UPDATE trash_items SET added=?,status='pending'
                WHERE position=? AND status='waiting'""",arrayOf(value,offset+index+1))
        }
        guard()
        request
    }

    fun reconcile(operation: String, answer: TrashAnswer): Boolean {
        val results = mutableMapOf<Long,String>()
        db.rawQuery("""SELECT * FROM trash_items WHERE status='pending' ORDER BY position""",null).use {
            while (it.moveToNext()) {
                val observed = try { it.probe(false)?.second } catch (_: Exception) { null }
                results[it.number("position")!!] = trashStatus(answer,observed)
            }
        }
        db.atomic {
            check(current() == operation)
            for ((position,status) in results) {
                db.execSQL("""UPDATE trash_items SET status=? WHERE position=? AND status='pending'""",
                    arrayOf<Any>(status,position))
            }
        }
        return mayContinue(answer,results.values.toList())
    }

    fun finish(operation: String) {
        val after = available()
        db.atomic {
            check(current() == operation)
            db.execSQL("UPDATE trash_items SET status='skipped' WHERE status='waiting'")
            db.execSQL("UPDATE trash_items SET status='unknown' WHERE status='pending'")
            // A pre-operation inventory cannot describe the device after a possible move.
            db.execSQL("""DELETE FROM published WHERE EXISTS
                (SELECT 1 FROM trash_items WHERE status IN ('trashed','unknown'))""")
            db.execSQL("""UPDATE trash_run SET finished=?,after_bytes=? WHERE operation=?""",
                arrayOf<Any?>(System.currentTimeMillis(),after,operation))
        }
    }

    fun recover() {
        val operation = current() ?: return
        reconcile(operation,TrashAnswer.LOST)
        finish(operation)
    }

    fun report(offset: Int = 0, expected: String? = null): Map<String,Any?>? {
        require(offset >= 0 && offset % LIMIT == 0)
        val data = mutableMapOf<String,Any?>()
        db.rawQuery("SELECT * FROM trash_run WHERE slot=1 AND finished IS NOT NULL",null).use {
            if (!it.moveToFirst()) return null
            if (expected != null && expected != it.text("operation")) throw ReviewDenied("selection_changed")
            data["operation"] = it.text("operation")
            data["finished"] = it.number("finished")
            data["available"] = it.number("after_bytes")
        }
        data["keepers"] = db.rawQuery("""SELECT MIN(keeper_check) FROM trash_items
            WHERE status='trashed'""",null).use {
            it.moveToFirst()
            if (it.isNull(0)) null else it.getInt(0) == 1
        }
        var count = 0L
        var bytes = 0L
        for (key in listOf("verified","verifiedBytes","failed","unknown","cancelled","skipped")) data[key] = 0L
        db.rawQuery("""SELECT status,COUNT(*),SUM(size) FROM trash_items GROUP BY status""",null).use {
            while (it.moveToNext()) {
                val status = it.getString(0)
                count += it.getLong(1)
                bytes += it.getLong(2)
                if (status == "trashed") {
                    data["verified"] = it.getLong(1)
                    data["verifiedBytes"] = it.getLong(2)
                } else data[status] = it.getLong(1)
            }
        }
        require(offset < count)
        val rows = mutableListOf<Map<String,Any?>>()
        db.rawQuery("""SELECT position,status,size FROM trash_items WHERE position>?
            ORDER BY position LIMIT ?""",arrayOf(offset.toString(),LIMIT.toString())).use {
            while (it.moveToNext()) rows.add(mapOf("position" to it.getLong(0),
                "status" to it.getString(1),"size" to it.getLong(2)))
        }
        return data + mapOf("count" to count,"bytes" to bytes,"offset" to offset,"limit" to LIMIT,"rows" to rows)
    }
}

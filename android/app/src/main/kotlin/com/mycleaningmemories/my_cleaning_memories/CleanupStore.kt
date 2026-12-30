package com.mycleaningmemories.my_cleaning_memories

import android.content.Context
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import java.io.IOException
import java.io.InputStream
import java.util.UUID
import java.util.function.BooleanSupplier

internal fun verifyContent(input: InputStream, size: Long, expected: String, active: BooleanSupplier): Boolean =
    StreamDigest.compute(input, size, active) == expected

internal fun validGroup(expected: Long, seen: Long, keepers: Long) =
    expected >= 2 && seen == expected && keepers > 0 && keepers < seen

internal data class CleanupPlan(
    val session: String, val revision: String, val sources: List<ScanSource>,
    val count: Long, val bytes: Long, val created: Long = android.os.SystemClock.elapsedRealtime(), val id: String = UUID.randomUUID().toString(),
)

internal class CleanupStore(private val db: SQLiteDatabase, private val reviews: ReviewStore) {
    init {
        db.execSQL("""CREATE VIEW IF NOT EXISTS cleanup_candidates AS
            SELECT f.*, c.reviewed_digest, h.done, h.digest, g.copies
            FROM media_choices c JOIN review_items f USING(session,volume,media_id)
            LEFT JOIN hashes h USING(session,volume,media_id)
            LEFT JOIN duplicate_groups g ON g.session=f.session AND g.size=f.size AND g.digest=COALESCE(h.digest,c.reviewed_digest)
            WHERE c.decision='select'""")
    }

    fun count(session: String): Long = db.rawQuery(
        "SELECT COUNT(*) FROM media_choices WHERE session=? AND decision='select'", arrayOf(session)
    ).use { it.moveToFirst(); it.getLong(0) }

    private fun totals(session: String): Map<String,Long> {
        val totals = db.rawQuery("""SELECT COUNT(*),COALESCE(SUM(size),0),COUNT(*)-COUNT(size)
            FROM cleanup_candidates WHERE session=?""",arrayOf(session)).use {
            it.moveToFirst()
            mapOf("count" to it.getLong(0), "bytes" to it.getLong(1), "unknown" to it.getLong(2))
        }
        if (totals["count"] != count(session)) throw ReviewDenied("selection_changed")
        return totals
    }

    fun page(session: String, revision: String, offset: Int): Map<String,Any> {
        val limit = 40
        require(offset >= 0 && offset % limit == 0)
        val totals = totals(session)
        val start = if (offset >= totals.getValue("count")) 0 else offset
        val rows = mutableListOf<Map<String,Any?>>()
        db.rawQuery("""SELECT name,folder,volume,video,size,media_id,decision,favorite,receipt,reasons,receipt_locked
            FROM cleanup_candidates WHERE session=? ORDER BY volume,media_id LIMIT ? OFFSET ?""",
            arrayOf(session,limit.toString(),start.toString())).use {
            while (it.moveToNext()) rows.add(it.reviewRow())
        }
        return totals + mapOf("session" to session,"revision" to revision,"rows" to rows,
            "offset" to start,"limit" to limit)
    }

    // Removing a choice only changes our own queue, even when the source is no longer readable.
    fun remove(session: String, volume: String, id: Long) {
        if (db.delete("media_choices","session=? AND volume=? AND media_id=? AND decision='select'",
            arrayOf(session,volume,id.toString())) != 1) throw ReviewDenied("selection_changed")
    }

    private fun Cursor.verify(context: Context, digest: String, active: BooleanSupplier) {
        val uri = with(reviews) { currentUri(context,forCleanup=true) } ?: throw ReviewDenied("source_changed")
        val input = context.contentResolver.openInputStream(uri) ?: throw ReviewDenied("unverified")
        if (!verifyContent(input,number("size")!!,digest,active)) throw ReviewDenied("content_changed")
        if (with(reviews) { currentUri(context,forCleanup=true) } != uri) throw ReviewDenied("source_changed")
    }

    private fun Cursor.verifyGroup(context: Context, digest: String, active: BooleanSupplier, checkAccess: () -> Unit) {
        var seen = 0L
        var kept = 0L
        db.rawQuery("""SELECT f.*, c.decision AS queued FROM hashes h
            JOIN review_items f USING(session,volume,media_id)
            LEFT JOIN media_choices c USING(session,volume,media_id)
            WHERE h.session=? AND h.size=? AND h.digest=? AND h.done=1""",
            arrayOf(text("session")!!,number("size").toString(),digest)).use {
            while (it.moveToNext()) {
                seen++
                if (it.text("queued") == "select") continue
                checkAccess()
                try {
                    it.verify(context,digest,active)
                } catch (_: ReviewDenied) {
                    throw ReviewDenied("last_copy")
                } catch (_: IOException) {
                    throw ReviewDenied("last_copy")
                }
                kept++
            }
        }
        val copies = number("copies")
        if (copies == null) {
            if (seen != 1L || kept != 0L) throw ReviewDenied("unverified")
        } else if (!validGroup(copies,seen,kept)) throw ReviewDenied("last_copy")
    }

    fun verifyRetained(context: Context, session: String, active: BooleanSupplier, checkAccess: () -> Unit) {
        val groups = mutableSetOf<Pair<Long,String>>()
        db.rawQuery("""SELECT f.* FROM trash_items t JOIN cleanup_candidates f USING(volume,media_id)
            WHERE f.session=? AND t.status='trashed' AND t.keeper_check=0""",arrayOf(session)).use {
            while (it.moveToNext()) {
                val digest = it.text("digest") ?: throw ReviewDenied("last_copy")
                if (groups.add(it.number("size")!! to digest))
                    it.verifyGroup(context,digest,active,checkAccess)
            }
        }
        checkAccess()
        if (groups.isNotEmpty()) db.execSQL("""UPDATE trash_items SET keeper_check=1
            WHERE status='trashed' AND keeper_check=0""")
    }

    fun prepare(context: Context, session: String, revision: String, active: BooleanSupplier,
                checkAccess: () -> Unit, offset: Long = 0, limit: Long = Long.MAX_VALUE, publish: (Long,Long) -> String): Map<String,Any> {
        val totals = totals(session)
        val count = totals.getValue("count")
        if (count == 0L) throw ReviewDenied("selection_changed")
        val result = totals + mapOf("session" to session,"revision" to revision)
        val groups = mutableSetOf<Pair<Long,String>>()
        var checked = offset
        db.rawQuery("""SELECT * FROM cleanup_candidates WHERE session=? ORDER BY volume,media_id LIMIT ? OFFSET ?""",
            arrayOf(session,limit.toString(),offset.toString())).use { row ->
            while (row.moveToNext()) {
                checkAccess()
                fun failed(code: String): Map<String,Any> {
                    checkAccess()
                    return result + mapOf("reason" to code,"volume" to row.text("volume")!!,
                        "id" to row.number("media_id")!!,"offset" to checked / 40 * 40)
                }
                val digest = row.text("reviewed_digest") ?: row.text("digest")
                if (row.number("receipt_locked") != 0L || row.text("decision") != "select" || row.number("favorite") != 0L)
                    return failed("protected")
                if (row.number("copies") != null && row.number("done") == null)
                    return failed("unverified")
                if (digest == null || digest.length != 64 || (row.number("size") ?: 0) <= 0 ||
                    (row.number("done") != null && (row.number("done") != 1L || row.text("digest") != digest)))
                    return failed("unverified")
                try {
                    row.verify(context,digest,active)
                    if ((row.number("copies") != null || row.number("done") != null) &&
                        groups.add(row.number("size")!! to digest))
                        row.verifyGroup(context,digest,active,checkAccess)
                } catch (e: ReviewDenied) {
                    return failed(e.reason)
                } catch (_: IOException) {
                    return failed("unverified")
                } catch (_: IllegalArgumentException) {
                    return failed("source_changed")
                }
                checked++
            }
        }
        checkAccess()
        if (checked - offset != minOf(limit,count-offset) || totals != totals(session)) throw ReviewDenied("selection_changed")
        val videos = db.rawQuery("SELECT COUNT(*) FROM cleanup_candidates WHERE session=? AND video=1",
            arrayOf(session)).use { it.moveToFirst(); it.getLong(0) }
        return result + mapOf("plan" to publish(count,totals.getValue("bytes")),
            "videos" to videos, "batchLimit" to TrashStore.LIMIT)
    }
}

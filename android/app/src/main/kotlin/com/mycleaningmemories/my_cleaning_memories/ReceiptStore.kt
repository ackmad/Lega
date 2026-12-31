package com.mycleaningmemories.my_cleaning_memories

import android.content.Context
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase

internal class ReceiptStore(private val db: SQLiteDatabase, private val reviews: ReviewStore) {
    init {
        db.execSQL("CREATE INDEX IF NOT EXISTS file_identity ON files(volume,media_id,video)")
        db.execSQL("""CREATE TABLE IF NOT EXISTS receipt_queue (
            session TEXT NOT NULL, volume TEXT NOT NULL, media_id INTEGER NOT NULL,
            state TEXT, reasons INTEGER, PRIMARY KEY(session,volume,media_id))""")
        db.execSQL("CREATE INDEX IF NOT EXISTS receipt_pending ON receipt_queue(session,state)")
        db.execSQL("""CREATE TABLE IF NOT EXISTS receipt_runs (
            session TEXT PRIMARY KEY, total INTEGER NOT NULL, checked INTEGER NOT NULL)""")
    }

    fun prepare(session: String) {
        db.execSQL("""INSERT INTO receipt_queue(session,volume,media_id)
            SELECT f.session,f.volume,f.media_id FROM review_items f JOIN photo_tags t USING(session,volume,media_id)
            WHERE f.session=? AND f.video=0 AND (f.receipt_algorithm IS NOT 1 OR f.receipt='failed')
            AND (t.shot_hint IS NOT NULL OR t.source='whatsapp' OR f.receipt IS NOT NULL
              OR f.name LIKE '%transfer%' OR f.name LIKE '%receipt%' OR f.name LIKE '%bukti%'
              OR f.name LIKE '%transaksi%' OR f.name LIKE '%pembayaran%' OR f.name LIKE '%struk%'
              OR f.folder LIKE '%download/%' OR f.folder LIKE '%telegram%' OR f.folder LIKE '%transfer%'
              OR (t.source='unknown' AND f.mime='image/png'))""",arrayOf(session))
        db.execSQL("""INSERT INTO receipt_runs SELECT ?,COUNT(*),0 FROM receipt_queue
            WHERE session=?""",arrayOf(session,session))
    }

    fun status(session: String) = db.rawQuery("SELECT total,checked FROM receipt_runs WHERE session=?",
        arrayOf(session)).use {
        if (!it.moveToFirst()) null else mapOf("ocrTotal" to it.getLong(0),"ocrChecked" to it.getLong(1))
    }

    // During a scan, an unexamined or flagged receipt must remain protected.
    fun canSelectStaged(session: String, volume: String, id: Long): Boolean {
        if (status(session) == null) return false
        return db.rawQuery("""SELECT state FROM receipt_queue
            WHERE session=? AND volume=? AND media_id=?""",
            arrayOf(session,volume,id.toString())).use {
            !it.moveToFirst() || (!it.isNull(0) && it.getString(0) == "clear")
        }
    }

    fun requireStagedChoicesSafe(session: String) {
        if (status(session) == null || db.rawQuery("""SELECT 1 FROM media_choices c
            JOIN receipt_queue q USING(session,volume,media_id)
            WHERE c.session=? AND c.decision='select' AND (q.state IS NULL OR q.state<>'clear')
            LIMIT 1""",arrayOf(session)).use { it.moveToFirst() })
            throw ReviewDenied("receipt_pending")
    }

    private fun inspect(context: Context, reader: ReceiptReader, row: Cursor,
                        manual: Boolean, guard: () -> Unit): ReceiptFinding {
        guard()
        val failed = ReceiptFinding("failed",0)
        val missing = ReceiptFinding("missing",0)
        val result = try {
            val uri = with(reviews) { row.currentUri(context) }
            if (uri == null) {
                if (manual) throw ReviewDenied("source_changed")
                missing
            } else {
                val finding = reader.read(uri,guard)
                if (with(reviews) { row.currentUri(context) } != uri) throw ReviewDenied("source_changed")
                finding
            }
        } catch (e: ReviewDenied) {
            if (manual || e.reason != "source_changed") throw e
            // A source may disappear while the user reviews another completed stage.
            guard()
            missing
        } catch (_: Exception) {
            // Never forward decoder exceptions, file names or OCR contents.
            guard()
            if (!manual && runCatching { with(reviews) { row.currentUri(context) } }.getOrNull() == null)
                missing else failed
        }
        guard()
        return result
    }

    fun readBatch(context: Context, session: String, reader: ReceiptReader, item: ScanItem, guard: () -> Unit) {
        val batch = mutableListOf<Array<Any>>()
        db.rawQuery("""SELECT f.* FROM receipt_queue q JOIN review_items f USING(session,volume,media_id)
            WHERE q.session=? AND q.state IS NULL LIMIT 3""",arrayOf(session)).use { row ->
            while (row.moveToNext()) {
                item.update(session,"receipts",row.text("name"))
                val finding = inspect(context,reader,row,false,guard)
                batch.add(arrayOf(finding.state,finding.reasons,session,row.text("volume")!!,row.number("media_id")!!))
            }
        }
        check(batch.isNotEmpty())
        db.atomic {
            for (values in batch) db.execSQL("""UPDATE receipt_queue SET state=?,reasons=?
                WHERE session=? AND volume=? AND media_id=?""",values)
            db.execSQL("UPDATE receipt_runs SET checked=checked+? WHERE session=?",arrayOf<Any>(batch.size,session))
            guard()
        }
    }

    // Staging never changes published decisions on pause, cancellation or a failed scan.
    fun publish(session: String) {
        val counts = checkNotNull(status(session))
        check(counts["ocrTotal"] == counts["ocrChecked"])
        db.execSQL("""INSERT OR REPLACE INTO receipt_checks(volume,media_id,version,generation,size,algorithm,state,reasons)
            SELECT f.volume,f.media_id,f.source_version,COALESCE(f.generation,-1),COALESCE(f.size,-1),1,
                CASE WHEN f.receipt='failed' AND q.state='clear' THEN 'uncertain' ELSE q.state END,q.reasons
            FROM receipt_queue q JOIN review_items f USING(session,volume,media_id)
            WHERE q.session=? AND q.state IN ('likely','uncertain','failed','clear')
            AND (f.receipt IS NULL OR f.receipt IN ('failed','clear'))""",arrayOf(session))
        discard(session)
        removeProtectedChoices()
    }

    private fun removeProtectedChoices() {
        db.execSQL("""DELETE FROM media_choices WHERE decision='select' AND EXISTS (
            SELECT 1 FROM review_items f WHERE f.session=media_choices.session AND f.volume=media_choices.volume
            AND f.media_id=media_choices.media_id AND f.receipt_locked=1)""")
    }

    fun discard(session: String) {
        db.delete("receipt_queue","session=?",arrayOf(session))
        db.delete("receipt_runs","session=?",arrayOf(session))
    }

    fun prune() {
        db.execSQL("DELETE FROM receipt_queue WHERE session NOT IN (SELECT session FROM scan_sessions)")
        db.execSQL("DELETE FROM receipt_runs WHERE session NOT IN (SELECT session FROM scan_sessions)")
        db.execSQL("""DELETE FROM receipt_checks WHERE NOT EXISTS (
            SELECT 1 FROM files f JOIN scan_sources s USING(session,volume,video)
            WHERE f.volume=receipt_checks.volume AND f.media_id=receipt_checks.media_id AND f.video=0
            AND s.version=receipt_checks.version AND COALESCE(f.generation,-1)=receipt_checks.generation
            AND COALESCE(f.size,-1)=receipt_checks.size)
            AND (state='clear' OR EXISTS (
                SELECT 1 FROM files f WHERE f.volume=receipt_checks.volume
                AND f.media_id=receipt_checks.media_id))""")
    }

    fun change(context: Context, session: String, volume: String, id: Long, unlock: Boolean,
               expected: String?, guard: () -> Unit): String? {
        val key = arrayOf(session,volume,id.toString())
        db.rawQuery("""SELECT * FROM review_items WHERE session=? AND volume=? AND media_id=? AND video=0""",
            key).use { row ->
            if (!row.moveToFirst() || row.text("decision") == "ambiguous" || row.text("decision") != expected ||
                with(reviews) { row.currentUri(context) } == null) throw ReviewDenied("source_changed")
            val identity = arrayOf<Any>(volume,id,row.text("source_version")!!,
                row.number("generation")!!,row.number("size") ?: -1L)
            val finding = if (unlock) null else ReceiptReader(context).use { inspect(context,it,row,true,guard) }
            if (with(reviews) { row.currentUri(context) } == null) throw ReviewDenied("source_changed")
            db.atomic {
                guard()
                if (finding == null) {
                    if (row.number("receipt_locked") != 1L) throw ReviewDenied("source_changed")
                    db.execSQL("""UPDATE receipt_checks SET unlocked_session=? WHERE volume=? AND media_id=?
                        AND version=? AND generation=? AND size=? AND state<>'clear'""",arrayOf(session,*identity))
                } else {
                    // A weaker reading cannot silently remove a previous lock.
                    val old = row.text("receipt")
                    val keep = old == "likely" && finding.state != "likely" ||
                        old == "uncertain" && finding.state in setOf("failed","clear")
                    val state = when {
                        keep -> old
                        old == "failed" && finding.state == "clear" -> "uncertain"
                        else -> finding.state
                    }
                    db.execSQL("""INSERT OR REPLACE INTO receipt_checks
                        (volume,media_id,version,generation,size,algorithm,state,reasons) VALUES(?,?,?,?,?,1,?,?)""",
                        arrayOf(*identity,state,
                            if (keep) row.number("reasons") else finding.reasons))
                }
                removeProtectedChoices()
                guard()
            }
            return finding?.state
        }
    }

    fun summary(session: String) = db.rawQuery("""SELECT COUNT(receipt),COALESCE(SUM(receipt='likely'),0),
        COALESCE(SUM(receipt='uncertain'),0),COALESCE(SUM(receipt='failed'),0)
        FROM review_items WHERE session=? AND video=0""",arrayOf(session)).use {
        it.moveToFirst()
        mapOf("checked" to it.getLong(0),"likely" to it.getLong(1),
            "uncertain" to it.getLong(2),"failed" to it.getLong(3))
    }
}

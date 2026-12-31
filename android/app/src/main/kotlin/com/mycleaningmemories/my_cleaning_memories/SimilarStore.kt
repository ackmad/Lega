package com.mycleaningmemories.my_cleaning_memories

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.graphics.ImageDecoder
import android.net.Uri
import java.io.IOException

internal class SimilarStore(private val db: SQLiteDatabase, private val reviews: ReviewStore) {
    private companion object {
        const val VERSION = "dhash64-oriented-v1"
    }

    init {
        db.execSQL("""CREATE TABLE IF NOT EXISTS visual_runs (
            session TEXT PRIMARY KEY, algorithm TEXT NOT NULL, total INTEGER NOT NULL,
            checked INTEGER NOT NULL, failed INTEGER NOT NULL, skipped INTEGER NOT NULL, pairs INTEGER)""")
        db.execSQL("""CREATE TABLE IF NOT EXISTS visual_features (
            id INTEGER PRIMARY KEY, session TEXT NOT NULL, volume TEXT NOT NULL, media_id INTEGER NOT NULL,
            digest TEXT, done INTEGER NOT NULL, bits INTEGER, sharpness INTEGER, pixels INTEGER,
            UNIQUE(session,volume,media_id), UNIQUE(session,digest))""")
        db.execSQL("CREATE INDEX IF NOT EXISTS visual_queue ON visual_features(session,done)")
        db.execSQL("""CREATE TABLE IF NOT EXISTS visual_pairs (
            session TEXT NOT NULL, ordinal INTEGER NOT NULL, reference INTEGER NOT NULL,
            candidate INTEGER NOT NULL, distance INTEGER NOT NULL, PRIMARY KEY(session,ordinal))""")
    }

    fun discard(session: String) {
        for (table in listOf("visual_pairs","visual_features","visual_runs"))
            db.delete(table,"session=?",arrayOf(session))
    }

    fun prune() {
        for (table in listOf("visual_pairs","visual_features","visual_runs"))
            db.delete(table,"""session NOT IN (SELECT session FROM published UNION
                SELECT session FROM scan_sessions WHERE state <> 'cancelled')""",null)
    }

    fun prepare(session: String, full: Boolean) {
        discard(session)
        // The unique digest keeps one image per known exact copy. NULL digests remain independent.
        db.execSQL("""INSERT OR IGNORE INTO visual_features(session,volume,media_id,digest,done,pixels)
            SELECT f.session,f.volume,f.media_id,h.digest,0,COALESCE(f.width*f.height,0)
            FROM files f LEFT JOIN hashes h USING(session,volume,media_id)
            WHERE f.session=? AND f.video=0 ORDER BY f.volume,f.media_id""",arrayOf(session))
        if (full) db.execSQL("""INSERT OR REPLACE INTO visual_features
            (id,session,volume,media_id,digest,done,bits,sharpness,pixels)
            SELECT v.id,v.session,v.volume,v.media_id,v.digest,1,old.bits,old.sharpness,v.pixels
            FROM visual_features v JOIN files f USING(session,volume,media_id)
            JOIN scan_sources s ON s.session=f.session AND s.volume=f.volume AND s.video=0
            JOIN published p ON p.partial=0
            JOIN visual_runs r ON r.session=p.session AND r.algorithm=?
            JOIN scan_sources prev ON prev.session=p.session AND prev.volume=s.volume AND prev.video=0
                AND prev.version=s.version AND prev.generation<=s.generation
            JOIN files cached ON cached.session=p.session AND cached.volume=f.volume
                AND cached.media_id=f.media_id AND cached.video=0 AND cached.uri=f.uri
                AND cached.generation=f.generation AND cached.size=f.size
            JOIN visual_features old ON old.session=cached.session AND old.volume=cached.volume
                AND old.media_id=cached.media_id AND old.digest IS v.digest
            WHERE v.session=? AND f.generation>0 AND old.bits IS NOT NULL""",arrayOf(VERSION,session))
        db.execSQL("""INSERT INTO visual_runs SELECT ?,?,COUNT(*),COALESCE(SUM(done),0),0,0,NULL
            FROM visual_features WHERE session=?""",arrayOf(session,VERSION,session))
    }

    fun status(session: String): Map<String,Long>? =
        db.rawQuery("""SELECT total,checked,failed,skipped,pairs FROM visual_runs
            WHERE session=? AND algorithm=?""",arrayOf(session,VERSION)).use {
            if (!it.moveToFirst()) return null
            mapOf("visualTotal" to it.getLong(0),"visualChecked" to it.getLong(1),
                "visualFailed" to it.getLong(2),"visualSkipped" to it.getLong(3),
                "visualPairs" to if (it.isNull(4)) -1L else it.getLong(4))
        }

    fun contains(session: String, volume: String, id: Long): Boolean =
        db.rawQuery("""SELECT 1 FROM visual_features v JOIN visual_pairs p
            ON p.session=v.session AND (p.reference=v.id OR p.candidate=v.id)
            WHERE v.session=? AND v.volume=? AND v.media_id=? LIMIT 1""",
            arrayOf(session,volume,id.toString())).use { it.moveToFirst() }

    private fun decode(context: Context, uri: Uri): VisualHash? {
        // ImageDecoder applies encoded orientation before we sample the displayed image.
        val source = ImageDecoder.createSource(context.contentResolver,uri)
        val bitmap = ImageDecoder.decodeBitmap(source) { decoder, _, _ ->
            decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
            decoder.setTargetSize(VisualHash.WIDTH,VisualHash.HEIGHT)
        }
        try {
            val pixels = IntArray(VisualHash.WIDTH * VisualHash.HEIGHT)
            bitmap.getPixels(pixels,0,VisualHash.WIDTH,0,0,VisualHash.WIDTH,VisualHash.HEIGHT)
            return VisualHash.fromPixels(pixels)
        } finally {
            bitmap.recycle()
        }
    }

    fun readBatch(context: Context, session: String, item: ScanItem, guard: () -> Unit) {
        val results = mutableListOf<Pair<Long,VisualHash?>>()
        var failed = 0
        db.rawQuery("""SELECT v.id AS visual_id,f.* FROM visual_features v
            JOIN review_items f USING(session,volume,media_id)
            WHERE v.session=? AND v.done=0 LIMIT 12""",arrayOf(session)).use { row ->
            while (row.moveToNext()) {
                guard()
                item.update(session,"similar",row.text("name"))
                val hash = try {
                    val uri = with(reviews) { row.currentUri(context) } ?: throw IOException()
                    val value = decode(context,uri)
                    if (with(reviews) { row.currentUri(context) } != uri) throw IOException()
                    value
                } catch (_: IOException) {
                    failed++
                    null
                } catch (_: SecurityException) {
                    guard()
                    failed++
                    null
                } catch (_: IllegalArgumentException) {
                    failed++
                    null
                }
                results.add(row.number("visual_id")!! to hash)
            }
        }
        check(results.isNotEmpty())
        db.atomic {
            for ((id,hash) in results) db.execSQL("""UPDATE visual_features SET done=1,bits=?,sharpness=?
                WHERE id=? AND session=? AND done=0""",arrayOf<Any?>(hash?.bits,hash?.sharpness,id,session))
            db.execSQL("""UPDATE visual_runs SET checked=checked+?,failed=failed+?,skipped=skipped+?
                WHERE session=?""",arrayOf<Any>(results.size,failed,results.count { it.second==null }-failed,session))
            guard()
        }
    }

    fun pair(session: String, capacity: Int, guard: () -> Unit) = db.atomic {
        var count = 0
        if (capacity >= 2) {
            val index = VisualIndex(capacity)
            db.rawQuery("""SELECT id,bits FROM visual_features WHERE session=? AND bits IS NOT NULL
                ORDER BY sharpness DESC,pixels DESC,id""",arrayOf(session)).use { row ->
                while (row.moveToNext()) {
                    if (row.position % 256 == 0) guard()
                    val id = row.getLong(0)
                    val match = index.matchOrAdd(id,row.getLong(1)) ?: continue
                    db.execSQL("""INSERT INTO visual_pairs VALUES(?,?,?,?,?)""",
                        arrayOf<Any>(session,count++,match.reference,id,match.distance))
                }
            }
        }
        db.execSQL("UPDATE visual_runs SET pairs=? WHERE session=?",arrayOf<Any>(count,session))
        guard()
    }

    fun comparison(context: Context, session: String, pair: Int, guard: () -> Unit): Map<String,Any> {
        require(pair >= 0)
        val rows = mutableListOf<Map<String,Any?>>()
        var distance = -1
        db.rawQuery("""SELECT f.*,p.distance FROM visual_pairs p
            JOIN visual_features v ON v.session=p.session AND v.id IN (p.reference,p.candidate)
            JOIN review_items f ON f.session=v.session AND f.volume=v.volume AND f.media_id=v.media_id
            WHERE p.session=? AND p.ordinal=? AND f.video=0 ORDER BY v.id=p.reference DESC""",
            arrayOf(session,pair.toString())).use { row ->
            while (row.moveToNext()) {
                guard()
                val uri = with(reviews) { row.currentUri(context) } ?: throw ReviewDenied("source_changed")
                val preview = reviews.thumbnail(context,uri,960)
                if (with(reviews) { row.currentUri(context) } != uri) throw ReviewDenied("source_changed")
                distance = row.number("distance")!!.toInt()
                rows.add(row.reviewRow() + mapOf("preview" to preview,
                    "width" to row.number("width"),"height" to row.number("height")))
            }
        }
        guard()
        check(rows.size == 2 && distance in 0..10)
        return mapOf("session" to session,"pair" to pair,"distance" to distance,"rows" to rows)
    }
}

package com.mycleaningmemories.my_cleaning_memories

import android.database.sqlite.SQLiteDatabase

internal data class HashTarget(
    val volume: String, val id: Long, val video: Boolean, val size: Long, val generation: Long?, val name: String?,
)

internal class DuplicateStore(private val db: SQLiteDatabase) {
    private companion object {
        const val ALGORITHM = "sha256-readable-v1"
        const val PAGE = 40
    }

    init {
        db.execSQL("""CREATE TABLE IF NOT EXISTS hash_runs (
            session TEXT PRIMARY KEY, algorithm TEXT NOT NULL, total INTEGER NOT NULL,
            checked INTEGER NOT NULL, failed INTEGER NOT NULL, skipped INTEGER NOT NULL)""")
        db.execSQL("""CREATE TABLE IF NOT EXISTS hashes (
            session TEXT NOT NULL, volume TEXT NOT NULL, media_id INTEGER NOT NULL,
            size INTEGER NOT NULL, done INTEGER NOT NULL, digest TEXT,
            PRIMARY KEY(session, volume, media_id))""")
        db.execSQL("CREATE INDEX IF NOT EXISTS hash_queue ON hashes(session,done)")
        db.execSQL("CREATE INDEX IF NOT EXISTS match_bytes ON hashes(session,size,digest)")
        db.execSQL("""CREATE TABLE IF NOT EXISTS duplicate_groups (
            session TEXT NOT NULL, size INTEGER NOT NULL, digest TEXT NOT NULL, copies INTEGER NOT NULL,
            PRIMARY KEY(session, size, digest))""")
    }

    fun discard(session: String) {
        for (table in listOf("hash_runs", "hashes", "duplicate_groups")) {
            db.delete(table, "session=?", arrayOf(session))
        }
    }

    fun prune() {
        for (table in listOf("hash_runs", "hashes", "duplicate_groups")) {
            db.delete(table, """session NOT IN (SELECT session FROM published UNION
                SELECT session FROM scan_sessions WHERE state <> 'cancelled')""", null)
        }
    }

    fun status(session: String): Map<String, Long>? =
        db.rawQuery("""SELECT total,checked,failed,skipped FROM hash_runs
            WHERE session=? AND algorithm=?""", arrayOf(session, ALGORITHM)).use {
            if (!it.moveToFirst()) return null
            mapOf("hashTotal" to it.getLong(0), "hashChecked" to it.getLong(1),
                "hashFailed" to it.getLong(2), "hashSkipped" to it.getLong(3))
        }

    fun prepare(session: String, full: Boolean) {
        discard(session)
        db.execSQL("""INSERT INTO hashes(session,volume,media_id,size,done)
            SELECT session,volume,media_id,size,0 FROM files WHERE session=? AND size IN (
                SELECT size FROM files WHERE session=? AND size>0 GROUP BY size HAVING COUNT(*)>1)""",
            arrayOf(session,session))
        if (full) {
            // Reuse only a successful digest of the same versioned item in a full snapshot.
            db.execSQL("""INSERT OR REPLACE INTO hashes(session,volume,media_id,size,done,digest)
                SELECT h.session,h.volume,h.media_id,h.size,1,old.digest FROM hashes h
                JOIN files f USING(session,volume,media_id)
                JOIN scan_sources s ON s.session=f.session AND s.volume=f.volume AND s.video=f.video
                JOIN published p ON p.partial=0
                JOIN hash_runs r ON r.session=p.session AND r.algorithm=?
                JOIN scan_sources prev ON prev.session=p.session AND prev.volume=s.volume
                    AND prev.video=s.video AND prev.version=s.version AND prev.generation<=s.generation
                JOIN files cached ON cached.session=p.session AND cached.volume=f.volume
                    AND cached.media_id=f.media_id AND cached.video=f.video AND cached.uri=f.uri
                    AND cached.generation=f.generation AND cached.size=f.size
                JOIN hashes old ON old.session=p.session AND old.volume=h.volume
                    AND old.media_id=h.media_id AND old.size=h.size AND old.done=1
                WHERE h.session=? AND f.generation>0 AND length(old.digest)=64""",
                arrayOf(ALGORITHM,session))
        }
        db.execSQL("""INSERT INTO hash_runs SELECT ?,?,COUNT(*),COALESCE(SUM(done),0),0,
            (SELECT COUNT(*) FROM files WHERE session=? AND (size IS NULL OR size<=0))
            FROM hashes WHERE session=?""", arrayOf(session,ALGORITHM,session,session))
    }

    fun pending(session: String): List<HashTarget> {
        val items = mutableListOf<HashTarget>()
        db.rawQuery("""SELECT h.volume,h.media_id,f.video,h.size,f.generation,f.name FROM hashes h
            JOIN files f USING(session,volume,media_id)
            WHERE h.session=? AND h.done=0 LIMIT 8""",arrayOf(session)).use {
            while (it.moveToNext()) {
                items.add(HashTarget(it.getString(0),it.getLong(1),it.getInt(2)==1,it.getLong(3),
                    if (it.isNull(4)) null else it.getLong(4),it.getString(5)))
            }
        }
        check(items.isNotEmpty())
        return items
    }

    fun record(session: String, results: List<Pair<HashTarget,String?>>) {
        for ((target, digest) in results) {
            db.execSQL("""UPDATE hashes SET done=1,digest=?
                WHERE session=? AND volume=? AND media_id=? AND done=0""",
                arrayOf<Any?>(digest,session,target.volume,target.id))
        }
        db.execSQL("""UPDATE hash_runs SET checked=checked+?, failed=failed+? WHERE session=?""",
            arrayOf<Any>(results.size,results.count { it.second == null },session))
    }

    fun finish(session: String) {
        val status = checkNotNull(status(session))
        check(status["hashChecked"] == status["hashTotal"])
        db.execSQL("""INSERT INTO duplicate_groups SELECT session,size,digest,COUNT(*)
            FROM hashes WHERE session=? AND done=1 AND length(digest)=64
            GROUP BY session,size,digest HAVING COUNT(*)>1""",arrayOf(session))
    }

    fun summary(session: String): Map<String,Long>? {
        val status = status(session) ?: return null
        return db.rawQuery("""SELECT COUNT(*),COALESCE(SUM(copies),0),COALESCE(SUM(size*copies),0)
            FROM duplicate_groups WHERE session=?""", arrayOf(session)).use {
            it.moveToFirst()
            mapOf("groups" to it.getLong(0), "files" to it.getLong(1), "bytes" to it.getLong(2),
                "failed" to status.getValue("hashFailed"), "skipped" to status.getValue("hashSkipped"))
        }
    }

    fun page(session: String, group: Int, offset: Int): Map<String,Any> {
        require(group >= 0 && offset >= 0 && offset % PAGE == 0)
        val (size,digest,copies) = db.rawQuery("""SELECT size,digest,copies FROM duplicate_groups
            WHERE session=? ORDER BY size DESC,digest DESC LIMIT 1 OFFSET ?""",
            arrayOf(session,group.toString())).use {
            check(it.moveToFirst())
            Triple(it.getLong(0),it.getString(1),it.getLong(2))
        }
        check(offset < copies)
        val rows = mutableListOf<Map<String,Any?>>()
        db.rawQuery("""SELECT f.name,f.folder,f.volume,f.video,f.size,f.media_id,f.decision,f.favorite,f.receipt,f.reasons,f.receipt_locked
            FROM hashes h JOIN review_items f USING(session,volume,media_id)
            WHERE h.session=? AND h.size=? AND h.digest=? AND h.done=1
            ORDER BY h.volume,h.media_id LIMIT ? OFFSET ?""",
            arrayOf(session,size.toString(),digest,PAGE.toString(),offset.toString())).use {
            while (it.moveToNext()) rows.add(it.reviewRow())
        }
        return mapOf("session" to session,"group" to group,"copies" to copies,"size" to size,
            "offset" to offset,"limit" to PAGE,"rows" to rows)
    }
}

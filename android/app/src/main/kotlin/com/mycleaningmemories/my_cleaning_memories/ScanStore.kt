package com.mycleaningmemories.my_cleaning_memories

import android.database.sqlite.SQLiteDatabase

internal data class ScanSource(
    val volume: String,
    val video: Boolean,
    val version: String,
    val generation: Long,
    val lastId: Long = -1,
    val complete: Boolean = false,
)

internal class VolumeUnavailable : Exception()

internal data class ScanProgress(
    val session: String,
    val state: String,
    val sources: List<ScanSource>,
    val processed: Long,
    val reused: Long,
) {
    val next get() = sources.firstOrNull { !it.complete }

    fun changedSources(latest: List<ScanSource>): List<ScanSource> {
        val old = sources.associateBy { it.volume to it.video }
        val keys = latest.map { it.volume to it.video }.toSet()
        if (!keys.containsAll(old.keys)) throw VolumeUnavailable()
        return latest.filter { source ->
            val previous = old[source.volume to source.video]
            previous == null || previous.version != source.version || previous.generation != source.generation
        }
    }

    fun response() = mapOf(
        "session" to session, "state" to state, "processed" to processed, "reused" to reused,
        "ready" to (next == null),
        "stage" to when (next?.video) {
            true -> "video"
            false -> "image"
            null -> "verify"
        },
    )
}

internal inline fun <T> SQLiteDatabase.atomic(block: () -> T): T {
    beginTransaction()
    try {
        val result = block()
        setTransactionSuccessful()
        return result
    } finally {
        endTransaction()
    }
}

internal class ScanStore(private val db: SQLiteDatabase) {
    val duplicates = DuplicateStore(db)
    init {
        db.execSQL("""CREATE TABLE IF NOT EXISTS scan_sessions (
            slot INTEGER PRIMARY KEY, session TEXT NOT NULL UNIQUE, scope TEXT NOT NULL,
            state TEXT NOT NULL)""")
        db.execSQL("""CREATE TABLE IF NOT EXISTS scan_sources (
            session TEXT NOT NULL, volume TEXT NOT NULL, video INTEGER NOT NULL,
            version TEXT NOT NULL, generation INTEGER NOT NULL, last_id INTEGER DEFAULT -1,
            complete INTEGER DEFAULT 0, processed INTEGER DEFAULT 0, reused INTEGER DEFAULT 0,
            PRIMARY KEY(session, volume, video))""")
    }

    val reviews = ReviewStore(db)
    val receipts = ReceiptStore(db,reviews)
    val photos = PhotoStore(db)
    val similar = SimilarStore(db,reviews)

    fun clearMediaIndex(trash: TrashStore) = db.atomic {
        trash.requireIdle()
        // Only derived data and session decisions. Keep saved identities and the trash journal.
        for (table in listOf(
            "published", "scan_sessions", "scan_sources", "media_choices",
            "hash_runs", "hashes", "duplicate_groups", "visual_pairs", "visual_features",
            "visual_runs", "receipt_queue", "receipt_runs", "photo_tags", "files",
        )) db.delete(table,null,null)
        db.execSQL("DELETE FROM receipt_checks WHERE state='clear'")
        db.execSQL("UPDATE receipt_checks SET unlocked_session=NULL")
    }

    fun pending(scope: String): ScanProgress? {
        val session = db.rawQuery(
            "SELECT session FROM scan_sessions WHERE scope=? AND state IN " +
                "('running','pause_requested','paused','cancel_requested')",
            arrayOf(scope),
        ).use { if (it.moveToFirst()) it.getString(0) else return null }
        return progress(session)
    }

    fun progress(session: String): ScanProgress {
        val state = state(session) ?: throw IllegalStateException("scan_missing")
        val sources = mutableListOf<ScanSource>()
        var processed = 0L
        var reused = 0L
        db.rawQuery("""SELECT volume, video, version, generation, last_id, complete, processed, reused
            FROM scan_sources WHERE session=? ORDER BY volume, video""", arrayOf(session)).use {
            while (it.moveToNext()) {
                sources.add(ScanSource(it.getString(0), it.getInt(1) == 1, it.getString(2),
                    it.getLong(3), it.getLong(4), it.getInt(5) == 1))
                processed += it.getLong(6)
                reused += it.getLong(7)
            }
        }
        check(sources.isNotEmpty())
        return ScanProgress(session, state, sources, processed, reused)
    }

    fun state(session: String): String? = db.rawQuery(
        "SELECT state FROM scan_sessions WHERE session=?", arrayOf(session),
    ).use { if (it.moveToFirst()) it.getString(0) else null }

    fun begin(id: String, scope: String, sources: List<ScanSource>) = db.atomic {
        db.execSQL("INSERT OR REPLACE INTO scan_sessions VALUES(?, ?, ?, 'running')",
            arrayOf<Any>(if (scope == "full") 1 else 2, id, scope))
        pruneStaging()
        for (source in sources) insertSource(id, source)
    }

    private fun insertSource(id: String, source: ScanSource) {
        db.execSQL("""INSERT OR REPLACE INTO scan_sources(session,volume,video,version,generation)
            VALUES (?,?,?,?,?)""", arrayOf<Any>(id, source.volume, if (source.video) 1 else 0,
                source.version, source.generation))
    }

    fun setState(id: String, nextState: String) = db.atomic {
        val current = state(id) ?: throw IllegalStateException("scan_missing")
        val allowed = when (nextState) {
            "running" -> setOf("running", "paused", "pause_requested")
            "paused" -> setOf("running", "pause_requested", "paused")
            else -> throw IllegalArgumentException("scan_state")
        }
        check(current in allowed)
        db.execSQL("UPDATE scan_sessions SET state=? WHERE session=? AND state=?",
            arrayOf(nextState, id, current))
    }

    fun requestPause(id: String) = request(id, "pause_requested", setOf("running"))

    fun requestCancel(id: String) = request(
        id, "cancel_requested", setOf("running", "pause_requested", "paused"),
    )

    private fun request(id: String, target: String, allowed: Set<String>) = db.atomic {
        val current = state(id) ?: throw IllegalStateException("scan_missing")
        if (current == target || (target == "pause_requested" && current == "paused") ||
            (target == "cancel_requested" && current == "cancelled")) return@atomic
        check(current in allowed)
        db.execSQL("UPDATE scan_sessions SET state=? WHERE session=? AND state=?",
            arrayOf(target, id, current))
    }

    fun settleRequest(id: String): String = db.atomic {
        when (state(id) ?: throw IllegalStateException("scan_missing")) {
            "pause_requested" -> {
                db.execSQL("UPDATE scan_sessions SET state='paused' WHERE session=? AND state='pause_requested'",
                    arrayOf(id))
                "paused"
            }
            "cancel_requested" -> {
                discardStaging(id)
                "cancelled"
            }
            else -> state(id)!!
        }
    }

    fun cancel(id: String) = db.atomic {
        val current = state(id) ?: return@atomic
        check(current in setOf("running", "pause_requested", "paused", "cancel_requested", "cancelled"))
        discardStaging(id)
    }

    private fun discardStaging(id: String) {
        db.execSQL("UPDATE scan_sessions SET state='cancelled' WHERE session=?", arrayOf(id))
        duplicates.discard(id)
        similar.discard(id)
        receipts.discard(id)
        db.delete("files", "session=?", arrayOf(id))
    }

    fun resume(id: String, changed: List<ScanSource>, refreshed: List<ScanSource> = emptyList()) = db.atomic {
        val current = state(id) ?: throw IllegalStateException("scan_missing")
        check(current in setOf("running", "paused", "pause_requested"))
        if (changed.isNotEmpty() || refreshed.any { fresh ->
            !fresh.complete && progress(id).sources.any {
                it.volume == fresh.volume && it.video == fresh.video && it.complete
            }
        }) {
            duplicates.discard(id)
            similar.discard(id)
            receipts.discard(id)
        }
        for (source in changed) {
            db.delete("files", "session=? AND volume=? AND video=?",
                arrayOf(id, source.volume, if (source.video) "1" else "0"))
            insertSource(id, source)
        }
        for (source in refreshed) {
            // The verified prefix and its cursor stay intact.
            db.execSQL("""UPDATE scan_sources SET generation=?,complete=? WHERE session=? AND volume=? AND video=?""",
                arrayOf<Any>(source.generation, if (source.complete) 1 else 0, id, source.volume,
                    if (source.video) 1 else 0))
        }
        db.execSQL("UPDATE scan_sessions SET state='running' WHERE session=? AND state=?",
            arrayOf(id, current))
    }

    fun saveBatch(id: String, source: ScanSource, count: Int, reused: Int) {
        db.execSQL("""UPDATE scan_sources SET last_id=?, complete=?, processed=processed+?,
            reused=reused+? WHERE session=? AND volume=? AND video=?""",
            arrayOf<Any>(source.lastId, if (source.complete) 1 else 0, count, reused,
                id, source.volume, if (source.video) 1 else 0))
    }

    fun baseline(source: ScanSource): String? =
        db.rawQuery("""SELECT s.session FROM scan_sources s JOIN published p ON p.session=s.session
            WHERE p.partial=0 AND s.volume=? AND s.video=? AND s.complete=1
            AND s.version=? AND s.generation<=?""", arrayOf(source.volume,
            if (source.video) "1" else "0", source.version, source.generation.toString())).use {
            if (it.moveToFirst()) it.getString(0) else null
        }

    fun reusableIds(previous: String, source: ScanSource, versions: Map<Long, Long?>): List<Long> {
        val ids = mutableListOf<Long>()
        if (versions.isEmpty()) return ids
        val args = arrayOf(previous, source.volume, if (source.video) "1" else "0",
            *versions.keys.map { it.toString() }.toTypedArray())
        db.rawQuery("""SELECT media_id,generation FROM files WHERE session=? AND volume=? AND video=?
            AND generation>0 AND media_id IN (${placeholders(versions.size)})""", args).use {
            while (it.moveToNext()) {
                val id = it.getLong(0)
                if (versions[id] == it.getLong(1)) ids.add(id)
            }
        }
        return ids
    }

    fun copyRows(previous: String, id: String, source: ScanSource, ids: List<Long>) {
        if (ids.isEmpty()) return
        db.execSQL("""INSERT INTO files(session,volume,media_id,video,uri,name,folder,mime,size,
            modified,taken,width,height,favorite,generation)
            SELECT ?,volume,media_id,video,uri,name,folder,mime,size,modified,taken,width,height,
            favorite,generation FROM files WHERE session=? AND volume=? AND video=?
            AND media_id IN (${placeholders(ids.size)})""",
            arrayOf<Any>(id,previous,source.volume,if (source.video) 1 else 0,*ids.toTypedArray()))
    }

    fun publish(progress: ScanProgress, partial: Boolean) {
        val id = progress.session
        check(state(id) == "running")
        val count = db.rawQuery("SELECT COUNT(*) FROM files WHERE session=?", arrayOf(id)).use {
            it.moveToFirst()
            it.getLong(0)
        }
        check(progress.next == null && count == progress.processed)
        check((similar.status(id)?.get("visualPairs") ?: -1L) >= 0)
        receipts.publish(id)
        duplicates.finish(id)
        db.delete("published", "partial=1", null)
        db.execSQL("""INSERT OR REPLACE INTO published
            SELECT ?, ?, ?, ?, COUNT(*)-COALESCE(SUM(video),0), COALESCE(SUM(video),0),
            COALESCE(SUM(size),0), COUNT(*)-COUNT(size) FROM files WHERE session=?""",
            arrayOf<Any>(if (partial) 2 else 1, id, System.currentTimeMillis(), if (partial) 1 else 0, id))
        db.delete("scan_sessions", "session=?", arrayOf(id))
        pruneStaging()
    }

    private fun pruneStaging() {
        duplicates.prune()
        similar.prune()
        db.execSQL("DELETE FROM media_choices WHERE session NOT IN (SELECT session FROM published)")
        db.execSQL("DELETE FROM files WHERE session NOT IN (SELECT session FROM published UNION SELECT session FROM scan_sessions WHERE state <> 'cancelled')")
        db.execSQL("DELETE FROM scan_sources WHERE session NOT IN (SELECT session FROM published UNION SELECT session FROM scan_sessions WHERE state <> 'cancelled')")
        receipts.prune()
    }
}

internal fun placeholders(count: Int) = List(count) { "?" }.joinToString(",")

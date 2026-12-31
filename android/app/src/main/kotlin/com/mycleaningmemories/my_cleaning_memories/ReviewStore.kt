package com.mycleaningmemories.my_cleaning_memories

import android.content.ContentUris
import android.content.Context
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.graphics.Bitmap
import android.net.Uri
import android.provider.MediaStore
import android.provider.MediaStore.MediaColumns as Columns
import android.util.Size
import java.io.ByteArrayOutputStream
import java.io.IOException

internal class ReviewDenied(val reason: String) : Exception()

internal fun selectionBlock(
    decision: String, favorite: Long?, verified: Boolean, grouped: Boolean, hasKeeper: Boolean,
): String? = when {
    decision == "ambiguous" -> "ambiguous"
    favorite == 1L -> "favorite"
    decision == "save" -> "protected"
    favorite != 0L || !verified -> "unverified"
    grouped && !hasKeeper -> "last_copy"
    else -> null
}

internal fun Cursor.text(name: String): String? = getString(getColumnIndexOrThrow(name))
internal fun Cursor.number(name: String): Long? = getColumnIndexOrThrow(name).let {
    if (isNull(it)) null else getLong(it)
}

internal fun Cursor.reviewRow() = mapOf(
    "id" to number("media_id"), "volume" to text("volume"), "video" to (number("video") == 1L),
    "name" to text("name"), "folder" to text("folder"), "size" to number("size"),
    "receipt" to text("receipt"), "reasons" to number("reasons"),
    "locked" to (number("receipt_locked") == 1L),
    "decision" to text("decision"), "favorite" to (number("favorite") == 1L),
)

internal class ReviewStore(private val db: SQLiteDatabase) {
    init {
        db.execSQL("""CREATE TABLE IF NOT EXISTS saved_media (
            volume TEXT NOT NULL, media_id INTEGER NOT NULL, video INTEGER NOT NULL,
            version TEXT NOT NULL, generation INTEGER NOT NULL, size INTEGER,
            PRIMARY KEY(volume,media_id))""")
        db.execSQL("""CREATE TABLE IF NOT EXISTS media_choices (
            session TEXT NOT NULL, volume TEXT NOT NULL, media_id INTEGER NOT NULL,
            decision TEXT NOT NULL CHECK(decision IN ('select','skip')),
            reviewed_digest TEXT, PRIMARY KEY(session,volume,media_id))""")
        val hasDigest = db.rawQuery("PRAGMA table_info(media_choices)", null).use {
            var found = false
            while (it.moveToNext()) if (it.text("name") == "reviewed_digest") found = true
            found
        }
        if (!hasDigest) db.execSQL("ALTER TABLE media_choices ADD COLUMN reviewed_digest TEXT")
        db.execSQL("""CREATE TABLE IF NOT EXISTS receipt_checks (
            volume TEXT NOT NULL, media_id INTEGER NOT NULL, version TEXT NOT NULL,
            generation INTEGER NOT NULL, size INTEGER NOT NULL, algorithm INTEGER NOT NULL,
            state TEXT NOT NULL CHECK(state IN ('likely','uncertain','failed','clear')),
            reasons INTEGER NOT NULL CHECK(reasons BETWEEN 0 AND 63), unlocked_session TEXT,
            PRIMARY KEY(volume,media_id,version,generation,size))""")
        // Replace the pre-OCR view atomically. cleanup_candidates reads its columns via f.*.
        db.atomic {
            if (db.rawQuery("PRAGMA table_info(review_items)",null).use {
                var old = true
                while (it.moveToNext()) if (it.text("name") == "receipt_locked") old = false
                old
            }) db.execSQL("DROP VIEW IF EXISTS review_items")
            db.execSQL("""CREATE VIEW IF NOT EXISTS review_items AS
            SELECT f.*, s.version AS source_version,
                r.state AS receipt, r.reasons, r.algorithm AS receipt_algorithm,
                CASE WHEN r.state <> 'clear' AND r.unlocked_session IS NOT f.session
                    THEN 1 ELSE 0 END AS receipt_locked,
                CASE WHEN k.media_id IS NULL THEN COALESCE(c.decision,'none')
                     WHEN k.version=s.version AND k.video=f.video AND k.generation=f.generation
                         AND k.size IS f.size THEN 'save'
                     ELSE 'ambiguous' END AS decision
            FROM files f LEFT JOIN scan_sources s USING(session,volume,video)
            LEFT JOIN saved_media k USING(volume,media_id)
            LEFT JOIN media_choices c USING(session,volume,media_id)
            LEFT JOIN receipt_checks r ON f.video=0 AND f.volume=r.volume AND f.media_id=r.media_id
                AND r.version=s.version AND r.generation=COALESCE(f.generation,-1)
                AND r.size=COALESCE(f.size,-1)""")
        }
    }

    fun page(session: String, limit: Int, offset: Int): List<Map<String,Any?>> {
        val rows = mutableListOf<Map<String,Any?>>()
        db.rawQuery("""SELECT name,folder,volume,video,size,media_id,decision,favorite,receipt,reasons,receipt_locked
            FROM review_items WHERE session=? ORDER BY size DESC,volume,media_id LIMIT ? OFFSET ?""",
            arrayOf(session,limit.toString(),offset.toString())).use {
            while (it.moveToNext()) rows.add(it.reviewRow())
        }
        return rows
    }

    fun protections(session: String, limit: Int, offset: Int): Map<String,Any?> {
        require(offset >= 0 && offset % limit == 0)
        val rows = mutableListOf<Map<String,Any?>>()
        db.rawQuery("""SELECT name,folder,volume,media_id,video,size,decision,favorite,receipt,reasons,receipt_locked
            FROM review_items WHERE session=?
            AND (decision IN ('save','ambiguous') OR favorite=1 OR receipt_locked=1)
            ORDER BY volume,media_id LIMIT ? OFFSET ?""",
            arrayOf(session,(limit+1).toString(),offset.toString())).use {
            while (it.moveToNext()) rows.add(it.reviewRow())
        }
        val missing = db.rawQuery("""SELECT COUNT(*) FROM saved_media k WHERE NOT EXISTS (
            SELECT 1 FROM files f WHERE f.session=? AND f.volume=k.volume AND f.media_id=k.media_id)""",
            arrayOf(session)).use { it.moveToFirst(); it.getLong(0) }
        return mapOf("session" to session,"offset" to offset,"limit" to limit,"missing" to missing,
            "more" to (rows.size > limit),"rows" to rows.take(limit))
    }

    // Only accept a URI reconstructed from a published index row. Never accept one from Flutter.
    internal fun Cursor.currentUri(context: Context, forCleanup: Boolean = false): Uri? {
        val volume = text("volume")!!
        val id = number("media_id")!!
        val generation = number("generation") ?: return null
        val version = text("source_version") ?: return null
        val size = number("size")
        val mediaType = number("video")
        val video = mediaType == 1L
        if (forCleanup && !DocumentPolicy.canCleanMedia(mediaType,text("name"),text("mime")))
            throw ReviewDenied("not_media")
        val collection = if (video) MediaStore.Video.Media.getContentUri(volume)
            else MediaStore.Images.Media.getContentUri(volume)
        val uri = ContentUris.withAppendedId(collection, id)
        if (generation <= 0 || text("uri") != uri.toString() ||
            MediaStore.getVersion(context,volume) != version) return null
        val columns = arrayOf(Columns._ID, Columns.SIZE, Columns.GENERATION_MODIFIED,
            Columns.IS_PENDING, Columns.IS_TRASHED, Columns.IS_FAVORITE)
        val projection = if (forCleanup) columns + arrayOf(Columns.DISPLAY_NAME,Columns.MIME_TYPE) else columns
        val favorite = number("favorite")
        val matches = context.contentResolver.query(uri, projection, null, null, null)?.use {
            if (!it.moveToFirst()) return null
            if (forCleanup && !DocumentPolicy.canCleanMedia(mediaType,it.text(Columns.DISPLAY_NAME),
                    it.text(Columns.MIME_TYPE))) throw ReviewDenied("not_media")
            it.number(Columns._ID) == id && it.number(Columns.SIZE) == size &&
                it.number(Columns.GENERATION_MODIFIED) == generation &&
                it.number(Columns.IS_FAVORITE) == favorite &&
                it.number(Columns.IS_PENDING) == 0L && it.number(Columns.IS_TRASHED) == 0L
        }
        return uri.takeIf { matches == true }
    }

    private fun readable(context: Context, uri: Uri): Boolean = try {
        context.contentResolver.openInputStream(uri)?.use { it.read() != -1 } == true
    } catch (_: IOException) {
        false
    }

    internal fun thumbnail(context: Context, uri: Uri, side: Int): ByteArray? = try {
        val bitmap = context.contentResolver.loadThumbnail(uri, Size(side,side), null)
        try {
            val bytes = ByteArrayOutputStream()
            if (bitmap.compress(Bitmap.CompressFormat.JPEG, 88, bytes)) bytes.toByteArray() else null
        } finally {
            bitmap.recycle()
        }
    } catch (_: IOException) {
        null
    } catch (_: IllegalArgumentException) {
        null
    }

    private fun Cursor.keeper(context: Context, preview: Boolean, checkAccess: () -> Unit): Map<String,Any?>? {
        val args = arrayOf(text("session")!!,number("size").toString(),text("digest")!!,
            text("volume")!!,number("media_id").toString())
        db.rawQuery("""SELECT f.* FROM hashes h JOIN review_items f USING(session,volume,media_id)
            WHERE h.session=? AND h.size=? AND h.digest=? AND h.done=1
            AND NOT (h.volume=? AND h.media_id=?) AND f.decision<>'select'""",args).use {
            while (it.moveToNext()) {
                checkAccess()
                try {
                    val uri = it.currentUri(context) ?: continue
                    if (!readable(context,uri)) continue
                    return it.reviewRow() + ("preview" to if (preview) thumbnail(context,uri,480) else null)
                } catch (_: SecurityException) {
                    checkAccess()
                } catch (_: IllegalArgumentException) {
                    // The volume may have been removed since the scan.
                }
            }
        }
        return null
    }

    fun review(context: Context, session: String, volume: String, id: Long, action: String?,
               expected: String?, verifiedScan: Boolean, active: () -> Boolean,
               receiptPending: Boolean = false, checkAccess: () -> Unit): Map<String,Any?> {
        val key = arrayOf(session,volume,id.toString())
        return db.rawQuery("""SELECT f.*, h.digest, h.done, g.copies FROM review_items f
            LEFT JOIN hashes h USING(session,volume,media_id)
            LEFT JOIN duplicate_groups g ON g.session=f.session AND g.size=f.size AND g.digest=h.digest
            WHERE f.session=? AND f.volume=? AND f.media_id=?""",key).use { row ->
            if (!row.moveToFirst()) throw ReviewDenied("source_changed")
            val current = row.text("decision")!!
            val uri = row.currentUri(context,forCleanup=action=="select") ?: throw ReviewDenied("source_changed")
            val grouped = row.number("copies") != null
            val keeper = if (grouped) row.keeper(context,action == null,checkAccess) else null
            val verified = verifiedScan && (row.number("size") ?: 0) > 0 &&
                (row.number("done") == null ||
                    (row.number("done") == 1L && row.text("digest")?.length == 64))
            val decision = if (action == "clear") "none" else action ?: current
            val block = when {
                !DocumentPolicy.canCleanMedia(row.number("video"),row.text("name"),row.text("mime")) -> "not_media"
                receiptPending -> "receipt_pending"
                row.number("receipt_locked") == 1L -> "receipt_locked"
                else -> selectionBlock(if (action == "select") current else decision,
                    row.number("favorite"),verified,grouped,keeper != null)
            }
            if (action != null) {
                if (expected != current || current == "ambiguous" ||
                    (current == "save" && action != "clear")) throw ReviewDenied("source_changed")
                var digest: String? = null
                when (action) {
                    "select" -> {
                        if (block != null) throw ReviewDenied(block)
                        digest = row.text("digest")
                        if (digest == null) {
                            val input = context.contentResolver.openInputStream(uri) ?: throw ReviewDenied("unverified")
                            digest = StreamDigest.compute(input,row.number("size")!!) { active() }
                                ?: throw ReviewDenied("unverified")
                        } else if (!readable(context,uri)) throw ReviewDenied("unverified")
                    }
                    "save", "skip", "clear" -> Unit
                    else -> throw ReviewDenied("invalid_action")
                }
                if (row.currentUri(context,forCleanup=action=="select") == null) throw ReviewDenied("source_changed")
                db.atomic {
                    checkAccess()
                    if (current == "save" && db.rawQuery("""SELECT decision FROM review_items
                        WHERE session=? AND volume=? AND media_id=?""",key).use {
                            !it.moveToFirst() || it.getString(0) != "save"
                        }) throw ReviewDenied("source_changed")
                    if (action == "select" && db.rawQuery("""SELECT receipt_locked FROM review_items
                        WHERE session=? AND volume=? AND media_id=?""",key).use {
                            !it.moveToFirst() || it.getInt(0) != 0
                        }) throw ReviewDenied("receipt_locked")
                    update(key,current,action,digest)
                    checkAccess()
                }
            }
            val result = row.reviewRow() + mapOf("session" to session, "decision" to decision,
                "block" to block?.takeUnless { it == "protected" }, "taken" to row.number("taken"), "modified" to row.number("modified"),
                "peer" to keeper,
                "preview" to if (action == null) thumbnail(context,uri,1024) else null)
            checkAccess()
            result
        }
    }

    private fun update(key: Array<String>, current: String, action: String, digest: String?) {
        val identity = key.copyOfRange(1,3)
        if (action == "save") {
            db.execSQL("""INSERT INTO saved_media(volume,media_id,video,version,generation,size)
                SELECT volume,media_id,video,source_version,generation,size FROM review_items
                WHERE session=? AND volume=? AND media_id=?""",key)
            db.delete("media_choices","volume=? AND media_id=?",identity)
        } else if (action == "clear") {
            if (current == "save") db.delete("saved_media","volume=? AND media_id=?",identity)
            else db.delete("media_choices","session=? AND volume=? AND media_id=?",key)
        } else {
            db.execSQL("INSERT OR REPLACE INTO media_choices(session,volume,media_id,decision,reviewed_digest) VALUES(?,?,?,?,?)",
                arrayOf<Any?>(*key,action,digest))
        }
    }
}

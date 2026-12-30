package com.mycleaningmemories.my_cleaning_memories

import android.database.sqlite.SQLiteDatabase

internal class PhotoStore(private val db: SQLiteDatabase) {
    init {
        db.execSQL("""CREATE TABLE IF NOT EXISTS photo_tags (
            session TEXT NOT NULL, volume TEXT NOT NULL, media_id INTEGER NOT NULL,
            source TEXT NOT NULL, source_hint TEXT, shot_hint TEXT, screen_shape INTEGER NOT NULL,
            stamp INTEGER, date_kind TEXT NOT NULL, PRIMARY KEY(session,volume,media_id))""")
        db.execSQL("CREATE INDEX IF NOT EXISTS photo_time ON photo_tags(session,stamp DESC,volume,media_id)")
        db.execSQL("CREATE INDEX IF NOT EXISTS photo_source ON photo_tags(session,source,stamp DESC,volume,media_id)")
        db.execSQL("""CREATE TRIGGER IF NOT EXISTS prune_photo_tags AFTER DELETE ON files
            WHEN OLD.video=0 BEGIN DELETE FROM photo_tags WHERE session=OLD.session
            AND volume=OLD.volume AND media_id=OLD.media_id; END""")
    }

    fun index(session: String, source: ScanSource?, guard: () -> Unit) {
        val restriction = if (source == null) "" else " AND volume=? AND media_id>?"
        val args = if (source == null) arrayOf(session) else
            arrayOf(session,source.volume,source.lastId.toString())
        db.rawQuery("""SELECT volume,media_id,name,folder,mime,width,height,taken,modified
            FROM files WHERE session=? AND video=0""" + restriction,args).use {
            while (it.moveToNext()) {
                if (it.position % 200 == 0) guard()
                val tag = PhotoHints.classify(it.text("name"),it.text("folder"),it.text("mime"),
                    it.number("width"),it.number("height"),it.number("taken"),it.number("modified"))
                db.execSQL("""INSERT OR REPLACE INTO photo_tags
                    (session,volume,media_id,source,source_hint,shot_hint,screen_shape,stamp,date_kind)
                    VALUES(?,?,?,?,?,?,?,?,?)""",arrayOf<Any?>(session,it.text("volume"),it.number("media_id"),
                    tag.source,tag.sourceHint,tag.shotHint,if (tag.screenShape) 1 else 0,tag.stamp,tag.dateKind))
            }
        }
    }

    fun summary(session: String, images: Long, guard: () -> Unit): Map<String,Long> {
        // Published indexes from before T11 already contain the required metadata.
        fun counts() = db.rawQuery("""SELECT COUNT(*),COALESCE(SUM(source='whatsapp'),0),COUNT(shot_hint)
            FROM photo_tags WHERE session=?""",arrayOf(session)).use {
            it.moveToFirst()
            Triple(it.getLong(0),it.getLong(1),it.getLong(2))
        }
        var result = counts()
        if (result.first != images) {
            db.atomic {
                index(session,null,guard)
                guard()
            }
            result = counts()
        }
        check(result.first == images)
        return mapOf("whatsapp" to result.second,"screenshots" to result.third)
    }

    fun page(session: String, category: String, source: String, date: String, start: Long?, end: Long?,
             offset: Int): Map<String,Any?> {
        val limit = 40
        require(offset >= 0 && offset % limit == 0)
        val args = mutableListOf(session)
        val where = StringBuilder("t.session=? AND f.video=0")
        when (category) {
            "all", "large" -> Unit
            "receipts" -> where.append(" AND f.receipt IN ('likely','uncertain','failed')")
            "screenshots" -> where.append(" AND t.shot_hint IS NOT NULL")
            "duplicates" -> where.append(""" AND EXISTS (SELECT 1 FROM hashes h
                JOIN duplicate_groups g USING(session,size,digest) WHERE h.session=t.session
                AND h.volume=t.volume AND h.media_id=t.media_id AND h.done=1)""")
            "similar" -> where.append(""" AND (t.volume,t.media_id) IN (
                SELECT v.volume,v.media_id FROM visual_pairs p JOIN visual_features v
                ON v.session=p.session AND v.id IN (p.reference,p.candidate) WHERE p.session=?)""").also {
                args.add(session)
            }
            else -> throw IllegalArgumentException()
        }
        if (source != "all") {
            require(source in setOf("whatsapp","camera","unknown"))
            where.append(" AND t.source=?")
            args.add(source)
        }
        if (date != "range") require(start == null && end == null)
        when (date) {
            "all" -> Unit
            "unknown" -> where.append(" AND t.stamp IS NULL")
            "range" -> {
                require(start != null && end != null && start < end)
                where.append(" AND t.stamp>=? AND t.stamp<?")
                args.add(start.toString())
                args.add(end.toString())
            }
            else -> throw IllegalArgumentException()
        }
        val from = " FROM photo_tags t JOIN review_items f USING(session,volume,media_id) WHERE " + where
        val count = db.rawQuery("SELECT COUNT(*)" + from,args.toTypedArray()).use {
            it.moveToFirst()
            it.getLong(0)
        }
        require(offset == 0 || offset < count)
        val sort = if (category == "large") "f.size" else "t.stamp"
        val rows = mutableListOf<Map<String,Any?>>()
        db.rawQuery("""SELECT f.name,f.folder,f.volume,f.video,f.size,f.media_id,f.decision,f.favorite,f.receipt,f.reasons,f.receipt_locked,
            t.source,t.source_hint,t.shot_hint,t.screen_shape,t.stamp,t.date_kind""" + from +
            " ORDER BY " + sort + " DESC,t.volume,t.media_id LIMIT ? OFFSET ?",
            (args + limit.toString() + offset.toString()).toTypedArray()).use {
            while (it.moveToNext()) rows.add(it.reviewRow() + mapOf(
                "source" to it.text("source"),"sourceHint" to it.text("source_hint"),
                "shotHint" to it.text("shot_hint"),"screenShape" to (it.number("screen_shape")==1L),
                "stamp" to it.number("stamp"),"dateKind" to it.text("date_kind")))
        }
        return mapOf("session" to session,"category" to category,"source" to source,"date" to date,
            "start" to start,"end" to end,"offset" to offset,"limit" to limit,"count" to count,"rows" to rows)
    }
}

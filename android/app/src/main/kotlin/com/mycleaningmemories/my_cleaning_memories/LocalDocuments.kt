package com.mycleaningmemories.my_cleaning_memories

import android.content.Context
import android.content.Intent
import android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION as READ
import android.content.pm.ApplicationInfo
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteFullException
import android.net.Uri
import android.os.Environment
import android.os.Process
import android.os.storage.StorageManager
import android.provider.DocumentsContract as Docs
import android.provider.DocumentsContract.Document as Doc
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import java.io.File
import java.io.IOException
import java.util.UUID

private class DocumentError(val code: String) : Exception()

private data class Source(val session: String, val root: String, val tree: Boolean) {
    val uri: Uri = if (tree) Docs.buildTreeDocumentUri(DocumentPolicy.AUTHORITY,root)
        else Docs.buildDocumentUri(DocumentPolicy.AUTHORITY,root)

    fun document(id: String): Uri {
        if (root == id) return if (tree) Docs.buildDocumentUriUsingTree(uri,id) else uri
        if (!tree || !id.startsWith("$root/") || !DocumentPolicy.allowed(id,false))
            throw DocumentError("restricted")
        return Docs.buildDocumentUriUsingTree(uri,id)
    }
}

private data class DocumentRow(val id: String, val name: String, val kind: String,
                               val size: Long?, val modified: Long?, val mime: String?) {
    fun response(key: Long) = mapOf("documentKey" to key,"name" to DocumentPolicy.label(name),"kind" to kind,
        "folder" to DocumentPolicy.label(id.substringAfter(':').substringBeforeLast('/',"")),
        "size" to size,"modified" to modified,"sensitive" to DocumentPolicy.sensitive(name))
}

internal class LocalDocuments(private val context: Context) {
    @Volatile var foreground = false
    val scanItem = ScanItem(context)
    private val scanLock = Any()
    private val resolver = context.contentResolver
    private val path = File(context.noBackupFilesDir,"documents.db")
    private val columns = arrayOf(Doc.COLUMN_DOCUMENT_ID,Doc.COLUMN_DISPLAY_NAME,Doc.COLUMN_MIME_TYPE,
        Doc.COLUMN_SIZE,Doc.COLUMN_LAST_MODIFIED,Doc.COLUMN_FLAGS)

    private fun active(background: Boolean = false) {
        if (!foreground && !background) throw DocumentError("paused")
    }

    fun register(messenger: BinaryMessenger, pick: (Boolean) -> Intent?) {
        MethodChannel(messenger,"com.mycleaningmemories/documents",StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue()).setMethodCallHandler { call, result ->
            try {
                val fields = call.arguments as? Map<*,*> ?: throw DocumentError("invalid_action")
                if (!DocumentPolicy.allowsRequest(call.method,fields)) throw DocumentError("invalid_action")
                active()
                if (call.method == "scanStatus") {
                    result.success(scanState())
                    return@setMethodCallHandler
                }
                if (call.method == "cancelScan" || call.method == "pauseScan") {
                    val session = requireNotNull(call.argument<String>("session"))
                    if (call.method == "cancelScan") cancelScan(session) else pauseScan(session)
                    ScanForegroundService.dismissCheckpoint(context,"documents",session)
                    result.success(true)
                    return@setMethodCallHandler
                }
                val tree = call.argument<Boolean>("tree") == true
                val selection = if (call.method == "pick") pick(tree) else null
                if (call.method == "pick" && selection == null) {
                    result.success(null)
                } else if (call.method == "page" && !path.exists()) {
                    result.success(null)
                } else {
                    result.success(synchronized(scanLock) {
                        SQLiteDatabase.openOrCreateDatabase(path,null).use { db ->
                            handle(db,call,selection,tree)
                        }
                    })
                }
            } catch (e: DocumentError) {
                result.error(e.code,null,null)
            } catch (_: SecurityException) {
                result.error("revoked",null,null)
            } catch (_: SQLiteFullException) {
                result.error("storage_full",null,null)
            } catch (_: Exception) {
                result.error("unavailable",null,null)
            }
        }
    }

    internal fun scanNextBatch(session: String): Map<String, Any>? = synchronized(scanLock) {
        if (!path.exists()) return@synchronized null
        SQLiteDatabase.openOrCreateDatabase(path,null).use { db ->
            val call = MethodCall("batch", mapOf("session" to session))
            handle(db,call,null,false,background=true) as? Map<String, Any>
        }
    }

    internal fun scanState(): Map<String, Any>? = synchronized(scanLock) {
        if (!path.exists()) return@synchronized null
        SQLiteDatabase.openOrCreateDatabase(path,null).use { db ->
            initialize(db)
            db.rawQuery("SELECT session,root,tree,processed,skipped,state FROM source WHERE slot=1",null).use {
                if (!it.moveToFirst()) return@use null
                val source = Source(it.text("session")!!, it.text("root")!!, it.number("tree") == 1L)
                verify(source,background=true)
                val reason = ScanPauseReason.read(context, source.session)
                mapOf(
                    "session" to source.session,
                    "tree" to (it.number("tree") == 1L),
                    "processed" to (it.number("processed") ?: 0L),
                    "skipped" to (it.number("skipped") ?: 0L),
                    "state" to it.text("state")!!,
                    "ready" to (it.text("state") == "complete"),
                ) + if (reason != null) mapOf("pauseReason" to reason) else emptyMap()
            }
        }
    }

    internal fun flushCheckpoint() = synchronized(scanLock) {
        if (path.exists()) {
            runCatching {
                SQLiteDatabase.openOrCreateDatabase(path, null).use { db ->
                    db.rawQuery("PRAGMA wal_checkpoint(PASSIVE)", null).use { it.moveToFirst() }
                }
            }
        }
        Unit
    }

    internal fun resumeScan(session: String) = transitionScan(session,"running",setOf("paused","running"))
    internal fun pauseScan(session: String) = transitionScan(session,"paused",setOf("running","paused"))
    internal fun cancelScan(session: String) = transitionScan(session,"cancelled",setOf("running","paused","cancelled"))

    private fun transitionScan(session: String, target: String, allowed: Set<String>) = synchronized(scanLock) {
        if (!path.exists()) throw DocumentError("changed")
        SQLiteDatabase.openOrCreateDatabase(path,null).use { db ->
            initialize(db)
            db.atomic {
                val sourceAndState = db.rawQuery(
                    "SELECT root,tree,state FROM source WHERE slot=1 AND session=?",arrayOf(session),
                ).use {
                    if (!it.moveToFirst()) throw DocumentError("changed")
                    Pair(Source(session,it.text("root")!!,it.number("tree")==1L),it.text("state")!!)
                }
                if (sourceAndState.second !in allowed)
                    throw DocumentError(if (sourceAndState.second == "cancelled") "cancelled" else "paused")
                verify(sourceAndState.first,background=true)
                db.execSQL("UPDATE source SET state=? WHERE slot=1 AND session=? AND state=?",
                    arrayOf(target,session,sourceAndState.second))
                if (target == "running" || target == "cancelled") ScanPauseReason.clear(context, session)
                if (target == "cancelled") db.delete("pending",null,null)
                scanItem.clear()
            }
        }
    }

    private fun handle(
        db: SQLiteDatabase,
        call: MethodCall,
        selection: Intent?,
        tree: Boolean,
        background: Boolean = false,
    ): Any? {
        active(background)
        initialize(db)
        val old = db.rawQuery("SELECT * FROM source WHERE slot=1",null).use {
            if (it.moveToFirst()) Source(it.text("session")!!,it.text("root")!!,it.number("tree")==1L) else null
        }
        // Recover a grant left over if Android stopped us between changing source and releasing it.
        if (call.method == "page" && call.argument<String>("session") == null) {
            for (permission in resolver.persistedUriPermissions) {
                if (permission.isReadPermission && permission.uri.authority == DocumentPolicy.AUTHORITY &&
                    permission.uri != old?.uri) resolver.releasePersistableUriPermission(permission.uri,READ)
            }
        }
        val expected = call.argument<String>("session")
        if (expected != null && old?.session != expected) throw DocumentError("changed")
        if (call.method == "forget") {
            scanItem.clear()
            if (old != null) release(old.uri)
            db.atomic { clear(db) }
            return true
        }
        val source = if (selection != null) select(db,selection,tree,old) else old ?: return null
        verify(source,background=background)
        when (call.method) {
            "pick" -> Unit
            "page" -> {
                val root = lookup(source,source.root)
                if ((root.kind=="directory") != source.tree) throw DocumentError("changed")
            }
            "batch" -> {
                if (expected != source.session) throw DocumentError("changed")
                val state = documentState(db,source.session)
                if (state == "paused" && !background) {
                    db.execSQL("UPDATE source SET state='running' WHERE slot=1 AND session=? AND state='paused'",
                        arrayOf(source.session))
                } else if (state != "running") {
                    throw DocumentError(if (state == "cancelled") "cancelled" else "paused")
                }
                if (!background && state == "paused") {
                    ScanForegroundService.dismissCheckpoint(context,"documents",source.session)
                }
                batch(db,source,background)
            }
            "preview" -> {
                if (expected != source.session) throw DocumentError("changed")
                return preview(db,source,requireNotNull(call.argument<Number>("documentKey")).toLong())
            }
            else -> throw DocumentError("unavailable")
        }
        val data = page(db,source,call)
        verify(source,background=background)
        return data
    }

    private fun initialize(db: SQLiteDatabase) {
        db.execSQL("""CREATE TABLE IF NOT EXISTS source (
            slot INTEGER PRIMARY KEY, session TEXT NOT NULL, root TEXT NOT NULL, tree INTEGER NOT NULL,
            processed INTEGER NOT NULL, skipped INTEGER NOT NULL, state TEXT NOT NULL DEFAULT 'running')""")
        db.execSQL("""CREATE TABLE IF NOT EXISTS pending (id TEXT PRIMARY KEY)""")
        db.execSQL("""CREATE TABLE IF NOT EXISTS documents (
            key INTEGER PRIMARY KEY, id TEXT NOT NULL UNIQUE, name TEXT NOT NULL,
            kind TEXT NOT NULL, size INTEGER, modified INTEGER, mime TEXT)""")
        val hasState = db.rawQuery("PRAGMA table_info(source)",null).use { cursor ->
            var found = false
            while (cursor.moveToNext()) {
                if (cursor.getString(cursor.getColumnIndexOrThrow("name")) == "state") found = true
            }
            found
        }
        if (!hasState) {
            db.execSQL("ALTER TABLE source ADD COLUMN state TEXT NOT NULL DEFAULT 'running'")
            db.execSQL("""UPDATE source SET state=CASE WHEN EXISTS(SELECT 1 FROM pending)
                THEN 'paused' ELSE 'complete' END WHERE slot=1""")
        }
    }

    private fun verify(source: Source, persisted: Boolean = true, background: Boolean = false) {
        active(background)
        val info = context.packageManager.resolveContentProvider(DocumentPolicy.AUTHORITY,0)
            ?: throw DocumentError("not_local")
        if (!DocumentPolicy.provider(info.authority,info.packageName,
                info.applicationInfo.flags and ApplicationInfo.FLAG_SYSTEM != 0))
            throw DocumentError("not_local")
        if (!DocumentPolicy.allowed(source.root,source.tree)) throw DocumentError("restricted")
        val volume = source.root.substringBefore(':')
        val mounted = context.getSystemService(StorageManager::class.java).storageVolumes.any {
            (if (it.isPrimary) volume == "primary" else it.uuid?.equals(volume,true) == true) &&
                (it.state == Environment.MEDIA_MOUNTED || it.state == Environment.MEDIA_MOUNTED_READ_ONLY)
        }
        if (!mounted) throw DocumentError("not_local")
        if (persisted && resolver.persistedUriPermissions.none { it.uri == source.uri && it.isReadPermission })
            throw DocumentError("revoked")
        if (context.checkUriPermission(source.uri,Process.myPid(),Process.myUid(),READ) !=
            android.content.pm.PackageManager.PERMISSION_GRANTED) throw DocumentError("revoked")
    }

    private fun release(uri: Uri) {
        if (resolver.persistedUriPermissions.any { it.uri == uri && it.isReadPermission })
            resolver.releasePersistableUriPermission(uri,READ)
    }

    private fun clear(db: SQLiteDatabase) {
        db.delete("documents",null,null)
        db.delete("pending",null,null)
        db.delete("source",null,null)
    }

    private fun select(db: SQLiteDatabase, intent: Intent, tree: Boolean, old: Source?): Source {
        val uri = intent.data ?: throw DocumentError("not_local")
        if (uri.scheme != "content" || uri.encodedAuthority != DocumentPolicy.AUTHORITY ||
            uri.pathSegments.size != 2 || uri.pathSegments.first() != (if (tree) "tree" else "document"))
            throw DocumentError("not_local")
        if (intent.flags and READ == 0) throw DocumentError("revoked")
        val root = uri.pathSegments.last()
        val source = Source(UUID.randomUUID().toString(),root,tree)
        if (source.uri != uri) throw DocumentError("not_local")
        verify(source,persisted=false)
        val row = lookup(source,root)
        if ((row.kind == "directory") != tree) throw DocumentError("unsupported")
        if (intent.flags and Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION == 0)
            throw DocumentError("no_grant")
        resolver.takePersistableUriPermission(uri,READ)
        try {
            db.atomic {
                clear(db)
                db.execSQL("INSERT INTO source VALUES(1,?,?,?,?,0,?)",
                    arrayOf<Any>(source.session,root,if (tree) 1 else 0,if (tree) 0 else 1,
                        if (tree) "running" else "complete"))
                insert(db,row)
                verify(source)
            }
        } catch (e: Exception) {
            if (old?.uri != uri) release(uri)
            throw e
        }
        if (old != null && old.uri != uri) release(old.uri)
        return source
    }

    private fun Cursor.metadata(): DocumentRow? {
        val id = text(Doc.COLUMN_DOCUMENT_ID) ?: return null
        fun optionalText(column: String) = getColumnIndex(column).takeIf { it >= 0 }?.let { getString(it) }
        fun optionalNumber(column: String) = getColumnIndex(column).takeIf { it >= 0 && !isNull(it) }?.let { getLong(it) }
        val mime = optionalText(Doc.COLUMN_MIME_TYPE)
        val directory = mime == Doc.MIME_TYPE_DIR
        val flags = number(Doc.COLUMN_FLAGS)?.toInt() ?: return null
        if (!DocumentPolicy.allowed(id,directory) ||
            flags and (Doc.FLAG_VIRTUAL_DOCUMENT or Doc.FLAG_PARTIAL) != 0) return null
        val name = optionalText(Doc.COLUMN_DISPLAY_NAME)?.takeIf { it.isNotBlank() }
            ?: id.substringAfterLast('/').substringAfter(':')
        val kind = if (directory) "directory" else DocumentPolicy.kind(name,mime) ?: return null
        return DocumentRow(id,name,kind,optionalNumber(Doc.COLUMN_SIZE)?.takeIf { it >= 0 },
            optionalNumber(Doc.COLUMN_LAST_MODIFIED)?.takeIf { it in 1L..253402300799999L },mime)
    }

    private fun lookup(source: Source, id: String): DocumentRow {
        val uri = source.document(id)
        return resolver.query(uri,columns,null,null,null)?.use {
            if (!it.moveToFirst() || it.text(Doc.COLUMN_DOCUMENT_ID) != id) throw DocumentError("changed")
            it.metadata() ?: throw DocumentError("unsupported")
        } ?: throw DocumentError("unavailable")
    }

    private fun insert(db: SQLiteDatabase, row: DocumentRow) {
        if (row.kind == "directory") {
            db.execSQL("INSERT OR IGNORE INTO pending VALUES(?)",arrayOf(row.id))
        } else {
            db.execSQL("""INSERT OR IGNORE INTO documents(id,name,kind,size,modified,mime)
                VALUES(?,?,?,?,?,?)""",arrayOf<Any?>(row.id,row.name,row.kind,row.size,row.modified,row.mime))
        }
    }

    private fun documentState(db: SQLiteDatabase, session: String): String =
        db.rawQuery("SELECT state FROM source WHERE slot=1 AND session=?",arrayOf(session)).use {
            if (!it.moveToFirst()) throw DocumentError("changed")
            it.getString(0)
        }

    // Commit complete directories only. A cursor position is not a stable SAF checkpoint.
    private fun batch(db: SQLiteDatabase, source: Source, background: Boolean = false) {
        var processed = 0
        repeat(8) {
            if (documentState(db,source.session) != "running") return
            val parent = db.rawQuery("SELECT id FROM pending ORDER BY rowid LIMIT 1",null).use {
                if (!it.moveToFirst()) {
                    db.execSQL("UPDATE source SET state='complete' WHERE slot=1 AND session=? AND state='running'",
                        arrayOf(source.session))
                    return
                }
                it.getString(0)
            }
            verify(source,background=background)
            if (!source.tree || (parent != source.root && !parent.startsWith(source.root+"/")) ||
                !DocumentPolicy.allowed(parent,true)) throw DocumentError("restricted")
            val uri = Docs.buildChildDocumentsUriUsingTree(source.uri,parent)
            val cursor = resolver.query(uri,columns,null,null,null) ?: throw DocumentError("unavailable")
            cursor.use {
                if (it.extras.getBoolean(Docs.EXTRA_LOADING) || it.extras.getString(Docs.EXTRA_ERROR) != null)
                    throw DocumentError("unavailable")
                db.atomic {
                    var seen = 0
                    var skipped = 0
                    while (it.moveToNext()) {
                        if (seen++ % 100 == 0) active(background)
                        val row = it.metadata()
                        if (row == null || !DocumentPolicy.child(parent,row.id)) skipped++
                        else {
                            scanItem.update(source.session,"documents",row.name)
                            insert(db,row)
                        }
                    }
                    verify(source,background=background)
                    db.delete("pending","id=?",arrayOf(parent))
                    db.execSQL("UPDATE source SET processed=processed+?,skipped=skipped+?",arrayOf(seen,skipped))
                    processed += seen
                }
            }
            if (processed >= 200) return
        }
        if (db.rawQuery("SELECT 1 FROM pending LIMIT 1",null).use { !it.moveToFirst() }) {
            db.execSQL("UPDATE source SET state='complete' WHERE slot=1 AND session=? AND state='running'",
                arrayOf(source.session))
        }
    }

    private fun Cursor.saved() = DocumentRow(text("id")!!,text("name")!!,text("kind")!!,
        number("size"),number("modified"),text("mime"))

    private fun page(db: SQLiteDatabase, source: Source, call: MethodCall): Map<String,Any> {
        val offset = call.argument<Int>("offset") ?: 0
        require(offset >= 0 && offset % 40 == 0)
        val state = db.rawQuery("""SELECT processed,skipped,state
            FROM source WHERE slot=1""",null).use {
            check(it.moveToFirst())
            mapOf("session" to source.session,"tree" to source.tree,
                "source" to if (scanItem.masked) "Sumber disamarkan" else DocumentPolicy.label(source.root.substringAfter(':')),
                "processed" to it.number("processed")!!,"skipped" to it.number("skipped")!!,
                "state" to it.text("state")!!,"ready" to (it.text("state") == "complete"))
        }
        if (state["ready"] != true) {
            val reason = ScanPauseReason.read(context, source.session)
            return state + scanItem.fields(source.session,"documents") +
                if (reason != null) mapOf("pauseReason" to reason) else emptyMap()
        }
        scanItem.clear()
        val kind = call.argument<String>("kind") ?: "all"
        val size = call.argument<String>("size") ?: "all"
        val age = call.argument<String>("age") ?: "all"
        val order = if (call.argument<String>("sort") == "date") "modified" else "size"
        val filter = StringBuilder(" WHERE 1=1")
        val args = mutableListOf<String>()
        if (kind != "all") {
            filter.append(" AND kind=?")
            args.add(kind)
        }
        filter.append(when (size) {
            "small" -> " AND size<1048576"
            "medium" -> " AND size>=1048576 AND size<10485760"
            "large" -> " AND size>=10485760"
            "unknown" -> " AND size IS NULL"
            "all" -> ""
            else -> throw IllegalArgumentException()
        })
        when (age) {
            "unknown" -> filter.append(" AND modified IS NULL")
            "recent","older" -> {
                filter.append(if (age=="recent") " AND modified>=?" else " AND modified<?")
                args.add((call.argument<Number>("since")?.toLong() ?: throw IllegalArgumentException()).toString())
            }
            "all" -> Unit
            else -> throw IllegalArgumentException()
        }
        val count = db.rawQuery("SELECT COUNT(*) FROM documents$filter",args.toTypedArray()).use {
            it.moveToFirst()
            it.getLong(0)
        }
        val rows = mutableListOf<Map<String,Any?>>()
        db.rawQuery("SELECT * FROM documents$filter ORDER BY $order DESC,key LIMIT 40 OFFSET ?",
            (args+offset.toString()).toTypedArray()).use {
            while (it.moveToNext()) rows.add(it.saved().response(it.number("key")!!))
        }
        return state + mapOf("offset" to offset,"count" to count,"rows" to rows,
            "mask" to scanItem.masked)
    }

    private fun preview(db: SQLiteDatabase, source: Source, key: Long): Map<String,Any?> {
        val row = db.rawQuery("SELECT * FROM documents WHERE key=?",arrayOf(key.toString())).use {
            if (!it.moveToFirst()) throw DocumentError("changed")
            it.saved()
        }
        if (lookup(source,row.id) != row) throw DocumentError("changed")
        val text = if (row.kind == "text") try {
            resolver.openInputStream(source.document(row.id))?.use(DocumentPolicy::preview)
        } catch (_: IOException) { null } else null
        verify(source)
        if (lookup(source,row.id) != row) throw DocumentError("changed")
        return row.response(key) + mapOf("session" to source.session,
            "text" to text?.first,"truncated" to (text?.second == true))
    }
}

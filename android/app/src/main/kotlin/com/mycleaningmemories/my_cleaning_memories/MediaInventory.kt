package com.mycleaningmemories.my_cleaning_memories

import android.Manifest.permission
import android.app.PendingIntent
import android.os.SystemClock
import android.content.ContentResolver
import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.content.pm.PackageManager
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteFullException
import android.os.Build
import android.os.Bundle
import android.os.StatFs
import android.provider.MediaStore
import android.provider.MediaStore.MediaColumns as Columns
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import java.io.File
import java.io.IOException
import java.util.UUID
import java.util.concurrent.atomic.AtomicReference

internal data class MediaScope(val images: Boolean, val videos: Boolean, val selected: Boolean) {
    val access get() = when {
        images && videos -> "full"
        images || videos || selected -> "partial"
        else -> "denied"
    }

    companion object {
        fun read(context: Context): MediaScope {
            fun granted(name: String) = context.checkSelfPermission(name) == PackageManager.PERMISSION_GRANTED
            if (Build.VERSION.SDK_INT < 33) {
                val shared = granted(permission.READ_EXTERNAL_STORAGE)
                return MediaScope(shared, shared, false)
            }
            return MediaScope(
                granted(permission.READ_MEDIA_IMAGES),
                granted(permission.READ_MEDIA_VIDEO),
                Build.VERSION.SDK_INT >= 34 && granted(permission.READ_MEDIA_VISUAL_USER_SELECTED),
            )
        }
    }
}

internal class MediaInventory(private val context: Context) {
    val scanItem = ScanItem(context)
    private val scanLock = Any()
    @Volatile private var epoch = 0L
    @Volatile private var accessToken = UUID.randomUUID().toString()
    @Volatile private var active: String? = null
    @Volatile private var partialResult: String? = null
    // Only an idle reader can be closed by an Android lifecycle callback.
    private val idleReader = AtomicReference<ReceiptReader?>()
    private val store by lazy { ScanStore(db) }
    private val trash by lazy { TrashStore(db,context) }
    private val cleanup by lazy { CleanupStore(db,store.reviews) }
    @Volatile private var revision = UUID.randomUUID().toString()
    @Volatile private var plan: CleanupPlan? = null

    @Synchronized
    fun closeReview(token: String?) {
        if (token == revision) invalidatePlan()
    }

    @Synchronized
    private fun invalidatePlan() {
        revision = UUID.randomUUID().toString()
        plan = null
    }

    private val preferences by lazy {
        context.getSharedPreferences("protection_display", Context.MODE_PRIVATE)
    }

    private val directory get() = context.noBackupFilesDir
    private val db by lazy { openDatabase(directory) }

    private companion object {
        private var database: SQLiteDatabase? = null
        private val trashLock = Any()

        @Synchronized
        fun openDatabase(directory: File): SQLiteDatabase {
            database?.let { return it }
            val opened = SQLiteDatabase.openOrCreateDatabase(File(directory, "inventory.db"), null)
            try {
                opened.apply {
                    execSQL("""CREATE TABLE IF NOT EXISTS files (
                        session TEXT NOT NULL, volume TEXT NOT NULL, media_id INTEGER NOT NULL,
                        video INTEGER NOT NULL, uri TEXT NOT NULL, name TEXT, folder TEXT, mime TEXT,
                        size INTEGER, modified INTEGER, taken INTEGER, width INTEGER, height INTEGER,
                        favorite INTEGER, generation INTEGER, PRIMARY KEY(session, volume, media_id))""")
                    execSQL("CREATE INDEX IF NOT EXISTS largest ON files(session, size DESC, volume, media_id)")
                    execSQL("""CREATE TABLE IF NOT EXISTS published (
                        id INTEGER PRIMARY KEY, session TEXT NOT NULL, finished INTEGER NOT NULL,
                        partial INTEGER NOT NULL, images INTEGER, videos INTEGER, bytes INTEGER, unknown INTEGER)""")
                }
            } catch (e: Exception) {
                opened.close()
                throw e
            }
            database = opened
            return opened
        }

        const val BATCH = 200
        const val PAGE = 40
        const val MIN_FREE_BYTES = 4L * 1024 * 1024
        val PROJECTION = arrayOf(Columns._ID, Columns.DISPLAY_NAME, Columns.RELATIVE_PATH,
            Columns.MIME_TYPE, Columns.SIZE, Columns.DATE_MODIFIED, Columns.DATE_TAKEN,
            Columns.WIDTH, Columns.HEIGHT, Columns.IS_FAVORITE, Columns.GENERATION_MODIFIED)
    }

    fun invalidateAccess() = synchronized(scanLock) {
        scanItem.clear()
        epoch++
        idleReader.getAndSet(null)?.close()
        invalidatePlan()
        accessToken = UUID.randomUUID().toString()
        partialResult = null
        active = null
    }

    internal fun readNextWorkerBatch(session: String?, resume: Boolean): Map<String, Any> {
        val scope = MediaScope.read(context)
        if (scope.access == "denied") throw SecurityException()
        return synchronized(scanLock) { readBatch(scope, session, epoch, resume) }
    }

    internal fun workerProgress(): Map<String, Any>? = synchronized(scanLock) {
        val scope = MediaScope.read(context)
        if (scope.access == "denied") return@synchronized null
        pending(scope)?.let(::progressResponse)
    }

    internal fun flushCheckpoint() = synchronized(scanLock) {
        if (File(directory, "inventory.db").exists()) {
            // Each batch commits its rows and cursor together before this barrier.
            runCatching { db.rawQuery("PRAGMA wal_checkpoint(PASSIVE)", null).use { it.moveToFirst() } }
        }
        Unit
    }

    internal fun requestWorkerPause(session: String) = synchronized(scanLock) {
        store.requestPause(session)
    }

    internal fun requestWorkerCancel(session: String) = synchronized(scanLock) {
        store.requestCancel(session)
    }

    internal fun settleWorkerRequest(session: String): String = synchronized(scanLock) {
        val state = store.settleRequest(session)
        if (state != "running") {
            active = null
            scanItem.clear()
        }
        state
    }

    internal fun cancelWorkerScan(session: String) = synchronized(scanLock) {
        store.cancel(session)
        active = null
    }

    internal fun publishWorkerScan(session: String) = synchronized(scanLock) {
        val scope = MediaScope.read(context)
        if (scope.access == "denied") throw SecurityException()
        val requestEpoch = epoch
        val progress = current(scope, session)
        check(active == progress.session && progress.state == "running")
        if (progress.changedSources(sources(scope)).isNotEmpty()) throw SourceChanged()
        db.atomic {
            store.publish(progress, scope.access == "partial")
            requireCurrent(scope, requestEpoch)
        }
        active = null
        if (scope.access == "partial") partialResult = progress.session
        scanItem.clear()
    }

    internal fun candidateCount(session: String): Long = synchronized(scanLock) {
        val scope = MediaScope.read(context)
        if (scope.access == "denied") throw SecurityException()
        requirePublished(scope,session)
        db.rawQuery("""SELECT COUNT(*) FROM (
            SELECT h.volume,h.media_id FROM hashes h JOIN duplicate_groups g USING(session,size,digest)
                WHERE h.session=? AND h.done=1
            UNION SELECT v.volume,v.media_id FROM visual_pairs p JOIN visual_features v
                ON v.session=p.session AND v.id IN (p.reference,p.candidate) WHERE p.session=?
            UNION SELECT volume,media_id FROM photo_tags WHERE session=? AND shot_hint IS NOT NULL
            UNION SELECT volume,media_id FROM review_items WHERE session=? AND receipt IN ('likely','uncertain','failed')
        )""",Array(4) { session }).use { it.moveToFirst(); it.getLong(0) }
    }

    internal fun markWorkerScanStarted() = synchronized(scanLock) {
        // A persisted running session can be adopted after the process was restarted.
        active = null
    }

    private fun confirmTrash(
        scope: MediaScope, requestEpoch: Long, session: String?, token: String?, planId: String?,
        show: (PendingIntent, () -> Boolean) -> TrashAnswer,
    ): Map<String,Any?> {
        val approved = plan ?: throw ReviewDenied("selection_changed")
        plan = null
        if (planId != approved.id || session != approved.session || token != approved.revision ||
            SystemClock.elapsedRealtime() - approved.created !in 0L..120000L)
            throw ReviewDenied("selection_changed")
        fun valid() = requestEpoch == epoch && revision == token
        fun guard() {
            requireCurrent(scope,requestEpoch)
            if (!valid()) throw ReviewDenied("selection_changed")
        }
        var offset = 0L
        var started = false
        try {
            while (offset < approved.count) {
                guard()
                if (requireReviewable(scope,approved.session)) store.receipts.requireStagedChoicesSafe(approved.session)
                val before = sources(scope)
                if (offset == 0L && approved.sources != before) throw SourceChanged()
                val verified = cleanup.prepare(context,session,token,::valid,::guard,
                    offset,TrashStore.LIMIT.toLong()) { count,bytes ->
                    if (approved.count != count || approved.bytes != bytes) throw ReviewDenied("selection_changed")
                    approved.id
                }
                if (verified["plan"] != approved.id)
                    throw ReviewDenied(verified["reason"] as? String ?: "unverified")
                val request = trash.arm(approved,offset) {
                    if (sources(scope) != before) throw SourceChanged()
                    guard()
                }
                started = true
                val answer = show(request) { valid() && MediaScope.read(context) == scope }
                val allVerified = trash.reconcile(approved.id,answer)
                if (answer == TrashAnswer.APPROVED && valid())
                    cleanup.verifyRetained(context,session,::valid,::guard)
                if (!allVerified || !valid()) break
                offset += TrashStore.LIMIT
            }
        } catch (e: Exception) {
            if (!started) throw e
            // Keep prior outcomes, stop unsent batches and never repeat a pending request.
            trash.reconcile(approved.id,TrashAnswer.LOST)
        } finally {
            if (started) invalidatePlan()
        }
        trash.finish(approved.id)
        return checkNotNull(trash.report())
    }

    fun register(messenger: BinaryMessenger, show: (PendingIntent, () -> Boolean) -> TrashAnswer) {
        MethodChannel(
            messenger, "com.mycleaningmemories/inventory",
            StandardMethodCodec.INSTANCE, messenger.makeBackgroundTaskQueue(),
        ).setMethodCallHandler { call, result ->
            try {
                if (call.hasArgument("documentKey") || call.hasArgument("kind") || call.hasArgument("uri"))
                    throw ReviewDenied("invalid_action")
                if (call.method != "readBatch") idleReader.getAndSet(null)?.close()
                if (call.method == "clearMediaIndex") {
                    require(call.arguments == null)
                    synchronized(scanLock) {
                        synchronized(trashLock) {
                            if (File(directory,"inventory.db").exists()) store.clearMediaIndex(trash)
                            invalidateAccess()
                        }
                    }
                    result.success(true)
                    return@setMethodCallHandler
                }
                val session = call.argument<String>("session")
                val scope = MediaScope.read(context)
                if (scope.access == "denied") throw SecurityException()
                val requestEpoch = epoch
                when (call.method) {
                    "getScanState" -> {
                        val (report,progress) = synchronized(scanLock) {
                            val cleanup = if (File(directory,"inventory.db").exists()) {
                                synchronized(trashLock) {
                                    trash.recover()
                                    trash.report()
                                }
                            } else null
                            cleanup to pending(scope)?.let { saved ->
                                // A process can die between committing a control and settling its batch.
                                val service = ScanForegroundService.currentStatus()
                                if (saved.state in setOf("cancel_requested","pause_requested") &&
                                    !(service["active"] == true && service["source"] == "media")) {
                                    if (settleWorkerRequest(saved.session) == "cancelled") {
                                        mapOf("state" to "cancelled")
                                    } else progressResponse(store.progress(saved.session))
                                } else progressResponse(saved)
                            }
                        }
                        result.success(if (report == null) progress else
                            mapOf("progress" to progress,"cleanup" to report))
                    }
                    "getCleanupResult" -> result.success(trash.report(
                        requireNotNull(call.argument<Int>("offset")),requireNotNull(call.argument<String>("operation"))))
                    "confirmTrash" -> result.success(synchronized(trashLock) {
                        confirmTrash(scope,requestEpoch,session,call.argument<String>("revision"),
                            call.argument<String>("plan"),show)
                    })
                    "readBatch" -> result.success(readNextWorkerBatch(session,
                        call.argument<Boolean>("resume") == true))
                    "pauseScan", "cancelScan" -> {
                        result.success(synchronized(scanLock) {
                            val current = current(scope, session)
                            val cancel = call.method == "cancelScan"
                            if (cancel) store.cancel(current.session)
                            else store.setState(current.session, "paused")
                            active = null
                            scanItem.clear()
                            if (cancel) ScanForegroundService.dismissCheckpoint(context,"media",current.session)
                            if (cancel) true else progressResponse(store.progress(current.session))
                        })
                    }
                    "publishScan" -> {
                        invalidatePlan()
                        publishWorkerScan(requireNotNull(session))
                        result.success(true)
                    }
                    "readProtections", "setProtectionMask" -> {
                        val id = requireNotNull(session)
                        requirePublished(scope,id)
                        requireCurrent(scope,requestEpoch)
                        if (call.method == "setProtectionMask") {
                            val mask = requireNotNull(call.argument<Boolean>("mask"))
                            result.success(preferences.edit().putBoolean("mask",mask).commit())
                        } else {
                            val page = store.reviews.protections(id,PAGE,requireNotNull(call.argument<Int>("offset")))
                            val mask = preferences.getBoolean("mask",false)
                            requireCurrent(scope,requestEpoch)
                            result.success(page + ("mask" to mask))
                        }
                    }
                    "readPhotos" -> {
                        val id = requireNotNull(session)
                        requirePublished(scope,id)
                        val page = store.photos.page(id,requireNotNull(call.argument<String>("category")),
                            requireNotNull(call.argument<String>("source")),requireNotNull(call.argument<String>("date")),
                            call.argument<Number>("start")?.toLong(),call.argument<Number>("end")?.toLong(),
                            requireNotNull(call.argument<Int>("offset")))
                        requireCurrent(scope,requestEpoch)
                        result.success(page)
                    }
                    "readSimilar" -> {
                        val id = requireNotNull(session)
                        requireReviewable(scope,id)
                        val pair = requireNotNull(call.argument<Int>("pair"))
                        val count = store.similar.status(id)?.get("visualPairs") ?: 0L
                        require(pair >= 0 && pair < count)
                        result.success(store.similar.comparison(context,id,pair) {
                            requireCurrent(scope,requestEpoch)
                        })
                    }
                    "readDuplicates" -> {
                        val id = requireNotNull(session)
                        requirePublished(scope,id)
                        val page = store.duplicates.page(id, requireNotNull(call.argument<Int>("group")),
                            requireNotNull(call.argument<Int>("offset")))
                        requireCurrent(scope, requestEpoch)
                        result.success(page)
                    }
                    "readSelection", "removeSelection", "prepareCleanup" -> {
                        val id = requireNotNull(session)
                        val token = revision
                        val expected = call.argument<String>("revision")
                        fun guard() {
                            requireCurrent(scope,requestEpoch)
                            if (token != revision) throw ReviewDenied("selection_changed")
                        }
                        plan = null
                        val staged = requireReviewable(scope,id)
                        guard()
                        if ((call.method != "readSelection" || expected != null) && expected != token)
                            throw ReviewDenied("selection_changed")
                        val offset = call.argument<Int>("offset") ?: 0
                        val response = when (call.method) {
                            "prepareCleanup" -> {
                                if (staged) store.receipts.requireStagedChoicesSafe(id)
                                val hashes = store.duplicates.status(id)
                                if (hashes == null || hashes["hashTotal"] != hashes["hashChecked"])
                                    throw ReviewDenied("unverified")
                                val before = sources(scope)
                                cleanup.prepare(context,id,token,{ epoch == requestEpoch && revision == token },::guard) { count,bytes ->
                                    if (before != sources(scope)) throw SourceChanged()
                                    if (requireReviewable(scope,id)) store.receipts.requireStagedChoicesSafe(id)
                                    synchronized(this@MediaInventory) {
                                        guard()
                                        val validated = CleanupPlan(id,token,before,count,bytes)
                                        plan = validated
                                        validated.id
                                    }
                                }
                            }
                            "removeSelection" -> {
                                db.atomic {
                                    cleanup.remove(id,requireNotNull(call.argument<String>("volume")),
                                        requireNotNull(call.argument<Number>("id")).toLong())
                                    guard()
                                }
                                invalidatePlan()
                                cleanup.page(id,revision,offset)
                            }
                            else -> cleanup.page(id,token,offset)
                        }
                        if (call.method == "prepareCleanup") {
                            guard()
                            if (response["plan"] != plan?.id) throw ReviewDenied("selection_changed")
                        }
                        requireCurrent(scope,requestEpoch)
                        result.success(response)
                    }
                    "getPreview", "setDecision" -> {
                        val id = requireNotNull(session)
                        val action = if (call.method == "setDecision")
                            requireNotNull(call.argument<String>("action")) else null
                        val receiptAction = action == "checkReceipt" || action == "unlockReceipt"
                        val volume = requireNotNull(call.argument<String>("volume"))
                        val mediaId = requireNotNull(call.argument<Number>("id")).toLong()
                        var latestReading: String? = null
                        fun review(): Map<String,Any?> {
                            val staged = requireReviewable(scope,id)
                            if (staged && (!store.similar.contains(id,volume,mediaId) || receiptAction))
                                throw ReviewDenied("unverified")
                            val receiptPending = staged && !store.receipts.canSelectStaged(id,volume,mediaId)
                            val hashes = store.duplicates.status(id)
                            if (receiptAction) latestReading = store.receipts.change(context,id,volume,mediaId,
                                action == "unlockReceipt",call.argument<String>("expected")) {
                                    requireCurrent(scope,requestEpoch)
                                }
                            return store.reviews.review(context,id,volume,mediaId,if (receiptAction) null else action,
                                call.argument<String>("expected"),
                                hashes != null && hashes["hashTotal"] == hashes["hashChecked"], { epoch == requestEpoch },
                                receiptPending) {
                                requireCurrent(scope, requestEpoch)
                                if (requireReviewable(scope,id) &&
                                    !store.similar.contains(id,volume,mediaId)) throw ReviewDenied("unverified")
                            }
                        }
                        if (action != null) invalidatePlan()
                        val response = review().toMutableMap()
                        if (action != null) response["selected"] = cleanup.count(id)
                        if (latestReading != null) response["latestReading"] = latestReading
                        if (receiptAction) response["receipts"] = store.receipts.summary(id)
                        requireCurrent(scope,requestEpoch)
                        result.success(response)
                    }
                    "readPage" -> result.success(readPage(scope, session, call.argument<Int>("offset") ?: 0,requestEpoch))
                    else -> result.notImplemented()
                }
            } catch (e: ReviewDenied) {
                result.error(e.reason, null, null)
            } catch (_: SecurityException) {
                invalidatePlan()
                result.error("access_changed", null, null)
            } catch (_: VolumeUnavailable) {
                result.error("volume_unavailable", null, null)
            } catch (_: SourceChanged) {
                result.error("source_changed", null, null)
            } catch (_: SQLiteFullException) {
                result.error("storage_full", null, null)
            } catch (_: Exception) {
                result.error("inventory_unavailable", null, null)
            }
        }
    }

    private fun requirePublished(scope: MediaScope, id: String) {
        val slot = if (scope.access == "full") "1" else "2"
        if (slot == "2" && partialResult != id) throw SecurityException()
        db.rawQuery("SELECT 1 FROM published WHERE id=? AND session=?",
            arrayOf(slot, id)).use { if (!it.moveToFirst()) throw SecurityException() }
    }

    // Only expose completed visual comparisons from the current full-access scan.
    // The OCR queue must exist before any staged selection is accepted.
    private fun requireReviewable(scope: MediaScope, id: String): Boolean {
        try {
            requirePublished(scope,id)
            return false
        } catch (_: SecurityException) {
            if (scope.access != "full" || pending(scope)?.session != id ||
                (store.similar.status(id)?.get("visualPairs") ?: -1L) < 0 ||
                store.receipts.status(id) == null) throw SecurityException()
            return true
        }
    }

    private class SourceChanged : Exception()

    // Android can change the selected files without changing permission flags.
    private fun scopeKey(scope: MediaScope) = if (scope.access == "full") "full"
        else "partial:$accessToken:${scope.images}:${scope.videos}:${scope.selected}"

    private fun pending(scope: MediaScope): ScanProgress? =
        if (!File(directory, "inventory.db").exists()) null else store.pending(scopeKey(scope))

    private fun current(scope: MediaScope, session: String?): ScanProgress {
        val progress = pending(scope)
        if (progress == null || session != progress.session) throw SecurityException()
        return progress
    }

    private fun sources(scope: MediaScope): List<ScanSource> {
        val volumes = MediaStore.getExternalVolumeNames(context).sorted()
        if (volumes.isEmpty()) throw VolumeUnavailable()
        return buildList {
            for (volume in volumes) {
                val version = MediaStore.getVersion(context, volume)
                if (version.isNullOrBlank()) throw VolumeUnavailable()
                val generation = MediaStore.getGeneration(context, volume)
                if (generation < 0) throw VolumeUnavailable()
                if (scope.images || scope.selected) add(ScanSource(volume, false, version, generation))
                if (scope.videos || scope.selected) add(ScanSource(volume, true, version, generation))
            }
        }
    }

    private fun requireCurrent(scope: MediaScope, requestEpoch: Long) {
        if (requestEpoch != epoch || MediaScope.read(context) != scope) throw SecurityException()
    }

    private fun readBatch(scope: MediaScope, session: String?, requestEpoch: Long, resume: Boolean): Map<String, Any> {
        if (StatFs(directory.absolutePath).availableBytes < MIN_FREE_BYTES) throw SQLiteFullException()
        var restarted = false
        val progress = if (session == null) {
            check(pending(scope) == null)
            val id = UUID.randomUUID().toString()
            val sources = sources(scope)
            requireCurrent(scope, requestEpoch)
            store.begin(id, scopeKey(scope), sources)
            active = id
            store.progress(id)
        } else {
            val saved = current(scope, session)
            if (resume) {
                val latest = sources(scope)
                val candidates = saved.changedSources(latest)
                val refreshed = candidates.filter { fresh ->
                    val old = saved.sources.find { it.volume == fresh.volume && it.video == fresh.video }
                    scope.access == "full" && old != null && old.version == fresh.version &&
                        prefixUnchanged(saved.session, old)
                }.map { fresh ->
                    val old = saved.sources.first { it.volume == fresh.volume && it.video == fresh.video }
                    val hasNew = old.complete && query(old, arrayOf(Columns._ID), "${Columns._ID} > ?",
                        arrayOf(old.lastId.toString())).use { it.moveToFirst() }
                    fresh.copy(lastId = old.lastId, complete = old.complete && !hasNew)
                }
                // MediaStore can change while the prefix is being checked.
                if (latest != sources(scope)) throw SourceChanged()
                val refreshedKeys = refreshed.map { it.volume to it.video }.toSet()
                val changed = candidates.filter { (it.volume to it.video) !in refreshedKeys }
                restarted = changed.isNotEmpty()
                requireCurrent(scope, requestEpoch)
                store.resume(session, changed, refreshed)
                ScanPauseReason.clear(context, session)
                ScanForegroundService.dismissCheckpoint(context,"media",session)
                active = session
                store.progress(session)
            } else {
                check(active == session)
                saved
            }
        }
        if (resume || session == null) scanItem.clear()
        val source = progress.next
        if (source != null) {
            if (source.volume !in MediaStore.getExternalVolumeNames(context)) throw VolumeUnavailable()
            val baseline = if (scope.access == "full") store.baseline(source) else null
            val batch = queryBatch(source, progress.session, baseline)
            db.atomic {
                if (baseline != null) store.copyRows(baseline, progress.session, source, batch.reused)
                for (row in batch.rows) db.insertOrThrow("files", null, row)
                val count = batch.rows.size + batch.reused.size
                if (!source.video && count > 0) store.photos.index(progress.session,source) {
                    requireCurrent(scope,requestEpoch)
                }
                store.saveBatch(progress.session, source.copy(lastId = batch.lastId, complete = count < BATCH),
                    count, batch.reused.size)
                requireCurrent(scope, requestEpoch)
            }
        }
        val updated = store.progress(progress.session)
        if (updated.next == null) {
            val status = store.duplicates.status(updated.session)
            if (status == null) {
                if (updated.changedSources(sources(scope)).isNotEmpty()) throw SourceChanged()
                db.atomic {
                    store.duplicates.prepare(updated.session, scope.access == "full")
                    requireCurrent(scope, requestEpoch)
                }
            } else if (status.getValue("hashChecked") < status.getValue("hashTotal")) {
                checkDuplicates(updated, scope, requestEpoch)
            } else {
                val id = updated.session
                val visual = store.similar.status(id)
                fun guard() = requireCurrent(scope,requestEpoch)
                when {
                    visual == null -> db.atomic {
                        store.similar.prepare(id,scope.access == "full")
                        guard()
                    }
                    visual.getValue("visualChecked") < visual.getValue("visualTotal") ->
                        store.similar.readBatch(context,id,scanItem,::guard)
                    visual.getValue("visualPairs") < 0 ->
                        store.similar.pair(id,visual.getValue("visualTotal").toInt(),::guard)
                    else -> {
                        val ocr = store.receipts.status(id)
                        if (ocr == null) db.atomic {
                            store.receipts.prepare(id)
                            guard()
                        } else if (ocr["ocrChecked"] != ocr["ocrTotal"]) {
                            val reader = idleReader.getAndSet(null) ?: ReceiptReader(context)
                            try {
                                store.receipts.readBatch(context,id,reader,scanItem,::guard)
                                guard()
                            } catch (e: Throwable) {
                                reader.close()
                                throw e
                            }
                            idleReader.set(reader)
                            if (epoch != requestEpoch) idleReader.getAndSet(null)?.close()
                        }
                    }
                }
            }
        }
        val result = progressResponse(updated)
        return result + ("restarted" to restarted) + scanItem.fields(updated.session, result["stage"] as? String)
    }

    private fun progressResponse(progress: ScanProgress): Map<String, Any> {
        val reason = ScanPauseReason.read(context, progress.session)
        val response = progress.response() + if (reason != null) mapOf("pauseReason" to reason) else emptyMap()
        if (progress.next != null) return response
        val status = store.duplicates.status(progress.session)
        val complete = status != null && status.getValue("hashChecked") == status.getValue("hashTotal")
        val visual = if (complete) store.similar.status(progress.session) else null
        val ocr = if ((visual?.get("visualPairs") ?: -1L) >= 0) store.receipts.status(progress.session) else null
        val stage = when {
            !complete -> "duplicates"
            visual == null || visual.getValue("visualChecked") < visual.getValue("visualTotal") -> "similar"
            visual.getValue("visualPairs") < 0 -> "matching"
            ocr == null || ocr["ocrChecked"] != ocr["ocrTotal"] -> "receipts"
            else -> "verify"
        }
        return response + status.orEmpty() + visual.orEmpty() + ocr.orEmpty() +
            mapOf("stage" to stage, "ready" to (stage == "verify"))
    }

    private fun prefixUnchanged(session: String, source: ScanSource): Boolean {
        val expected = db.rawQuery(
            "SELECT COUNT(*) FROM files WHERE session=? AND volume=? AND video=?",
            arrayOf(session, source.volume, if (source.video) "1" else "0"),
        ).use { it.moveToFirst(); it.getLong(0) }
        var last = -1L
        var checked = 0L
        while (true) {
            val versions = linkedMapOf<Long, Long?>()
            val legacy = mutableMapOf<Long, ScanPrefixIdentity>()
            val where = "${Columns._ID} > ? AND ${Columns._ID} <= ${source.lastId}"
            query(source, PROJECTION, where,
                arrayOf(last.toString())).use { cursor ->
                while (versions.size < BATCH && cursor.moveToNext()) {
                    val id = cursor.number(Columns._ID) ?: return false
                    if (id <= last) return false
                    last = id
                    val generation = cursor.number(Columns.GENERATION_MODIFIED)
                    versions[id] = generation
                    if (generation == null || generation == 0L) legacy[id] = cursor.prefixIdentity(false)
                }
            }
            if (versions.isEmpty()) break
            checked += versions.size
            val versioned = versions.filterValues { it != null && it > 0 }
            if (checked > expected || store.reusableIds(session, source, versioned).size != versioned.size ||
                !legacyPrefixUnchanged(session, source, legacy))
                return false
        }
        return checked == expected
    }

    private fun legacyPrefixUnchanged(
        session: String, source: ScanSource, identities: Map<Long, ScanPrefixIdentity>,
    ): Boolean {
        if (identities.isEmpty()) return true
        val args = arrayOf(session, source.volume, if (source.video) "1" else "0",
            *identities.keys.map { it.toString() }.toTypedArray())
        val seen = mutableSetOf<Long>()
        db.rawQuery("""SELECT * FROM files WHERE session=? AND volume=? AND video=?
            AND (generation IS NULL OR generation=0) AND media_id IN (${placeholders(identities.size)})""",
            args).use { cursor ->
            while (cursor.moveToNext()) {
                val id = cursor.number("media_id") ?: return false
                val current = identities[id] ?: return false
                if (!current.matchesLegacy(cursor.prefixIdentity(true))) return false
                seen.add(id)
            }
        }
        return seen.size == identities.size
    }

    private fun Cursor.prefixIdentity(stored: Boolean) = ScanPrefixIdentity(
        text(if (stored) "name" else Columns.DISPLAY_NAME),
        text(if (stored) "folder" else Columns.RELATIVE_PATH),
        text(if (stored) "mime" else Columns.MIME_TYPE),
        number(if (stored) "size" else Columns.SIZE),
        number(if (stored) "modified" else Columns.DATE_MODIFIED),
        number(if (stored) "taken" else Columns.DATE_TAKEN),
        number(if (stored) "width" else Columns.WIDTH),
        number(if (stored) "height" else Columns.HEIGHT),
        number(if (stored) "favorite" else Columns.IS_FAVORITE),
    )

    private fun checkDuplicates(progress: ScanProgress, scope: MediaScope, requestEpoch: Long) {
        val results = mutableListOf<Pair<HashTarget,String?>>()
        var budget = 8L * 1024 * 1024
        for (item in store.duplicates.pending(progress.session)) {
            if (results.isNotEmpty() && item.size > budget) break
            requireCurrent(scope, requestEpoch)
            val source = progress.sources.single { it.volume == item.volume && it.video == item.video }
            scanItem.update(progress.session,"duplicates",item.name)
            val digest = try {
                fingerprint(source, item, requestEpoch)
            } catch (_: IOException) {
                null
            } catch (_: SecurityException) {
                requireCurrent(scope, requestEpoch)
                null
            }
            results.add(item to digest)
            budget -= item.size
        }
        db.atomic {
            store.duplicates.record(progress.session, results)
            requireCurrent(scope, requestEpoch)
        }
    }

    private fun fingerprint(source: ScanSource, item: HashTarget, requestEpoch: Long): String? {
        if (item.generation == null || item.generation <= 0) return null
        val uri = ContentUris.withAppendedId(source.uri(), item.id)
        val columns = arrayOf(Columns._ID, Columns.SIZE, Columns.GENERATION_MODIFIED,
            Columns.IS_PENDING, Columns.IS_TRASHED)
        fun unchanged(): Boolean {
            if (MediaStore.getVersion(context, item.volume) != source.version) throw SourceChanged()
            return context.contentResolver.query(uri, columns, null, null, null)?.use {
                it.moveToFirst() && it.number(Columns._ID) == item.id &&
                    it.number(Columns.SIZE) == item.size &&
                    it.number(Columns.GENERATION_MODIFIED) == item.generation &&
                    it.number(Columns.IS_PENDING) == 0L && it.number(Columns.IS_TRASHED) == 0L
            } == true
        }
        if (!unchanged()) return null
        val input = context.contentResolver.openInputStream(uri) ?: return null
        val digest = StreamDigest.compute(input, item.size) { epoch == requestEpoch } ?: return null
        return digest.takeIf { unchanged() }
    }

    private data class Batch(val lastId: Long, val reused: List<Long>, val rows: List<ContentValues>)

    private fun queryBatch(source: ScanSource, session: String, previous: String?): Batch {
        val versions = linkedMapOf<Long, Long?>()
        val rows = mutableListOf<ContentValues>()
        val projection = if (previous == null) PROJECTION else arrayOf(Columns._ID, Columns.GENERATION_MODIFIED, Columns.DISPLAY_NAME)
        var last = source.lastId
        query(source, projection, "${Columns._ID} > ?", arrayOf(last.toString())).use {
            while (versions.size < BATCH && it.moveToNext()) {
                val id = checkNotNull(it.number(Columns._ID))
                check(id > last)
                scanItem.update(session, if (source.video) "video" else "image", it.text(Columns.DISPLAY_NAME))
                last = id
                versions[id] = it.number(Columns.GENERATION_MODIFIED)
                if (previous == null) rows.add(it.metadata(source, session, id))
            }
        }
        if (previous == null) return Batch(last, emptyList(), rows)
        val reused = store.reusableIds(previous, source, versions)
        val changed = versions.keys - reused.toSet()
        if (changed.isNotEmpty()) {
            query(source, PROJECTION, "${Columns._ID} IN (${placeholders(changed.size)})",
                changed.map { it.toString() }.toTypedArray()).use {
                val remaining = changed.toMutableSet()
                while (it.moveToNext()) {
                    val id = checkNotNull(it.number(Columns._ID))
                    if (!remaining.remove(id) || versions[id] != it.number(Columns.GENERATION_MODIFIED)) {
                        throw SourceChanged()
                    }
                    rows.add(it.metadata(source, session, id))
                }
                if (remaining.isNotEmpty()) throw SourceChanged()
            }
        }
        return Batch(last, reused, rows)
    }

    private fun ScanSource.uri() = if (video) MediaStore.Video.Media.getContentUri(volume)
        else MediaStore.Images.Media.getContentUri(volume)

    private fun query(source: ScanSource, projection: Array<String>, where: String, values: Array<String>): Cursor {
        val args = Bundle().apply {
            putString(ContentResolver.QUERY_ARG_SQL_SELECTION,
                "$where AND ${Columns.IS_PENDING} = 0 AND ${Columns.IS_TRASHED} = 0")
            putStringArray(ContentResolver.QUERY_ARG_SQL_SELECTION_ARGS, values)
            putStringArray(ContentResolver.QUERY_ARG_SORT_COLUMNS, arrayOf(Columns._ID))
            putInt(ContentResolver.QUERY_ARG_SORT_DIRECTION, ContentResolver.QUERY_SORT_DIRECTION_ASCENDING)
            putInt(ContentResolver.QUERY_ARG_LIMIT, BATCH)
        }
        return context.contentResolver.query(source.uri(), projection, args, null) ?: throw VolumeUnavailable()
    }

    private fun Cursor.number(column: String): Long? {
        val index = getColumnIndex(column)
        return if (index < 0 || isNull(index)) null else getLong(index).takeIf { it >= 0 }
    }

    private fun Cursor.text(column: String): String? {
        val index = getColumnIndex(column)
        return if (index < 0 || isNull(index)) null else getString(index)?.takeIf { it.isNotBlank() }
    }

    private fun Cursor.metadata(source: ScanSource, session: String, id: Long): ContentValues {
        val values = ContentValues()
        values.put("session", session)
        values.put("volume", source.volume)
        values.put("media_id", id)
        values.put("video", source.video)
        values.put("uri", ContentUris.withAppendedId(source.uri(), id).toString())
        values.put("name", text(Columns.DISPLAY_NAME))
        values.put("folder", text(Columns.RELATIVE_PATH))
        values.put("mime", text(Columns.MIME_TYPE))
        values.put("size", number(Columns.SIZE))
        values.put("modified", number(Columns.DATE_MODIFIED))
        values.put("taken", number(Columns.DATE_TAKEN))
        values.put("width", number(Columns.WIDTH))
        values.put("height", number(Columns.HEIGHT))
        values.put("favorite", number(Columns.IS_FAVORITE))
        values.put("generation", number(Columns.GENERATION_MODIFIED))
        return values
    }

    private fun readPage(scope: MediaScope, session: String?, offset: Int, requestEpoch: Long): Map<String, Any?>? {
        require(offset >= 0 && offset % PAGE == 0)
        if (!File(directory, "inventory.db").exists()) return null
        val summary = mutableMapOf<String, Any?>()
        val slot = if (scope.access == "full") "1" else "2"
        val id = db.rawQuery("SELECT * FROM published WHERE id=?", arrayOf(slot)).use {
            if (!it.moveToFirst()) return null
            val id = it.getString(it.getColumnIndexOrThrow("session"))
            if (session != null) check(id == session)
            val partial = it.number("partial") == 1L
            if (partial != (scope.access == "partial")) return null
            // A new selection may have the same permission flags after leaving the app.
            if (partial && partialResult != id) return null
            summary["session"] = id
            summary["partial"] = partial
            for (key in listOf("finished", "images", "videos", "bytes", "unknown")) {
                summary[key] = it.number(key)
            }
            id
        }
        val rows = store.reviews.page(id,PAGE,offset)
        if (scope != MediaScope.read(context)) throw SecurityException()
        summary["selected"] = cleanup.count(id)
        summary["mask"] = preferences.getBoolean("mask", false)
        summary["duplicates"] = store.duplicates.summary(id)
        summary["similar"] = store.similar.status(id)?.let {
            mapOf("pairs" to it.getValue("visualPairs"), "total" to it.getValue("visualTotal"),
                "failed" to it.getValue("visualFailed"), "skipped" to it.getValue("visualSkipped"))
        }
        summary["photos"] = store.photos.summary(id,summary.getValue("images") as Long) {
            requireCurrent(scope,requestEpoch)
        } + ("receipts" to store.receipts.summary(id))
        requireCurrent(scope,requestEpoch)
        summary["rows"] = rows
        summary["offset"] = offset
        summary["limit"] = PAGE
        return summary
    }
}

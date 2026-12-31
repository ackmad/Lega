package com.mycleaningmemories.my_cleaning_memories

import android.content.Context
import android.content.Intent
import io.flutter.plugin.common.BinaryMessenger

/** Process-scoped owners for scan state, shared by the Activity and future scan service. */
internal class ScanCoordinator private constructor(context: Context) {
    private val appContext = context.applicationContext
    internal val media = MediaInventory(appContext)
    internal val documents = LocalDocuments(appContext)

    @Volatile private var activityResumed = false
    @Volatile private var backgroundScanActive = false

    fun register(
        messenger: BinaryMessenger,
        pick: (Boolean) -> Intent?,
        showTrash: (android.app.PendingIntent, () -> Boolean) -> TrashAnswer,
    ) {
        documents.register(messenger,pick)
        media.register(messenger,showTrash)
    }

    fun displayStatus(): Map<String, Any?> {
        val status = ScanForegroundService.currentStatus()
        if (status["active"] != true) return status
        val session = status["session"] as? String
        val progress = status["progress"] as? Map<*, *>
        val item = if (status["source"] == "documents") {
            documents.scanItem.fields(session,"documents")
        } else {
            if (MediaScope.read(appContext).access == "denied") throw SecurityException()
            media.scanItem.fields(session,progress?.get("stage") as? String)
        }
        return status + item
    }

    // Main-thread signal for notification actions while the app is visible.
    var onScanControl: ((String) -> Unit)? = null

    fun activityResumed() {
        activityResumed = true
        documents.foreground = true
    }

    fun activityPaused() {
        activityResumed = false
        documents.foreground = false
    }

    fun activityStopped() {
        if (!backgroundScanActive && ScanForegroundService.currentStatus()["active"] != true) {
            media.invalidateAccess()
        }
    }

    fun flushCheckpoint(source: String) {
        if (source == ScanForegroundService.SOURCE_MEDIA) media.flushCheckpoint()
        else documents.flushCheckpoint()
    }

    fun backgroundScanStarted() {
        backgroundScanActive = true
        media.markWorkerScanStarted()
    }

    fun backgroundScanStopped() {
        backgroundScanActive = false
        // onStop already skipped invalidation while the service was active. Keep the
        // completed/paused scope available until the Activity's next ordinary onStop.
    }

    fun mediaBatch(session: String?, resume: Boolean): Map<String, Any> =
        media.readNextWorkerBatch(session,resume)

    fun mediaProgress(): Map<String, Any>? = media.workerProgress()
    fun requestMediaPause(session: String) = media.requestWorkerPause(session)
    fun requestMediaCancel(session: String) = media.requestWorkerCancel(session)
    fun settleMediaRequest(session: String): String = media.settleWorkerRequest(session)
    fun cancelMedia(session: String) = media.cancelWorkerScan(session)
    fun publishMedia(session: String) = media.publishWorkerScan(session)

    fun documentProgress(): Map<String, Any>? = documents.scanState()
    fun documentBatch(session: String): Map<String, Any>? = documents.scanNextBatch(session)
    fun resumeDocuments(session: String) = documents.resumeScan(session)
    fun pauseDocuments(session: String) = documents.pauseScan(session)
    fun cancelDocuments(session: String) = documents.cancelScan(session)

    companion object {
        @Volatile private var processInstance: ScanCoordinator? = null

        fun get(context: Context): ScanCoordinator = processInstance ?: synchronized(this) {
            processInstance ?: ScanCoordinator(context).also { processInstance = it }
        }
    }
}

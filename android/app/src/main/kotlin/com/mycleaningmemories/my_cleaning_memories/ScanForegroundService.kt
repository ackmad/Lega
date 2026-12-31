package com.mycleaningmemories.my_cleaning_memories

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.BroadcastReceiver
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.graphics.drawable.Icon
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.os.SystemClock
import android.util.Log

/** Runs one already-authorized local scan from a user-initiated Activity or notification action. */
internal class ScanForegroundService : Service() {
    private val coordinator by lazy { ScanCoordinator.get(applicationContext) }
    private val notifications by lazy { getSystemService(NotificationManager::class.java) }
    private val checkpoint by lazy { ScanServiceCheckpoint(applicationContext) }
    private val workerLock = Any()
    @Volatile private var worker: Thread? = null
    @Volatile private var destroyed = false
    @Volatile private var pauseAtBoundary = false
    @Volatile private var cancelAtBoundary = false
    @Volatile private var timedOut = false
    @Volatile private var foreground = false
    @Volatile private var scanSource = SOURCE_MEDIA
    @Volatile private var scanSession: String? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private var lastNoticeAt = 0L
    private var lastProgress: Map<String, Any> = emptyMap()
    @Volatile private var flushRequested = false
    private val screenReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (intent.action == Intent.ACTION_SCREEN_OFF) flushRequested = true
        }
    }

    override fun onCreate() {
        super.onCreate()
        createChannel(this)
        instance = this
        val filter = IntentFilter(Intent.ACTION_SCREEN_OFF)
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(screenReceiver, filter, RECEIVER_NOT_EXPORTED)
        else registerReceiver(screenReceiver, filter)
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent == null) {
            val route = checkpoint.read()
            if (route == null) {
                stopSelfResult(startId)
                return START_NOT_STICKY
            }
            scanSource = route.source
            scanSession = route.session
            active = true
            activeSource = scanSource
            activeSession = scanSession
            latest = null
            pending = null
            outcome = null
            startForeground(NOTIFICATION_ID, makeNotification("Memulihkan checkpoint…", true),
                ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
            foreground = true
            Log.i(TAG, "service_recreated")
            startWorker(scanSource, scanSession, resume = true, recovering = route)
            return START_STICKY
        }
        val running = worker?.isAlive == true
        if (running && (intent?.action == ACTION_START || intent?.action == ACTION_RESUME ||
                intent?.getStringExtra(EXTRA_SOURCE) != scanSource ||
                intent.getStringExtra(EXTRA_SESSION)?.let { it != scanSession } == true)) {
            return START_STICKY
        }
        when (intent?.action) {
            ACTION_START, ACTION_RESUME -> startFromIntent(intent, startId)
            ACTION_PAUSE -> {
                if (!running) {
                    stopSelfResult(startId)
                    return START_NOT_STICKY
                }
                if (!cancelAtBoundary) {
                    checkpoint.control("pause")
                    pending = "pause"
                    pauseAtBoundary = true
                    showProgress("Menjeda dan menyimpan progres…", force = true)
                }
            }
            ACTION_CANCEL -> {
                val source = intent.getStringExtra(EXTRA_SOURCE) ?: scanSource
                val session = intent.getStringExtra(EXTRA_SESSION) ?: scanSession
                scanSource = source
                scanSession = session
                pending = "cancel"
                cancelAtBoundary = true
                if (running) checkpoint.control("cancel")
                if (worker?.isAlive == true) {
                    showProgress("Membatalkan pemindaian…", force = true)
                } else if (!session.isNullOrBlank()) {
                    latest = null
                    outcome = null
                    activeSource = source
                    activeSession = session
                    active = true
                    if (!foreground) {
                        startForeground(
                            NOTIFICATION_ID,
                            makeNotification("Membatalkan pemindaian…", ongoing = true),
                            ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC,
                        )
                        foreground = true
                    }
                    startWorker(source, session, resume = false)
                    coordinator.onScanControl?.invoke(source)
                } else {
                    stopSelfResult(startId)
                }
            }
            else -> stopSelfResult(startId)
        }
        return if (foreground) START_STICKY else START_NOT_STICKY
    }

    private fun startFromIntent(intent: Intent, startId: Int) {
        if (!canStartBackground(this)) {
            stopSelfResult(startId)
            return
        }
        val source = intent.getStringExtra(EXTRA_SOURCE) ?: SOURCE_MEDIA
        val session = intent.getStringExtra(EXTRA_SESSION)
        if ((source != SOURCE_MEDIA && source != SOURCE_DOCUMENTS) ||
            (source == SOURCE_DOCUMENTS && session.isNullOrBlank())) {
            stopSelfResult(startId)
            return
        }
        scanSource = source
        scanSession = session
        active = true
        activeSource = source
        activeSession = session
        if (!foreground) {
            startForeground(
                NOTIFICATION_ID,
                makeNotification("Menyiapkan pemindaian", ongoing = true),
                ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC,
            )
            foreground = true
        }
        latest = null
        outcome = null
        pending = null
        pauseAtBoundary = false
        cancelAtBoundary = false
        timedOut = false
        checkpoint.start(source, session)
        startWorker(
            source,
            session,
            intent.action == ACTION_RESUME || session != null,
        )
        if (intent.action == ACTION_RESUME) coordinator.onScanControl?.invoke(source)
    }

    private fun startWorker(
        source: String, session: String?, resume: Boolean,
        recovering: ScanServiceCheckpoint.Route? = null,
    ) {
        synchronized(workerLock) {
            if (worker?.isAlive == true) return
            val thread = Thread({ runScan(source, session, resume, recovering) }, "lega-local-scan")
            worker = thread
            thread.start()
        }
    }

    private fun runScan(
        source: String, initialSession: String?, resume: Boolean,
        recovering: ScanServiceCheckpoint.Route?,
    ) {
        var session = initialSession
        var progress = emptyMap<String, Any>()
        var firstProgress = true
        coordinator.backgroundScanStarted()
        try {
            if (recovering != null) {
                val saved = if (source == SOURCE_MEDIA) coordinator.mediaProgress()
                    else coordinator.documentProgress()
                val savedId = saved?.get("session") as? String
                val action = ScanRecoveryPolicy.decide(
                    savedId, session, saved?.get("state") as? String, recovering.control,
                    ScanPauseReason.batteryCritical(this), canStartBackground(this),
                )
                if (action == ScanRecoveryAction.UNAVAILABLE || saved == null || savedId == null) {
                    outcome = "interrupted"
                    finishNotification("Checkpoint tidak tersedia; buka Lega", emptyMap(), true)
                    return
                }
                session = savedId
                scanSession = savedId
                activeSession = savedId
                checkpoint.session(savedId)
                when (action) {
                    ScanRecoveryAction.FINISHED -> {
                        outcome = saved["state"] as String
                        finishNotification("Pemindaian telah berakhir.", saved, false)
                        return
                    }
                    ScanRecoveryAction.CANCEL -> {
                        cancelAtCheckpoint(source, savedId)
                        return
                    }
                    ScanRecoveryAction.SETTLE_PAUSE -> {
                        pauseAtCheckpoint(source, savedId, false)
                        return
                    }
                    ScanRecoveryAction.KEEP_PAUSED -> {
                        outcome = "paused"
                        finishNotification("Pemindaian dijeda. Progres tersimpan.", saved, true)
                        return
                    }
                    ScanRecoveryAction.LOW_BATTERY -> {
                        ScanPauseReason.lowBattery(this, savedId)
                        pauseAtCheckpoint(source, savedId, false, lowBattery = true)
                        return
                    }
                    ScanRecoveryAction.NO_NOTIFICATIONS -> {
                        pauseAtCheckpoint(source, savedId, false)
                        return
                    }
                    ScanRecoveryAction.RESUME -> Unit
                    ScanRecoveryAction.UNAVAILABLE -> return
                }
                Log.i(TAG, "resuming_checkpoint")
            }
            if (cancelAtBoundary && session != null) {
                cancelAtCheckpoint(source, session)
                return
            }
            acquireWakeLock()
            progress = when (source) {
                SOURCE_MEDIA -> coordinator.mediaBatch(session, resume)
                else -> {
                    val documentSession = requireNotNull(session)
                    if (resume) coordinator.resumeDocuments(documentSession)
                    coordinator.documentBatch(documentSession)
                        ?: throw IllegalStateException("scan_unavailable")
                }
            }
            session = progress["session"] as? String ?: session
            session?.let { checkpoint.session(it) }
            scanSession = session
            activeSession = session
            while (true) {
                if (flushRequested) {
                    flushRequested = false
                    coordinator.flushCheckpoint(source)
                    Log.i(TAG, "checkpoint_flushed")
                }
                lastProgress = progress.filterKeys { it in PROGRESS_FIELDS }
                latest = lastProgress
                if (!pauseAtBoundary && !cancelAtBoundary) showProgress(lastProgress, force = firstProgress)
                firstProgress = false
                if (source == SOURCE_DOCUMENTS && progress["state"] == "complete") {
                    outcome = "complete"
                    finishNotification("Pemindaian selesai", lastProgress, keepNotification = false)
                    return
                }
                if (cancelAtBoundary) {
                    cancelAtCheckpoint(source, requireNotNull(session))
                    return
                }
                if (timedOut || pauseAtBoundary || !canStartBackground(this)) {
                    pauseAtCheckpoint(source, requireNotNull(session), timedOut)
                    return
                }
                if (ScanPauseReason.batteryCritical(this)) {
                    ScanPauseReason.lowBattery(this, requireNotNull(session))
                    pauseAtCheckpoint(source, requireNotNull(session), false, lowBattery = true)
                    return
                }
                if (progress["ready"] == true || progress["state"] == "complete") {
                    val id = requireNotNull(session)
                    coordinator.publishMedia(id)
                    outcome = "complete"
                    val count = runCatching { coordinator.media.candidateCount(id) }.getOrNull()
                    val title = count?.let { "Selesai · $it media untuk ditinjau" } ?: "Pemindaian selesai"
                    finishNotification(title, lastProgress, keepNotification = false)
                    return
                }
                renewWakeLock()
                progress = when (source) {
                    SOURCE_MEDIA -> coordinator.mediaBatch(requireNotNull(session), false)
                    else -> coordinator.documentBatch(requireNotNull(session))
                        ?: throw IllegalStateException("scan_unavailable")
                }
                session = progress["session"] as? String ?: session
                if (scanSession != session) checkpoint.session(session)
                scanSession = session
                activeSession = session
            }
        } catch (_: InterruptedException) {
            if (timedOut && session != null) {
                runCatching { pauseAtCheckpoint(source, session, true) }
            } else if (!destroyed) {
                finishNotification("Pemindaian terhenti; buka Lega untuk melanjutkan", progress,
                    keepNotification = true)
            }
        } catch (_: Exception) {
            if (timedOut && session != null) {
                runCatching { pauseAtCheckpoint(source, session, true) }
            } else if (!destroyed) {
                finishNotification("Pemindaian terhenti; buka Lega untuk memeriksa akses", progress,
                    keepNotification = true)
            }
        } finally {
            if (outcome == null) outcome = "interrupted"
            if (source == SOURCE_MEDIA) coordinator.media.scanItem.clear() else coordinator.documents.scanItem.clear()
            releaseWakeLock()
            coordinator.backgroundScanStopped()
            if (timedOut || destroyed) stopSelf()
        }
    }

    private fun pauseAtCheckpoint(source: String, session: String, timeout: Boolean, lowBattery: Boolean = false) {
        if (source == SOURCE_MEDIA) {
            coordinator.requestMediaPause(session)
            coordinator.settleMediaRequest(session)
        } else {
            coordinator.pauseDocuments(session)
        }
        outcome = "paused"
        val text = if (lowBattery) {
            "Baterai rendah. Progres tersimpan."
        } else if (timeout) {
            "Batas layanan tercapai. Progres tersimpan."
        } else {
            "Pemindaian dijeda. Progres tersimpan."
        }
        finishNotification(text, lastProgress, keepNotification = true)
    }

    private fun cancelAtCheckpoint(source: String, session: String) {
        if (source == SOURCE_MEDIA) {
            coordinator.requestMediaCancel(session)
            coordinator.settleMediaRequest(session)
        } else {
            coordinator.cancelDocuments(session)
        }
        outcome = "cancelled"
        checkpoint.clear()
        notifications.cancel(NOTIFICATION_ID)
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    private fun showProgress(progress: Map<String, Any>, force: Boolean = false) {
        val now = SystemClock.elapsedRealtime()
        if (!force && now - lastNoticeAt < NOTIFICATION_THROTTLE_MS) return
        showProgress(ScanNotificationPolicy.progressText(scanSource,progress), force)
    }

    private fun showProgress(text: String, force: Boolean = false) {
        if (!foreground) return
        val now = SystemClock.elapsedRealtime()
        if (!force && now - lastNoticeAt < NOTIFICATION_THROTTLE_MS) return
        notifications.notify(NOTIFICATION_ID, makeNotification(text, ongoing = true))
        lastNoticeAt = now
    }

    private fun finishNotification(text: String, progress: Map<String, Any>, keepNotification: Boolean) {
        checkpoint.clear()
        val checked = (progress["processed"] as? Number)?.toLong()
        val skipped = (progress["skipped"] as? Number)?.toLong() ?: 0L
        val suffix = if (skipped > 0L) " · $skipped dilewati" else ""
        val detail = checked?.let { " · $it diperiksa$suffix" }.orEmpty()
        val notification = makeNotification(text + detail, ongoing = false,
            canResume = keepNotification && (scanSession != null || progress["session"] != null))
        notifications.notify(NOTIFICATION_ID, notification)
        if (foreground && !destroyed) stopForeground(STOP_FOREGROUND_DETACH)
        foreground = false
        if (!destroyed) stopSelf()
    }

    private fun makeNotification(text: String, ongoing: Boolean, canResume: Boolean = false): Notification {
        val builder = Notification.Builder(this, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_menu_search)
            .setContentTitle("Lega · pemindaian")
            .setContentText(text)
            .setCategory(Notification.CATEGORY_PROGRESS)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setOnlyAlertOnce(true)
            .setOngoing(ongoing)
            .setAutoCancel(false)
            .setContentIntent(openScanIntent())
            .setPublicVersion(Notification.Builder(this, CHANNEL_ID)
                .setSmallIcon(android.R.drawable.ic_menu_search)
                .setContentTitle("Lega")
                .setContentText("Pemindaian lokal")
                .setVisibility(Notification.VISIBILITY_PUBLIC)
                .build())
        if (ongoing) {
            builder.addAction(action("Jeda", ACTION_PAUSE, REQUEST_PAUSE))
            builder.addAction(action("Batalkan", ACTION_CANCEL, REQUEST_CANCEL))
        } else if (canResume) {
            builder.addAction(action("Lanjutkan", ACTION_RESUME, REQUEST_RESUME))
            builder.addAction(action("Batalkan", ACTION_CANCEL, REQUEST_CANCEL))
        }
        return builder.build()
    }

    private fun action(label: String, action: String, requestCode: Int): Notification.Action {
        val icon = when (action) {
            ACTION_PAUSE -> android.R.drawable.ic_media_pause
            ACTION_RESUME -> android.R.drawable.ic_media_play
            else -> android.R.drawable.ic_menu_close_clear_cancel
        }
        return Notification.Action.Builder(
            Icon.createWithResource(this, icon), label, serviceIntent(action, requestCode),
        ).build()
    }

    private fun serviceIntent(action: String, requestCode: Int): PendingIntent {
        val intent = Intent(this, ScanForegroundService::class.java)
            .setAction(action)
            .putExtra(EXTRA_SOURCE, scanSource)
        scanSession?.let { intent.putExtra(EXTRA_SESSION, it) }
        return PendingIntent.getForegroundService(
            this,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun openScanIntent(): PendingIntent {
        val intent = Intent(this, MainActivity::class.java)
            .setAction(ACTION_OPEN_SCAN)
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            .putExtra(EXTRA_SOURCE, scanSource)
        scanSession?.let { intent.putExtra(EXTRA_SESSION, it) }
        return PendingIntent.getActivity(
            this,
            REQUEST_OPEN,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun acquireWakeLock() {
        val manager = getSystemService(PowerManager::class.java)
        wakeLock = manager.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "$packageName:local-scan")
            .apply {
                setReferenceCounted(false)
                acquire(WAKE_LOCK_TIMEOUT_MS)
            }
    }

    private fun renewWakeLock() {
        wakeLock?.let { lock ->
            if (lock.isHeld) lock.release()
            lock.acquire(WAKE_LOCK_TIMEOUT_MS)
        }
    }

    private fun releaseWakeLock() {
        wakeLock?.let { if (it.isHeld) it.release() }
        wakeLock = null
    }

    override fun onTimeout(startId: Int, fgsType: Int) {
        timedOut = true
        pauseAtBoundary = true
        showProgress("Batas layanan tercapai; menyimpan checkpoint…", force = true)
        // Stop within Android's timeout window. The current native batch is transactional,
        // so interruption can only leave the last committed checkpoint for the next resume.
        android.os.Handler(mainLooper).postDelayed({
            checkpoint.clear()
            stopForeground(STOP_FOREGROUND_REMOVE)
            foreground = false
            stopSelf(startId)
        }, TIMEOUT_STOP_DELAY_MS)
    }

    override fun onDestroy() {
        destroyed = true
        if (instance === this) instance = null
        unregisterReceiver(screenReceiver)
        active = false
        releaseWakeLock()
        if (worker?.isAlive != true) coordinator.backgroundScanStopped()
        super.onDestroy()
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        flushRequested = true
        super.onTaskRemoved(rootIntent)
    }

    companion object {
        private const val TAG = "LegaScan"
        @Volatile private var instance: ScanForegroundService? = null

        fun requestCheckpoint() {
            instance?.flushRequested = true
        }
        const val ACTION_START = "com.mycleaningmemories.action.START_SCAN"
        const val ACTION_PAUSE = "com.mycleaningmemories.action.PAUSE_SCAN"
        const val ACTION_RESUME = "com.mycleaningmemories.action.RESUME_SCAN"
        const val ACTION_CANCEL = "com.mycleaningmemories.action.CANCEL_SCAN"
        const val ACTION_OPEN_SCAN = "com.mycleaningmemories.action.OPEN_SCAN"
        const val EXTRA_SOURCE = "scanSource"
        const val EXTRA_SESSION = "scanSession"
        const val SOURCE_MEDIA = "media"
        const val SOURCE_DOCUMENTS = "documents"

        private const val CHANNEL_ID = "local_scan_progress"
        private const val CHANNEL_NAME = "Pemindaian lokal"
        private val PROGRESS_FIELDS = setOf(
            "session", "stage", "state", "ready", "processed", "reused", "restarted", "tree", "skipped",
            "hashChecked", "hashTotal", "hashFailed", "hashSkipped",
            "visualChecked", "visualTotal", "visualFailed", "visualSkipped", "visualPairs",
            "ocrChecked", "ocrTotal",
        )
        private const val NOTIFICATION_ID = 41721
        private const val NOTIFICATION_THROTTLE_MS = 900L
        private const val WAKE_LOCK_TIMEOUT_MS = 10L * 60L * 1000L
        private const val TIMEOUT_STOP_DELAY_MS = 2_000L
        private const val REQUEST_OPEN = 41721
        private const val REQUEST_PAUSE = 41722
        private const val REQUEST_RESUME = 41723
        private const val REQUEST_CANCEL = 41724

        @Volatile private var active = false
        @Volatile private var activeSource = SOURCE_MEDIA
        @Volatile private var activeSession: String? = null

        @Volatile private var latest: Map<String, Any>? = null
        @Volatile private var pending: String? = null
        @Volatile private var outcome: String? = null

        fun dismissCheckpoint(context: Context, source: String, session: String) {
            android.os.Handler(context.mainLooper).post {
                if (!active && activeSource == source && activeSession == session &&
                    (outcome == "paused" || outcome == "interrupted")) {
                    context.getSystemService(NotificationManager::class.java).cancel(NOTIFICATION_ID)
                }
            }
        }

        @JvmStatic
        fun currentStatus(): Map<String, Any?> = mapOf(
            "active" to active,
            "source" to activeSource,
            "session" to activeSession,
            "progress" to if (active) latest else null,
            "pending" to if (active) pending else null,
            "outcome" to outcome,
        )

        @JvmStatic
        fun canStartBackground(context: Context): Boolean {
            createChannel(context)
            val manager = context.getSystemService(NotificationManager::class.java)
            val permitted = Build.VERSION.SDK_INT < 33 || context.checkSelfPermission(
                Manifest.permission.POST_NOTIFICATIONS,
            ) == PackageManager.PERMISSION_GRANTED
            val channelEnabled = Build.VERSION.SDK_INT < 26 || manager.getNotificationChannel(
                CHANNEL_ID,
            )?.importance != NotificationManager.IMPORTANCE_NONE
            return ScanNotificationPolicy.mayStart(
                Build.VERSION.SDK_INT,
                permitted,
                manager.areNotificationsEnabled(),
                channelEnabled,
            )
        }

        @JvmStatic
        fun startFromUser(context: Context, source: String, session: String? = null) {
            require(source == SOURCE_MEDIA || source == SOURCE_DOCUMENTS)
            require(source != SOURCE_DOCUMENTS || !session.isNullOrBlank())
            check(!active && canStartBackground(context))
            latest = null
            pending = null
            outcome = null
            active = true
            activeSource = source
            activeSession = session
            val intent = Intent(context, ScanForegroundService::class.java)
                .setAction(ACTION_START)
                .putExtra(EXTRA_SOURCE, source)
            session?.let { intent.putExtra(EXTRA_SESSION, it) }
            try {
                context.startForegroundService(intent)
            } catch (error: Exception) {
                active = false
                activeSession = null
                throw error
            }
        }

        @JvmStatic
        fun controlFromUser(context: Context, action: String, source: String, session: String): Boolean {
            val command = ScanNotificationPolicy.control(action) ?: return false
            if (!active || activeSource != source || activeSession != session || session.isBlank() ||
                pending != null || outcome != null) return false
            val intent = Intent(context, ScanForegroundService::class.java)
                .setAction(command)
                .putExtra(EXTRA_SOURCE, source)
                .putExtra(EXTRA_SESSION, session)
            context.startService(intent)
            return true
        }

        private fun createChannel(context: Context) {
            if (Build.VERSION.SDK_INT < 26) return
            val manager = context.getSystemService(NotificationManager::class.java)
            manager.createNotificationChannel(NotificationChannel(
                CHANNEL_ID,
                CHANNEL_NAME,
                NotificationManager.IMPORTANCE_LOW,
            ).apply {
                description = "Tahap dan progres pemindaian berkas lokal"
                setShowBadge(false)
            })
        }
    }
}

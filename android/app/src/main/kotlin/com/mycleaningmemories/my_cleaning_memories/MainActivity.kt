package com.mycleaningmemories.my_cleaning_memories

import android.app.PendingIntent
import android.content.Intent
import java.util.concurrent.CompletableFuture
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.StatFs
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val inventory by lazy { MediaInventory(applicationContext) }

    private val documents by lazy { LocalDocuments(applicationContext) }
    private var picker: CompletableFuture<Intent?>? = null
    private var pickerResult: Intent? = null
    private var pickerReturned = false

    private fun pickDocument(tree: Boolean): Intent? {
        val reply = CompletableFuture<Intent?>()
        runOnUiThread {
            if (!resumed || isFinishing || isDestroyed || picker != null ||
                trashReply != null || pendingMediaPermissionResult != null) {
                reply.completeExceptionally(IllegalStateException())
            } else {
                picker = reply
                val intent = Intent(if (tree) Intent.ACTION_OPEN_DOCUMENT_TREE else Intent.ACTION_OPEN_DOCUMENT)
                if (!tree) {
                    intent.addCategory(Intent.CATEGORY_OPENABLE)
                    intent.type = "*/*"
                }
                intent.putExtra(Intent.EXTRA_LOCAL_ONLY,true)
                intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
                try {
                    startActivityForResult(intent,DOCUMENT_REQUEST)
                } catch (e: Exception) {
                    picker = null
                    reply.completeExceptionally(e)
                }
            }
        }
        return reply.get()
    }

    private fun deliverPicker() {
        if (!resumed || !pickerReturned) return
        picker?.complete(pickerResult)
        picker = null
        pickerResult = null
        pickerReturned = false
    }

    private var trashReply: CompletableFuture<TrashAnswer>? = null
    private var trashAnswer: TrashAnswer? = null
    private var resumed = false

    // Only the serial inventory worker waits. Android lifecycle callbacks run on the main thread.
    private fun showTrash(request: PendingIntent, valid: () -> Boolean): TrashAnswer {
        val reply = CompletableFuture<TrashAnswer>()
        runOnUiThread {
            if (!resumed || isFinishing || isDestroyed || trashReply != null || picker != null || !valid()) {
                reply.complete(TrashAnswer.NOT_LAUNCHED)
            } else {
                trashReply = reply
                try {
                    startIntentSenderForResult(request.intentSender,TRASH_REQUEST,null,0,0,0)
                } catch (_: Exception) {
                    trashReply = null
                    reply.complete(TrashAnswer.NOT_LAUNCHED)
                }
            }
        }
        return reply.get()
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == DOCUMENT_REQUEST) {
            if (picker == null) return
            pickerResult = if (resultCode == RESULT_OK) data else null
            pickerReturned = true
            deliverPicker()
            return
        }
        if (requestCode != TRASH_REQUEST) {
            super.onActivityResult(requestCode,resultCode,data)
            return
        }
        if (trashReply == null) return
        trashAnswer = when (resultCode) {
            RESULT_OK -> TrashAnswer.APPROVED
            RESULT_CANCELED -> TrashAnswer.CANCELLED
            else -> TrashAnswer.LOST
        }
        deliverTrashAnswer()
    }

    private fun deliverTrashAnswer() {
        val answer = trashAnswer ?: return
        if (!resumed) return
        val reply = trashReply
        trashAnswer = null
        trashReply = null
        reply?.complete(answer)
    }

    override fun onPostResume() {
        super.onPostResume()
        resumed = true
        documents.foreground = true
        deliverPicker()
        deliverTrashAnswer()
    }

    override fun onPause() {
        resumed = false
        documents.foreground = false
        super.onPause()
    }

    override fun onDestroy() {
        picker?.complete(null)
        picker = null
        documents.close()
        trashReply?.complete(trashAnswer ?: TrashAnswer.LOST)
        trashReply = null
        super.onDestroy()
    }

    override fun onStop() {
        inventory.invalidateAccess()
        super.onStop()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        documents.register(flutterEngine.dartExecutor.binaryMessenger,::pickDocument)
        inventory.register(flutterEngine.dartExecutor.binaryMessenger,::showTrash)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            STORAGE_CHANNEL,
        ).setMethodCallHandler { call, result ->
            if (call.method != GET_STORAGE_STATS_METHOD) {
                result.notImplemented()
                return@setMethodCallHandler
            }

            try {
                result.success(readStorageStats())
            } catch (_: Exception) {
                result.error(
                    STORAGE_UNAVAILABLE_CODE,
                    "Penyimpanan perangkat belum dapat dibaca.",
                    null,
                )
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            APP_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                HAS_COMPLETED_INTRODUCTION_METHOD -> result.success(
                    getSharedPreferences(PREFERENCES_NAME, MODE_PRIVATE)
                        .getBoolean(INTRODUCTION_COMPLETE_KEY, false),
                )

                COMPLETE_INTRODUCTION_METHOD -> {
                    getSharedPreferences(PREFERENCES_NAME, MODE_PRIVATE)
                        .edit()
                        .putBoolean(INTRODUCTION_COMPLETE_KEY, true)
                        .apply()
                    result.success(null)
                }

                // Keep cancellation independent of the serial queue reading media streams.
                "closeReview" -> {
                    inventory.closeReview(call.argument<String>("revision"))
                    result.success(null)
                }
                GET_MEDIA_ACCESS_METHOD -> result.success(readMediaAccess())
                REQUEST_MEDIA_ACCESS_METHOD -> requestMediaAccess(result)
                OPEN_APP_SETTINGS_METHOD -> result.success(openAppSettings())
                OPEN_CACHE_SETTINGS_METHOD -> result.success(openCacheSettings())
                else -> result.notImplemented()
            }
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != MEDIA_PERMISSION_REQUEST_CODE) return

        val result = pendingMediaPermissionResult ?: return
        pendingMediaPermissionResult = null
        val access = readMediaAccess()
        if (access == ACCESS_DENIED) {
            getSharedPreferences(PREFERENCES_NAME, MODE_PRIVATE)
                .edit()
                .putBoolean(MEDIA_PERMISSION_DENIED_KEY, true)
                .apply()
        }
        result.success(access)
    }

    private var pendingMediaPermissionResult: MethodChannel.Result? = null

    private fun requestMediaAccess(result: MethodChannel.Result) {
        if (pendingMediaPermissionResult != null) {
            result.error("permission_request_active", "Permintaan izin masih berlangsung.", null)
            return
        }
        val access = readMediaAccess()
        if (access != ACCESS_DENIED) {
            result.success(access)
            return
        }

        val preferences = getSharedPreferences(PREFERENCES_NAME, MODE_PRIVATE)
        val deniedBefore = preferences.getBoolean(MEDIA_PERMISSION_DENIED_KEY, false)
        val shouldShowRationale = mediaPermissionsForDevice().any {
            shouldShowRequestPermissionRationale(it)
        }
        if (MediaPermissionPolicy.shouldOpenSettings(access, deniedBefore, shouldShowRationale)) {
            if (openAppSettings()) {
                result.success(ACCESS_DENIED)
                return
            }
        }

        inventory.invalidateAccess()
        pendingMediaPermissionResult = result
        try {
            requestPermissions(mediaPermissionsForDevice(), MEDIA_PERMISSION_REQUEST_CODE)
        } catch (_: Exception) {
            pendingMediaPermissionResult = null
            result.error(
                "permission_unavailable",
                "Permintaan izin media belum dapat dibuka.",
                null,
            )
        }
    }

    private fun mediaPermissionsForDevice(): Array<String> = when {
        Build.VERSION.SDK_INT >= 34 -> arrayOf(
            android.Manifest.permission.READ_MEDIA_IMAGES,
            android.Manifest.permission.READ_MEDIA_VIDEO,
            android.Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED,
        )

        Build.VERSION.SDK_INT >= 33 -> arrayOf(
            android.Manifest.permission.READ_MEDIA_IMAGES,
            android.Manifest.permission.READ_MEDIA_VIDEO,
        )

        else -> arrayOf(android.Manifest.permission.READ_EXTERNAL_STORAGE)
    }

    private fun readMediaAccess(): String = MediaScope.read(this).access

    private fun openAppSettings(): Boolean = try {
        startActivity(
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                data = Uri.fromParts("package", packageName, null)
            },
        )
        true
    } catch (_: Exception) {
        false
    }

    private fun openCacheSettings(): Boolean {
        val intents = listOf(
            Intent(Settings.ACTION_APPLICATION_SETTINGS),
            Intent(Settings.ACTION_SETTINGS),
        )
        for (intent in intents) {
            try {
                startActivity(intent)
                return true
            } catch (_: Exception) {
                // Try the general Settings screen when the app list is unavailable.
            }
        }
        return false
    }

    private fun readStorageStats(): Map<String, Any> {
        val volume = Environment.getExternalStorageDirectory().canonicalFile
        val volumeState = Environment.getExternalStorageState(volume)
        check(
            volumeState == Environment.MEDIA_MOUNTED ||
                volumeState == Environment.MEDIA_MOUNTED_READ_ONLY
        )

        val fileSystem = StatFs(volume.absolutePath)
        val totalBytes = fileSystem.totalBytes
        val freeBytes = fileSystem.freeBytes
        val availableBytes = fileSystem.availableBytes
        check(
            totalBytes > 0L &&
                freeBytes >= 0L &&
                availableBytes >= 0L &&
                freeBytes <= totalBytes &&
                availableBytes <= freeBytes
        )

        return mapOf(
            "volumePath" to volume.absolutePath,
            "totalBytes" to totalBytes,
            "freeBytes" to freeBytes,
            "availableBytes" to availableBytes,
            "measuredAtEpochMillis" to System.currentTimeMillis(),
        )
    }

    private companion object {
        const val STORAGE_CHANNEL = "com.mycleaningmemories/storage"
        const val APP_CHANNEL = "com.mycleaningmemories/app"
        const val GET_STORAGE_STATS_METHOD = "getStorageStats"
        const val STORAGE_UNAVAILABLE_CODE = "storage_unavailable"
        const val HAS_COMPLETED_INTRODUCTION_METHOD = "hasCompletedIntroduction"
        const val COMPLETE_INTRODUCTION_METHOD = "completeIntroduction"
        const val GET_MEDIA_ACCESS_METHOD = "getMediaAccess"
        const val REQUEST_MEDIA_ACCESS_METHOD = "requestMediaAccess"
        const val OPEN_APP_SETTINGS_METHOD = "openAppSettings"
        const val OPEN_CACHE_SETTINGS_METHOD = "openCacheSettings"
        const val DOCUMENT_REQUEST = 4104
        const val TRASH_REQUEST = 4103
        const val MEDIA_PERMISSION_REQUEST_CODE = 4102
        const val PREFERENCES_NAME = "local_preferences"
        const val INTRODUCTION_COMPLETE_KEY = "introduction_complete"
        const val ACCESS_DENIED = "denied"
        const val MEDIA_PERMISSION_DENIED_KEY = "media_permission_denied_once"
    }
}

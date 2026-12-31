package com.mycleaningmemories.my_cleaning_memories

import android.app.Activity
import android.app.AppOpsManager
import android.app.usage.StorageStatsManager
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.os.Process
import android.os.storage.StorageManager
import android.provider.Settings
import android.util.LruCache
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

class CacheAppsChannel(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "com.mycleaningmemories/cache_apps")
    private val main = Handler(Looper.getMainLooper())
    private val preferences = activity.getSharedPreferences("cache_queue", Activity.MODE_PRIVATE)

    init {
        channel.setMethodCallHandler(::handle)
    }

    fun close() {
        channel.setMethodCallHandler(null)
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "hasUsageAccess" -> result.success(hasUsageAccess())
            "openUsageSettings" -> result.success(open(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS)))
            "openAppDetails" -> {
                val name = call.argument<String>("packageName")
                if (name.isNullOrBlank() || !PACKAGE_NAME.matches(name)) {
                    result.success(false)
                } else {
                    val installed = try {
                        activity.packageManager.getApplicationInfo(name, 0)
                        true
                    } catch (_: PackageManager.NameNotFoundException) {
                        false
                    }
                    result.success(installed && open(Intent(
                        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.fromParts("package", name, null),
                    )))
                }
            }
            "readQueue" -> result.success(preferences.getString("state", null))
            "saveQueue" -> {
                val state = call.arguments as? String
                if (state == null || state.length > 500_000) {
                    result.error("invalid_state", null, null)
                } else {
                    worker.execute {
                        val saved = preferences.edit().putString("state", state).commit()
                        main.post { result.success(saved) }
                    }
                }
            }
            "listApps" -> worker.execute {
                try {
                    if (!hasUsageAccess()) {
                        main.post { result.error("usage_required", null, null) }
                    } else {
                        val apps = readApps()
                        main.post {
                            if (hasUsageAccess()) result.success(apps)
                            else result.error("usage_required", null, null)
                        }
                    }
                } catch (_: Exception) {
                    main.post { result.error("cache_unavailable", null, null) }
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun hasUsageAccess(): Boolean {
        val ops = activity.getSystemService(AppOpsManager::class.java)
        val mode = ops.unsafeCheckOpNoThrow(
            AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), activity.packageName,
        )
        return mode == AppOpsManager.MODE_ALLOWED ||
            (mode == AppOpsManager.MODE_DEFAULT &&
                activity.checkSelfPermission(android.Manifest.permission.PACKAGE_USAGE_STATS) ==
                PackageManager.PERMISSION_GRANTED)
    }

    private fun open(intent: Intent): Boolean = try {
        activity.startActivity(intent)
        true
    } catch (_: Exception) {
        false
    }

    private fun readApps(): List<Map<String, Any?>> {
        val pm = activity.packageManager
        val stats = activity.getSystemService(StorageStatsManager::class.java)
        return pm.getInstalledApplications(0).map { app ->
            val bytes = try {
                stats.queryStatsForPackage(
                    app.storageUuid ?: StorageManager.UUID_DEFAULT,
                    app.packageName,
                    Process.myUserHandle(),
                ).cacheBytes
            } catch (_: Exception) {
                null
            }
            val revision = try {
                pm.getPackageInfo(app.packageName, 0).lastUpdateTime
            } catch (_: PackageManager.NameNotFoundException) {
                0L
            }
            val label = try {
                pm.getApplicationLabel(app).toString()
            } catch (_: Exception) {
                app.packageName
            }
            mapOf(
                "packageName" to app.packageName,
                "appName" to label,
                "cacheBytes" to bytes,
                "iconRevision" to revision,
                "icon" to iconBytes(app, revision),
            )
        }
    }

    private fun iconBytes(app: ApplicationInfo, revision: Long): ByteArray? {
        val key = "${app.packageName}:$revision"
        synchronized(icons) { icons.get(key)?.let { return it } }
        return try {
            val drawable = activity.packageManager.getApplicationIcon(app)
            val bitmap = Bitmap.createBitmap(72, 72, Bitmap.Config.ARGB_8888)
            drawable.setBounds(0, 0, 72, 72)
            drawable.draw(Canvas(bitmap))
            val data = ByteArrayOutputStream().use { output ->
                check(bitmap.compress(Bitmap.CompressFormat.PNG, 100, output))
                output.toByteArray()
            }
            bitmap.recycle()
            synchronized(icons) { icons.put(key, data) }
            data
        } catch (_: Exception) {
            null
        }
    }

    companion object {
        private val worker = Executors.newSingleThreadExecutor()
        private val icons = object : LruCache<String, ByteArray>(8 * 1024 * 1024) {
            override fun sizeOf(key: String, value: ByteArray) = value.size
        }
        private val PACKAGE_NAME = Regex("[A-Za-z0-9_]+(?:\\.[A-Za-z0-9_]+)*")
    }
}

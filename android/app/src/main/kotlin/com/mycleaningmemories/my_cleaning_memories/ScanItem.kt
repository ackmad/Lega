package com.mycleaningmemories.my_cleaning_memories

import android.content.Context

/** Item sementara untuk layar aplikasi. Tidak masuk checkpoint atau notifikasi. */
internal class ScanItem(context: Context) {
    private val preferences = context.getSharedPreferences("protection_display", Context.MODE_PRIVATE)
    private data class Item(val session: String, val stage: String, val name: String?)
    @Volatile private var latest: Item? = null

    val masked get() = preferences.getBoolean("mask", false)

    fun update(session: String, stage: String, name: String?) {
        latest = Item(session, stage, name)
    }

    fun clear() { latest = null }

    fun fields(session: String?, stage: String?): Map<String, Any> {
        if (masked) return mapOf("mask" to true)
        val item = latest
        if (item == null || item.session != session || item.stage != stage) return emptyMap()
        val name = item.name?.substringAfterLast('/')?.substringAfterLast('\\')?.takeIf { it.isNotBlank() } ?: return emptyMap()
        return mapOf("mask" to false, "item" to DocumentPolicy.label(name.take(120)))
    }
}

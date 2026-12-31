package com.mycleaningmemories.my_cleaning_memories

import android.content.Context

/** Routes a sticky service restart to the SQLite session. Progress lives in SQLite. */
internal class ScanServiceCheckpoint(context: Context) {
    private val prefs = context.getSharedPreferences("scan_service_recovery", Context.MODE_PRIVATE)

    data class Route(val source: String, val session: String?, val control: String?)

    fun read(): Route? {
        val source = prefs.getString("source", null) ?: return null
        if (source != ScanForegroundService.SOURCE_MEDIA &&
            source != ScanForegroundService.SOURCE_DOCUMENTS) return null
        return Route(source, prefs.getString("session", null), prefs.getString("control", null))
    }

    fun start(source: String, session: String?) {
        check(prefs.edit().clear().putString("source", source).putString("session", session).commit())
    }

    fun session(id: String) {
        check(prefs.edit().putString("session", id).commit())
    }

    fun control(action: String) {
        check(prefs.edit().putString("control", action).commit())
    }

    fun clear() {
        prefs.edit().clear().commit()
    }
}

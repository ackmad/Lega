package com.mycleaningmemories.my_cleaning_memories

import android.content.Context
import android.os.BatteryManager

internal object ScanPauseReason {
    private const val LOW_BATTERY = "low_battery"

    fun critical(percent: Int, charging: Boolean) = percent in 0..5 && !charging

    fun batteryCritical(context: Context): Boolean {
        val battery = context.getSystemService(BatteryManager::class.java) ?: return false
        return critical(battery.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY), battery.isCharging)
    }

    private fun preferences(context: Context) =
        context.getSharedPreferences("scan_pause_reason", Context.MODE_PRIVATE)

    fun lowBattery(context: Context, session: String) {
        check(preferences(context).edit().putString("session", session).putString("reason", LOW_BATTERY).commit())
    }

    fun read(context: Context, session: String): String? {
        val prefs = preferences(context)
        return if (prefs.getString("session", null) == session) prefs.getString("reason", null) else null
    }

    fun clear(context: Context, session: String) {
        val prefs = preferences(context)
        if (prefs.getString("session", null) == session) prefs.edit().clear().commit()
    }
}

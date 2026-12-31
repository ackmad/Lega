package com.mycleaningmemories.my_cleaning_memories

/** Decides whether a sticky restart may use the existing SQLite session. */
internal enum class ScanRecoveryAction {
    UNAVAILABLE, FINISHED, CANCEL, SETTLE_PAUSE, KEEP_PAUSED, LOW_BATTERY, NO_NOTIFICATIONS, RESUME
}

internal object ScanRecoveryPolicy {
    fun decide(
        savedSession: String?, expectedSession: String?, state: String?, control: String?,
        batteryCritical: Boolean, notificationsAvailable: Boolean,
    ): ScanRecoveryAction = when {
        savedSession.isNullOrBlank() || (expectedSession != null && expectedSession != savedSession) ->
            ScanRecoveryAction.UNAVAILABLE
        state == "complete" || state == "cancelled" -> ScanRecoveryAction.FINISHED
        control == "cancel" || state == "cancel_requested" -> ScanRecoveryAction.CANCEL
        state == "pause_requested" || (control == "pause" && state == "running") ->
            ScanRecoveryAction.SETTLE_PAUSE
        state == "paused" -> ScanRecoveryAction.KEEP_PAUSED
        state != "running" -> ScanRecoveryAction.UNAVAILABLE
        batteryCritical -> ScanRecoveryAction.LOW_BATTERY
        !notificationsAvailable -> ScanRecoveryAction.NO_NOTIFICATIONS
        else -> ScanRecoveryAction.RESUME
    }
}

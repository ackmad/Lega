package com.mycleaningmemories.my_cleaning_memories

internal object MediaPermissionPolicy {
    fun shouldOpenSettings(
        access: String,
        deniedBefore: Boolean,
        shouldShowRationale: Boolean,
    ): Boolean = access == "denied" && deniedBefore && !shouldShowRationale
}

package com.mycleaningmemories.my_cleaning_memories

internal object ScanNotificationPolicy {
    @JvmStatic
    fun mayStart(apiLevel: Int, permissionGranted: Boolean, notificationsEnabled: Boolean,
        channelEnabled: Boolean): Boolean = notificationsEnabled && channelEnabled &&
        (apiLevel < 33 || permissionGranted)

    @JvmStatic
    fun control(action: String): String? = when (action) {
        "pause" -> ScanForegroundService.ACTION_PAUSE
        "cancel" -> ScanForegroundService.ACTION_CANCEL
        else -> null
    }

    // Only allow known stages and measured numbers into notification text.
    @JvmStatic
    fun progressText(source: String, progress: Map<String, Any>): String {
        val key = progress["stage"] as? String
        val label = stage(source,key)
        fun count(field: String) = (progress[field] as? Number)?.toLong()?.takeIf { it >= 0 }
        val prefix = when (key) {
            "duplicates" -> "hash"
            "similar" -> "visual"
            "receipts" -> "ocr"
            else -> null
        }
        val checked = prefix?.let { count(it + "Checked") }
        val total = prefix?.let { count(it + "Total") }
        val skipped = count(if (prefix == null) "skipped" else prefix + "Skipped")
        val amount = when {
            checked != null && total != null && checked <= total -> "$checked dari $total diperiksa"
            else -> count("processed")?.let { "$it entri diperiksa" }
        }
        return listOfNotNull(label,amount,skipped?.let { "$it dilewati" }).joinToString(" · ")
    }

    @JvmStatic
    fun stage(source: String, stage: String?): String = when (source to stage) {
        "documents" to null -> "Folder dan dokumen lokal"
        "documents" to "documents" -> "Folder dan dokumen lokal"
        "media" to "image" -> "Foto"
        "media" to "video" -> "Video"
        "media" to "duplicates" -> "Pemeriksaan duplikat"
        "media" to "similar" -> "Foto mirip"
        "media" to "matching" -> "Pencocokan foto"
        "media" to "receipts" -> "OCR lokal"
        "media" to "verify" -> "Memastikan hasil"
        else -> "Menyiapkan pemindaian"
    }
}

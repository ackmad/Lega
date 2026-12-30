package com.mycleaningmemories.my_cleaning_memories

internal data class PhotoHints(
    val source: String,
    val sourceHint: String?,
    val shotHint: String?,
    val screenShape: Boolean,
    val stamp: Long?,
    val dateKind: String,
) {
    companion object {
        private val separators = Regex("[ _-]+")
        private val waName = Regex("""^(?:img[-_]\d{8}[-_]wa\d{3,}|whatsapp[ _-]+image)(?:[ ._()-]|$)""")
        private val capture = Regex("""^(?:screen[ _-]?(?:shots?|captures?)|tangkapan[ _-]+layar|cuplikan[ _-]+layar)(?:[ ._(-]|$)""")
        private val waFolders = setOf("whatsapp images", "whatsapp business images", "whatsapp",
            "whatsapp business", "com.whatsapp", "com.whatsapp.w4b")
        private val shotFolders = setOf("screenshot", "screenshots", "screen shots", "screen shot",
            "screen capture", "screen captures", "screencapture", "screencaptures",
            "tangkapan layar", "cuplikan layar")

        private fun reason(folder: Boolean, name: Boolean) = when {
            folder && name -> "both"
            folder -> "folder"
            name -> "name"
            else -> null
        }

        @JvmStatic
        fun classify(name: String?, folder: String?, mime: String?, width: Long?, height: Long?,
                     taken: Long?, modified: Long?): PhotoHints {
            val file = name.orEmpty().trim().lowercase()
            val parts = folder.orEmpty().lowercase().split('/').map { separators.replace(it.trim()," ") }
            val type = mime.orEmpty().lowercase()
            val image = type.isBlank() || type.startsWith("image/")
            val wa = if (image) reason(parts.any { it in waFolders },waName.containsMatchIn(file)) else null
            val shot = if (image) reason(parts.any { it in shotFolders },capture.containsMatchIn(file)) else null
            val source = when {
                wa != null -> "whatsapp"
                image && "camera" in parts -> "camera"
                else -> "unknown"
            }
            // Dimensions and PNG encoding can support a clue, never establish one.
            val screen = shot != null && type == "image/png" && width != null && height != null &&
                minOf(width,height) > 0 && maxOf(width,height).toDouble()/minOf(width,height) in 1.5..2.5
            val captured = taken?.takeIf { it in 1L..253402300799999L }
            val changed = modified?.takeIf { it in 1L..253402300799L }?.times(1000L)
            val kind = when {
                captured != null -> "taken"
                changed != null -> "modified"
                else -> "unknown"
            }
            return PhotoHints(source,if (source=="camera") "folder" else wa,shot,screen,captured ?: changed,kind)
        }
    }
}

package com.mycleaningmemories.my_cleaning_memories

import java.io.InputStream
import java.nio.ByteBuffer
import java.nio.CharBuffer

internal object DocumentPolicy {
    const val AUTHORITY = "com.android.externalstorage.documents"
    fun provider(authority: String?, packageName: String?, system: Boolean) =
        authority == AUTHORITY && packageName == "com.android.externalstorage" && system

    // "forget" releases access to the source. It has no single-file target.
    fun allowsRequest(method: String, args: Map<*,*>): Boolean = when (method) {
        "pick" -> args["tree"] is Boolean && args.keys.all { it == "session" || it == "tree" }
        "page" -> args.keys.all { it in pageFields }
        "scanStatus" -> args.isEmpty()
        "batch", "forget" -> args.keys == setOf("session")
        "pauseScan", "cancelScan" -> args.keys == setOf("session") && !(args["session"] as? String).isNullOrBlank()
        "preview" -> args.keys == setOf("session","documentKey") &&
            (args["documentKey"] is Int || args["documentKey"] is Long)
        else -> false
    }

    private val pageFields = setOf("session","kind","size","age","sort","offset","since")
    private val mediaMime = Regex("""(?:image|video)/[a-z0-9][a-z0-9.+_-]*""")

    fun canCleanMedia(video: Long?, name: String?, mime: String?): Boolean {
        val type = mime?.trim()?.lowercase() ?: return false
        if (!mediaMime.matches(type) || kind(name?.trimEnd(),null) != null) return false
        return when (video) {
            0L -> type.startsWith("image/")
            1L -> type.startsWith("video/")
            else -> false
        }
    }

    private val unsafe = Regex("""[\p{Cc}\p{Cf}\\:]""")
    fun allowed(id: String, directory: Boolean): Boolean {
        val path = id.substringAfter(':',"")
        if (id.length > 4096 || id.substringBefore(':').isBlank() || unsafe.containsMatchIn(path)) return false
        val parts = path.lowercase().split('/')
        if (parts.any { it.isBlank() || it == "." || it == ".." }) return false
        if (directory && parts.size == 1 && parts.first() in setOf("download","downloads","android")) return false
        return parts.first() != "android" || parts.getOrNull(1) !in setOf("data","obb","sandbox")
    }

    fun child(parent: String, id: String) = id.startsWith("$parent/") &&
        id.length > parent.length + 1 && id.indexOf('/',parent.length + 1) == -1

    private val extensions = mapOf(
        "pdf" to setOf("pdf"),
        "text" to setOf("txt"),
        "office" to setOf("doc","docx","xls","xlsx","ppt","pptx","odt","ods","odp","rtf","csv"),
        "archive" to setOf("zip","rar","7z","tar","gz","bz2","xz"),
        "apk" to setOf("apk"),
    )
    private val office = setOf("application/msword","application/vnd.ms-excel","application/vnd.ms-powerpoint",
        "application/rtf","text/rtf","text/csv","application/vnd.openxmlformats-officedocument.wordprocessingml.document",
        "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
        "application/vnd.openxmlformats-officedocument.presentationml.presentation",
        "application/vnd.oasis.opendocument.text","application/vnd.oasis.opendocument.spreadsheet",
        "application/vnd.oasis.opendocument.presentation")
    private val archives = setOf("application/zip","application/x-zip-compressed","application/x-rar-compressed",
        "application/vnd.rar","application/x-7z-compressed","application/x-tar","application/gzip",
        "application/x-gzip","application/x-bzip2","application/x-xz")

    fun kind(name: String?, mime: String?): String? {
        val ext = name?.substringAfterLast('.',"")?.lowercase().orEmpty()
        val hint = extensions.entries.firstOrNull { ext in it.value }?.key
        val type = when (mime?.substringBefore(';')?.trim()?.lowercase()) {
            null, "", "application/octet-stream" -> return hint
            "application/pdf" -> "pdf"
            "text/plain" -> "text"
            "application/vnd.android.package-archive" -> "apk"
            in office -> "office"
            in archives -> "archive"
            else -> return null
        }
        return type.takeIf { ext.isEmpty() || hint == type }
    }

    private val personal = Regex("""(?:^|[^\p{L}])(ktp|nik|kk|npwp|paspor|passport|ijazah|rapor|transkrip|skripsi|ujian|rekening|slip[ _-]?gaji|kartu[ _-]?keluarga)(?:[^\p{L}]|$)""",RegexOption.IGNORE_CASE)
    fun sensitive(name: String) = personal.containsMatchIn(name)
    fun label(value: String) = unsafe.replace(value,"�").take(4096)

    fun preview(input: InputStream): Pair<String,Boolean>? {
        val bytes = ByteArray(4097)
        var used = 0
        while (used < bytes.size) {
            val n = input.read(bytes,used,bytes.size-used)
            if (n <= 0) break
            used += n
        }
        val cut = used > 4096
        val text = CharBuffer.allocate(4096)
        val result = Charsets.UTF_8.newDecoder().decode(ByteBuffer.wrap(bytes,0,minOf(used,4096)),text,!cut)
        if (result.isError) return null
        text.flip()
        val value = text.toString().removePrefix("\uFEFF")
        if (value.any { it.isISOControl() && it !in "\r\n\t" }) return null
        return value to cut
    }
}

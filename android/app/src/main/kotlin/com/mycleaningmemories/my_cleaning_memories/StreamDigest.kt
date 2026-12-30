package com.mycleaningmemories.my_cleaning_memories

import java.io.IOException
import java.io.InputStream
import java.security.MessageDigest
import java.util.function.BooleanSupplier

internal object StreamDigest {
    @JvmStatic
    fun compute(input: InputStream, expected: Long, active: BooleanSupplier): String? = try {
        input.use {
            if (expected <= 0) return null
            val sha = MessageDigest.getInstance("SHA-256")
            val buffer = ByteArray(64 * 1024)
            var remaining = expected
            while (active.asBoolean) {
                val count = it.read(buffer)
                if (count == -1) break
                if (count <= 0 || count > remaining) return null
                sha.update(buffer, 0, count)
                remaining -= count
            }
            if (remaining != 0L || !active.asBoolean) return null
            val chars = "0123456789abcdef"
            buildString(64) {
                for (byte in sha.digest()) {
                    val value = byte.toInt() and 255
                    append(chars[value ushr 4])
                    append(chars[value and 15])
                }
            }
        }
    } catch (_: IOException) {
        null
    }
}

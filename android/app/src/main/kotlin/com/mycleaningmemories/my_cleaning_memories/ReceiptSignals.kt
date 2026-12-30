package com.mycleaningmemories.my_cleaning_memories

internal data class ReceiptFinding(val state: String, val reasons: Int)

internal object ReceiptSignals {
    // Bit order is part of the private index and Flutter contract. No matched values leave assess().
    private val signals = listOf(
        """\b(?:rp\.?|idr)\s*\d[\d.,]*""",
        """\b(?:berhasil|sukses|successful|success|completed|terkirim|selesai|lunas)\b""",
        """\b(?:(?:no\.?|nomor|id)\s*)?(?:ref(?:erensi|erence)?|transaksi|transaction)(?:\s*id)?\s*[:#.-]?\s*(?=[a-z0-9-]*\d)[a-z0-9-]{4,}\b""",
        """\b(?:[01]?\d|2[0-3]):[0-5]\d\b""",
        """\b(?:bca|bni|bri|brimo|mandiri|livin|bsi|jago|gopay|ovo|dana|shopeepay|qris|linkaja|cimb|bank)\b""",
        """\b(?:transfer|pembayaran|transaksi|payment|top\s?up|pengiriman dana)\b""",
    ).map { Regex(it,RegexOption.IGNORE_CASE) }

    fun assess(text: String): ReceiptFinding {
        var bits = 0
        for ((index,pattern) in signals.withIndex()) {
            if (pattern.containsMatchIn(text)) bits = bits or (1 shl index)
        }
        val amount = bits and 1 != 0
        val status = bits and 2 != 0
        val reference = bits and 4 != 0
        val transaction = bits and 32 != 0
        val state = when {
            (amount || reference) && (status || reference && amount) && bits.countOneBits() >= 3 -> "likely"
            amount || reference || transaction && (status || bits and 16 != 0) -> "uncertain"
            text.count { it.isLetterOrDigit() } < 6 -> "uncertain"
            else -> "clear"
        }
        return ReceiptFinding(state,bits)
    }
}

package com.mycleaningmemories.my_cleaning_memories

import android.content.Context
import android.graphics.ImageDecoder
import android.net.Uri
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import java.io.Closeable

// Only called on the serial inventory worker. Keep one bitmap alive at a time.
internal class ReceiptReader(private val context: Context) : Closeable {
    private val client = lazy { TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS) }

    fun read(uri: Uri, guard: () -> Unit): ReceiptFinding {
        var reduced = false
        fun recognize(limit: Int): ReceiptFinding {
            val source = ImageDecoder.createSource(context.contentResolver,uri)
            val bitmap = ImageDecoder.decodeBitmap(source) { decoder,info,_ ->
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                val width = info.size.width
                val height = info.size.height
                val edge = maxOf(width,height)
                reduced = edge > limit
                if (reduced) decoder.setTargetSize(
                    (width.toLong()*limit/edge).toInt().coerceAtLeast(1),
                    (height.toLong()*limit/edge).toInt().coerceAtLeast(1))
            }
            try {
                guard()
                val result = Tasks.await(client.value.process(InputImage.fromBitmap(bitmap,0)))
                return ReceiptSignals.assess(result.text)
            } finally {
                bitmap.recycle()
            }
        }

        val first = recognize(1152)
        if (!reduced || first.state == "likely" || first.state == "clear" && first.reasons == 0)
            return first
        guard()
        val second = recognize(1800)
        return if (first.state == "uncertain" && first.reasons != 0 && second.state == "clear")
            first else second
    }

    override fun close() {
        if (client.isInitialized()) client.value.close()
    }
}

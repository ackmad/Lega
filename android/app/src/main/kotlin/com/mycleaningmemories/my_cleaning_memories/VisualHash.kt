package com.mycleaningmemories.my_cleaning_memories

import kotlin.math.abs

internal data class VisualHash(val bits: Long, val sharpness: Int) {
    companion object {
        const val WIDTH = 72
        const val HEIGHT = 64

        @JvmStatic
        fun fromPixels(pixels: IntArray): VisualHash? {
            require(pixels.size == WIDTH * HEIGHT)
            val gray = IntArray(pixels.size)
            val cells = IntArray(9 * 8)
            for (i in pixels.indices) {
                val pixel = pixels[i]
                val y = (77 * ((pixel ushr 16) and 255) + 150 * ((pixel ushr 8) and 255) +
                    29 * (pixel and 255)) ushr 8
                gray[i] = y
                cells[(i / WIDTH / 8) * 9 + (i % WIDTH / 8)] += y
            }
            // Flat thumbnails otherwise create large groups of unrelated pictures.
            if (cells.max() - cells.min() < 10 * 64) return null
            var bits = 0L
            for (row in 0 until 8) for (x in 0 until 8) {
                val i = row * 9 + x
                if (cells[i] > cells[i + 1]) bits = bits or (1L shl (row * 8 + x))
            }
            var sharpness = 0
            for (y in 1 until HEIGHT - 1) for (x in 1 until WIDTH - 1) {
                val i = y * WIDTH + x
                sharpness += abs(4 * gray[i] - gray[i-1] - gray[i+1] - gray[i-WIDTH] - gray[i+WIDTH])
            }
            return VisualHash(bits, sharpness)
        }
    }
}

internal data class VisualMatch(val reference: Long, val distance: Int)

// Within ten bit changes, at least one of four 16-bit bands differs by at most two bits.
internal class VisualIndex(capacity: Int) {
    private val heads = IntArray(4 * 65536)
    private val next = IntArray(4 * capacity)
    private val hashes = LongArray(capacity)
    private val ids = LongArray(capacity)
    private var size = 0
    private val masks = buildList {
        add(0)
        for (i in 0..15) add(1 shl i)
        for (i in 0..15) for (j in 0 until i) add((1 shl i) or (1 shl j))
    }.toIntArray()

    private fun bucket(bits: Long, band: Int) =
        (band shl 16) or ((bits ushr (16 * band)).toInt() and 65535)

    // Only unmatched photos become references, so a match cannot extend a chain.
    fun matchOrAdd(id: Long, bits: Long): VisualMatch? {
        var best = 11
        var found = -1
        for (band in 0..3) {
            val key = bucket(bits,band)
            for (mask in masks) {
                var i = heads[key xor mask] - 1
                while (i >= 0) {
                    val distance = java.lang.Long.bitCount(bits xor hashes[i])
                    if (distance == 0) return VisualMatch(ids[i],0)
                    if (distance < best || (distance == best && i < found)) {
                        best = distance
                        found = i
                    }
                    i = next[4 * i + band] - 1
                }
            }
        }
        if (found >= 0) return VisualMatch(ids[found],best)
        ids[size] = id
        hashes[size] = bits
        for (band in 0..3) {
            val key = bucket(bits,band)
            next[4 * size + band] = heads[key]
            heads[key] = size + 1
        }
        size++
        return null
    }
}

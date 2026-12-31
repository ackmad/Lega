package com.mycleaningmemories.my_cleaning_memories

/** Fallback for legacy MediaStore rows without a usable generation. */
internal data class ScanPrefixIdentity(
    val name: String?, val folder: String?, val mime: String?,
    val size: Long?, val modified: Long?, val taken: Long?,
    val width: Long?, val height: Long?, val favorite: Long?,
) {
    fun matchesLegacy(other: ScanPrefixIdentity): Boolean =
        !name.isNullOrBlank() && size != null && modified != null && modified > 0 && this == other
}

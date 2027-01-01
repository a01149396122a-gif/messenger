package com.abdullah.messenger.stickers

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class StickerImportErrorTest {
    @Test
    fun securityBlockedShowsArabicRecoveryInsteadOfProviderInternals() {
        val detail = "Permission Denial: reading provider uri content://private/metadata/1"
        val error = StickerImportError.SecurityBlocked(detail)

        assertFalse(error.showTechnicalDetailsToUser)
        assertFalse(error.userMessageAr.contains(detail))
        assertTrue(error.userMessageAr.contains("مشاركة"))
        assertTrue(error.userMessageAr.contains(".wastickers"))
        assertFalse(error.validationErrorForSender.contains(detail))
        assertTrue(error.validationErrorForSender.contains(".wastickers"))
    }

    @Test
    fun otherImportErrorsKeepTechnicalDetailsAvailable() {
        val error = StickerImportError.IoFailure("disk unavailable")

        assertTrue(error.showTechnicalDetailsToUser)
        assertTrue(error.validationErrorForSender.contains("IO_ERROR"))
        assertTrue(error.validationErrorForSender.contains("disk unavailable"))
    }
}

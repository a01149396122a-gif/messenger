package com.abdullah.messenger.stickers

import android.content.Context
import android.content.pm.PackageManager
import android.database.Cursor
import android.net.Uri
import android.os.Build
import android.os.ParcelFileDescriptor
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.InputStream
import java.security.MessageDigest
import java.util.UUID
import java.util.zip.ZipInputStream

/// سبب رفض حزمة، ومعاه الرسالة العربية اللي المستخدم بيشوفها.
sealed class StickerImportError(val code: String, val userMessageAr: String, val techMessage: String) {
    /// Some failures include provider internals that should not be shown to users.
    open val showTechnicalDetailsToUser: Boolean get() = true

    /// Keep provider-specific permission details out of result intents as well.
    open val validationErrorForSender: String get() = "$code: $techMessage"

    class InvalidIntent(detail: String) : StickerImportError(
        "INVALID_INTENT",
        "بيانات حزمة الملصقات ناقصة أو مش سليمة.",
        detail,
    )
    class ProviderNotFound(authority: String) : StickerImportError(
        "PROVIDER_NOT_FOUND",
        "مش قادر أوصل لتطبيق الملصقات. اتأكد إنه لسه متثبت وجرّب تاني.",
        "Provider not visible or missing: $authority",
    )
    class SecurityBlocked(detail: String) : StickerImportError(
        "SECURITY_BLOCKED_BY_SOURCE",
        "المصدر مانع قراءة الحزمة من تطبيق تاني. جرّب مشاركة الملصقات من التطبيق نفسه، أو تصديرها كملف .wastickers ثم ابعته لرسايل.",
        detail,
    ) {
        override val showTechnicalDetailsToUser: Boolean get() = false
        override val validationErrorForSender: String get() = userMessageAr
    }
    class PackNotFound(packId: String) : StickerImportError(
        "PACK_NOT_FOUND",
        "الحزمة دي مش موجودة في التطبيق اللي بيبعت.",
        "Pack not found: $packId",
    )
    class EmptyPack(detail: String) : StickerImportError(
        "EMPTY_PACK",
        "الحزمة فاضية ومفيهاش أي ملصقات صالحة.",
        detail,
    )
    class InvalidFormat(detail: String) : StickerImportError(
        "INVALID_FORMAT",
        "صيغة الملصقات في الحزمة غير مدعومة.",
        detail,
    )
    class TooLarge(detail: String) : StickerImportError(
        "TOO_LARGE",
        "حجم أحد الملصقات أكبر من الحد المسموح.",
        detail,
    )
    class IoFailure(detail: String) : StickerImportError(
        "IO_ERROR",
        "حصل خطأ وأنا بحفظ الحزمة على الجهاز.",
        detail,
    )
}

/// الحزمة زي ما اتقرت من تطبيق الملصقات، قبل أي حفظ.
data class PackMetadataPreview(
    val packKey: String,
    val sourceAuthority: String,
    val externalPackId: String,
    val name: String,
    val publisher: String,
    val trayIconFileName: String,
    val imageDataVersion: String,
    val isAnimated: Boolean,
    val stickerEntries: List<Pair<String, List<String>>>,
    val alreadyInstalledVersion: String?,
    val trayIconPreviewBytes: ByteArray?,
) {
    val isSameVersion: Boolean
        get() = alreadyInstalledVersion != null && alreadyInstalledVersion == imageDataVersion

    val isUpdate: Boolean
        get() = alreadyInstalledVersion != null && alreadyInstalledVersion != imageDataVersion
}

sealed class FetchResult<out T> {
    data class Ok<T>(val value: T) : FetchResult<T>()
    data class Err(val error: StickerImportError) : FetchResult<Nothing>()
}

/// سحب الحزمة من تطبيق الملصقات المرسل، وفحصها، وحفظها محليًا.
///
/// البروتوكول (نفس اللي واتساب بيستقبل بيه): المرسل بيدي authority
/// الـContentProvider بتاعه ومعرّف الحزمة، وإحنا بنقرا:
///   content://<authority>/metadata/<id>
///   content://<authority>/stickers/<id>
///   content://<authority>/stickers_asset/<id>/<fileName>
///
/// كل الكتابة بتحصل في مجلد مؤقت جوه مساحة التطبيق، وبعد ما كل الملفات
/// تعدّي الفحص بينقل مكانه مرة واحدة (rename) — فلو أي خطوة فشلت مفيش
/// حزمة نص مكتوبة بتفضل على الجهاز.
class StickerPackImporter(private val appContext: Context) {
    private val resolver = appContext.contentResolver
    private val db = RasayelStickerDb.get(appContext)
    // mkdirs بترمي SecurityException لو مساحة التطبيق في حالة غريبة،
    // وكانت بترمي من الباني نفسه = قبل ما أي واجهة تظهر.
    private val stickersRoot = File(appContext.filesDir, "stickers").apply {
        runCatching { if (!exists()) mkdirs() }
    }

    /** المرحلة ١: قراءة الميتاداتا وقائمة الملفات وأيقونة الصينية للمعاينة. */
    fun fetchPreviewFromProvider(
        authority: String,
        externalPackId: String,
        fallbackPackName: String?,
    ): FetchResult<PackMetadataPreview> {
        val cleanAuthority = authority.trim()
        val cleanId = externalPackId.trim()
        if (cleanAuthority.isEmpty() || cleanId.isEmpty()) {
            return FetchResult.Err(StickerImportError.InvalidIntent("Blank authority or packId"))
        }

        val packKey = computePackKey(cleanAuthority, cleanId)
        val existing = db.findPackSummary(packKey)

        val metaRow = try {
            queryMetadataRow(cleanAuthority, cleanId)
        } catch (e: SecurityException) {
            return FetchResult.Err(
                StickerImportError.SecurityBlocked(
                    "metadata blocked: ${describeRefusal(cleanAuthority, "metadata", e)}",
                ),
            )
        } catch (e: IllegalArgumentException) {
            return FetchResult.Err(StickerImportError.ProviderNotFound(cleanAuthority))
        } catch (e: Throwable) {
            return FetchResult.Err(StickerImportError.IoFailure(e.message ?: e::class.java.simpleName))
        } ?: return FetchResult.Err(StickerImportError.PackNotFound(cleanId))

        val stickerEntries = try {
            queryStickerEntries(cleanAuthority, cleanId)
        } catch (e: SecurityException) {
            return FetchResult.Err(
                StickerImportError.SecurityBlocked(
                    "stickers blocked: ${describeRefusal(cleanAuthority, "stickers", e)}",
                ),
            )
        } catch (e: Throwable) {
            return FetchResult.Err(StickerImportError.IoFailure(e.message ?: e::class.java.simpleName))
        }

        if (stickerEntries.isEmpty()) {
            return FetchResult.Err(StickerImportError.EmptyPack("0 rows in /stickers/$cleanId"))
        }

        val limitedEntries = stickerEntries.take(MAX_STICKERS_PER_PACK)

        val trayBytes = if (metaRow.trayIconFile.isBlank()) null else runCatching {
            readBytesCapped(
                buildAssetUri(cleanAuthority, cleanId, metaRow.trayIconFile),
                MAX_TRAY_BYTES,
            )
        }.getOrNull()

        // تحقّق مبكر من قراءة **ملف ملصق حقيقي**، مش الميتاداتا بس.
        //
        // بعض المصادر (تليجرام) بتسمح بقراءة جدول الحزمة وترفض `openAssetFile`
        // على ملفات الملصقات نفسها. قبل كده كنا بنكمّل، نعرض الحزمة للمستخدم،
        // وبعدين نرمي «المصدر مانع قراءة الحزمة» وقت الحفظ — رسالة بتكذّب اللي
        // المستخدم شافه للتو، وبتوجّهه لحل (.wastickers) وهو أصلاً شاف الحزمة.
        // بنفشل هنا بدري، قبل أي عرض، فالرسالة تطابق اللي حصل فعلًا.
        val probeEntry = stickerEntries.firstOrNull()?.first
        if (probeEntry != null) {
            try {
                readBytesCapped(
                    buildAssetUri(cleanAuthority, cleanId, probeEntry),
                    if (metaRow.isAnimated) MAX_ANIM_STICKER_BYTES else MAX_STATIC_STICKER_BYTES,
                )
            } catch (e: SecurityException) {
                return FetchResult.Err(
                    StickerImportError.SecurityBlocked(
                        "asset probe blocked: " +
                            "${buildAssetUri(cleanAuthority, cleanId, probeEntry)} :: " +
                            describeRefusal(cleanAuthority, "stickers_asset", e),
                    ),
                )
            } catch (_: Throwable) {
                // فشل قراءة مش صلاحيات (ملف تالف/شبكة): نسيبه للحفظ، اللي
                // بيتخطى الملصق التالف بدل ما يرمي الحزمة.
            }
        }

        return FetchResult.Ok(
            PackMetadataPreview(
                packKey = packKey,
                sourceAuthority = cleanAuthority,
                externalPackId = cleanId,
                name = metaRow.name.ifBlank { fallbackPackName.orEmpty().ifBlank { "حزمة ملصقات" } },
                publisher = metaRow.publisher.ifBlank { "غير معروف" },
                trayIconFileName = metaRow.trayIconFile,
                imageDataVersion = metaRow.imageDataVersion,
                isAnimated = metaRow.isAnimated,
                stickerEntries = limitedEntries,
                alreadyInstalledVersion = existing?.imageDataVersion,
                trayIconPreviewBytes = trayBytes,
            )
        )
    }

    /** المرحلة ٢: سحب الملفات وفحصها وحفظها. */
    fun commitImportFromProvider(preview: PackMetadataPreview): FetchResult<StoredStickerPack> {
        val tempDir = File(stickersRoot, ".tmp_${UUID.randomUUID()}").apply { mkdirs() }
        val finalDir = File(stickersRoot, preview.packKey)
        val usedNames = mutableSetOf<String>()
        try {
            val safeTrayName = uniqueName(
                usedNames,
                sanitizeFileName(preview.trayIconFileName.ifBlank { "tray.png" }, fallback = "tray.png"),
            )
            // أيقونة الحزمة مش شرط لنجاح الاستيراد.
            //
            // قبل كده فشل قراءتها كان بيوقف الحزمة كلها برسالة «المصدر مانع
            // قراءة الحزمة» — والملصقات نفسها كانت مقروءة، فالرسالة كانت
            // بتكذّب الواقع وتوجّه المستخدم لحل مش محتاجه. بقى فشلها مسموح،
            // وأول ملصق بيبقى الأيقونة.
            val trayBytes: ByteArray? = if (preview.trayIconFileName.isBlank()) {
                null
            } else {
                runCatching {
                    readBytesCapped(
                        buildAssetUri(preview.sourceAuthority, preview.externalPackId, preview.trayIconFileName),
                        MAX_TRAY_BYTES,
                    )
                }.getOrNull()?.takeIf { isPngOrWebp(it) }
            }
            if (trayBytes != null) resolveSafeChild(tempDir, safeTrayName).writeBytes(trayBytes)

            val storedStickers = mutableListOf<StoredSticker>()
            var packHasAnimated = preview.isAnimated
            var totalBytes = (trayBytes?.size ?: 0).toLong()

            preview.stickerEntries.forEachIndexed { idx, (rawName, emojis) ->
                val maxBytes = if (preview.isAnimated) MAX_ANIM_STICKER_BYTES else MAX_STATIC_STICKER_BYTES
                val assetUri = buildAssetUri(preview.sourceAuthority, preview.externalPackId, rawName)
                // المسار كامل جوّه الخطأ: بدون كده أي رفض بيتحوّل لرسالة عامة
                // ومفيش طريقة نعرف أنهي خطوة ولا أنهي ملف اللي فشل.
                val bytes = (try {
                    readBytesCapped(assetUri, maxBytes)
                } catch (e: SecurityException) {
                    throw SecurityException("sticker asset blocked: $assetUri :: ${e.message}", e)
                }) ?: throw IllegalStateException("Failed to read sticker $rawName")

                if (!isWebp(bytes)) {
                    // ملف تالف في حزمة فيها غيره: بنتخطاه بدل ما نرمي الحزمة كلها.
                    return@forEachIndexed
                }
                // سقف إجمالي للحزمة: ٣٠ ملف × ٢ ميجا = ٦٠ ميجا على القرص
                // من تطبيق مش بتاعنا، وده كان ممكن يملّي مساحة التطبيق.
                totalBytes += bytes.size
                if (totalBytes > MAX_PACK_BYTES) {
                    throw SizeExceededException("Pack exceeded $MAX_PACK_BYTES bytes")
                }
                val animated = isAnimatedWebp(bytes)
                if (animated) packHasAnimated = true

                val cleanName = uniqueName(
                    usedNames,
                    sanitizeFileName(rawName, fallback = "sticker_${idx + 1}.webp"),
                )
                resolveSafeChild(tempDir, cleanName).writeBytes(bytes)

                val finalStickerPath = File(finalDir, cleanName).absolutePath
                storedStickers += StoredSticker(
                    fileName = cleanName,
                    absolutePath = finalStickerPath,
                    emojis = emojis,
                    isAnimated = animated,
                    sortOrder = storedStickers.size,
                )
            }

            if (storedStickers.isEmpty()) {
                tempDir.deleteRecursively()
                return FetchResult.Err(StickerImportError.EmptyPack("No valid WebP stickers found"))
            }

            // مفيش أيقونة من المصدر: أول ملصق بيبقى أيقونة الحزمة.
            val finalTrayName: String = if (trayBytes != null) {
                safeTrayName
            } else {
                val fallbackTray = uniqueName(usedNames, "tray.webp")
                resolveSafeChild(tempDir, storedStickers.first().fileName)
                    .copyTo(resolveSafeChild(tempDir, fallbackTray), overwrite = true)
                fallbackTray
            }

            val pack = swapTempDirAndSave(
                tempDir = tempDir,
                finalDir = finalDir,
                packKey = preview.packKey,
                sourceAuthority = preview.sourceAuthority,
                externalPackId = preview.externalPackId,
                name = preview.name,
                publisher = preview.publisher,
                trayIconName = finalTrayName,
                imageDataVersion = preview.imageDataVersion,
                isAnimated = packHasAnimated,
                stickers = storedStickers,
            )
            return FetchResult.Ok(pack)
        } catch (e: SecurityException) {
            tempDir.deleteRecursively()
            return FetchResult.Err(
                StickerImportError.SecurityBlocked(
                    "asset read blocked during save: " +
                        describeRefusal(preview.sourceAuthority, "stickers_asset", e),
                ),
            )
        } catch (e: SizeExceededException) {
            tempDir.deleteRecursively()
            return FetchResult.Err(StickerImportError.TooLarge(e.message ?: "Size limit exceeded"))
        } catch (e: Throwable) {
            tempDir.deleteRecursively()
            return FetchResult.Err(StickerImportError.IoFailure(e.message ?: e::class.java.simpleName))
        } finally {
            // على النجاح المجلد اتنقل مكانه، فالمسار ده مش موجود؛ على أي
            // فشل تاني (return جوّه الـtry مثلًا) بيتشال هنا.
            if (tempDir.exists()) tempDir.deleteRecursively()
        }
    }

    /** مسار احتياطي: ملف `.wastickers` (ZIP) من المشاركة أو من فتح الملف. */
    fun importFromWastickersZip(uri: Uri, suggestedName: String?): FetchResult<StoredStickerPack> {
        val packId = "zip_${uri.toString().hashCode().toUInt()}"
        val packKey = computePackKey(LOCAL_ZIP_AUTHORITY, packId)
        val tempDir = File(stickersRoot, ".tmp_${UUID.randomUUID()}").apply { mkdirs() }
        val finalDir = File(stickersRoot, packKey)
        try {
            var packName = suggestedName?.removeSuffix(".wastickers")?.ifBlank { null } ?: "حزمة مستوردة"
            var publisher = "مستورد محليًا"
            var trayName: String? = null
            var hasAnimated = false
            var totalBytes = 0L
            val usedNames = mutableSetOf<String>()
            val webpFiles = mutableListOf<Pair<String, Boolean>>()

            openStream(uri)?.use { raw ->
                ZipInputStream(raw.buffered()).use { zis ->
                    var count = 0
                    while (true) {
                        val entry = zis.nextEntry ?: break
                        if (entry.isDirectory) {
                            zis.closeEntry()
                            continue
                        }
                        // Zip Slip: بناخد اسم الملف بس، مفيش أي مسار أبوي.
                        val leaf = entry.name.substringAfterLast('/').substringAfterLast('\\')
                        val safeLeaf = sanitizeFileName(leaf, fallback = "item_$count")
                        val bytes = readStreamCapped(zis, MAX_ANIM_STICKER_BYTES)
                        totalBytes += bytes.size
                        if (totalBytes > MAX_PACK_BYTES) {
                            throw SizeExceededException("Pack exceeded $MAX_PACK_BYTES bytes")
                        }

                        when {
                            safeLeaf.equals("title.txt", ignoreCase = true) -> {
                                packName = bytes.toString(Charsets.UTF_8).trim().ifBlank { packName }
                            }
                            safeLeaf.equals("author.txt", ignoreCase = true) -> {
                                publisher = bytes.toString(Charsets.UTF_8).trim().ifBlank { publisher }
                            }
                            safeLeaf.startsWith("tray", ignoreCase = true) && isPngOrWebp(bytes) -> {
                                val trayLeaf = uniqueName(usedNames, safeLeaf)
                                resolveSafeChild(tempDir, trayLeaf).writeBytes(bytes)
                                trayName = trayLeaf
                            }
                            safeLeaf.endsWith(".webp", ignoreCase = true) &&
                                isWebp(bytes) &&
                                count < MAX_STICKERS_PER_PACK -> {
                                val anim = isAnimatedWebp(bytes)
                                if (anim) hasAnimated = true
                                val webpLeaf = uniqueName(usedNames, safeLeaf)
                                resolveSafeChild(tempDir, webpLeaf).writeBytes(bytes)
                                webpFiles += webpLeaf to anim
                                count++
                            }
                        }
                        zis.closeEntry()
                    }
                }
            } ?: return FetchResult.Err(StickerImportError.IoFailure("Cannot open archive stream"))

            if (webpFiles.isEmpty()) {
                tempDir.deleteRecursively()
                return FetchResult.Err(StickerImportError.EmptyPack("ZIP has no WebP stickers"))
            }

            val finalTray = trayName ?: webpFiles.first().first
            val storedStickers = webpFiles.mapIndexed { idx, (fileName, anim) ->
                StoredSticker(
                    fileName = fileName,
                    absolutePath = File(finalDir, fileName).absolutePath,
                    emojis = emptyList(),
                    isAnimated = anim,
                    sortOrder = idx,
                )
            }
            val pack = swapTempDirAndSave(
                tempDir = tempDir,
                finalDir = finalDir,
                packKey = packKey,
                sourceAuthority = LOCAL_ZIP_AUTHORITY,
                externalPackId = packId,
                name = packName,
                publisher = publisher,
                trayIconName = finalTray,
                imageDataVersion = System.currentTimeMillis().toString(),
                isAnimated = hasAnimated,
                stickers = storedStickers,
            )
            return FetchResult.Ok(pack)
        } catch (e: SizeExceededException) {
            tempDir.deleteRecursively()
            return FetchResult.Err(StickerImportError.TooLarge(e.message ?: "Size limit exceeded"))
        } catch (e: Throwable) {
            tempDir.deleteRecursively()
            return FetchResult.Err(StickerImportError.IoFailure(e.message ?: e::class.java.simpleName))
        } finally {
            // على النجاح المجلد اتنقل مكانه فالمسار مش موجود؛ على أي رجوع
            // تاني (زي «مفيش stream») بيتشال هنا.
            if (tempDir.exists()) tempDir.deleteRecursively()
        }
    }

    /** مسار احتياطي: ملصقات WebP متشاركة (واحد أو أكتر) من أي تطبيق. */
    fun importFromWebpUris(uris: List<Uri>, packName: String = "ملصقات مستوردة"): FetchResult<StoredStickerPack> {
        if (uris.isEmpty()) return FetchResult.Err(StickerImportError.EmptyPack("No URIs provided"))
        val packKey = computePackKey(LOCAL_SHARE_AUTHORITY, "shared_inbox")
        val existing = db.getPackWithStickers(packKey)
        val finalDir = File(stickersRoot, packKey).apply { mkdirs() }
        val kept = existing?.stickers?.toMutableList() ?: mutableListOf()
        var hasAnimated = existing?.isAnimated ?: false

        return try {
            for (u in uris.take(MAX_STICKERS_PER_PACK)) {
                val bytes = readBytesCapped(u, MAX_ANIM_STICKER_BYTES) ?: continue
                if (!isWebp(bytes)) continue
                val anim = isAnimatedWebp(bytes)
                if (anim) hasAnimated = true
                val fileName = "${sha256Hex(bytes).take(16)}.webp"
                val dest = resolveSafeChild(finalDir, fileName)
                if (!dest.exists()) dest.writeBytes(bytes)
                if (kept.none { it.fileName == fileName }) {
                    kept += StoredSticker(
                        fileName = fileName,
                        absolutePath = dest.absolutePath,
                        emojis = emptyList(),
                        isAnimated = anim,
                        sortOrder = kept.size,
                    )
                }
            }
            if (kept.isEmpty()) {
                return FetchResult.Err(StickerImportError.InvalidFormat("No valid WebP images"))
            }
            val trayPath = existing?.trayIconPath?.takeIf { File(it).exists() } ?: kept.first().absolutePath
            val pack = StoredStickerPack(
                packKey = packKey,
                sourceAuthority = LOCAL_SHARE_AUTHORITY,
                externalPackId = "shared_inbox",
                name = existing?.name ?: packName,
                publisher = "Kokly",
                trayIconPath = trayPath,
                imageDataVersion = System.currentTimeMillis().toString(),
                isAnimated = hasAnimated,
                dirPath = finalDir.absolutePath,
                installedAtMs = System.currentTimeMillis(),
                stickerCount = kept.size,
                stickers = kept,
            )
            db.upsertPack(pack)
            FetchResult.Ok(pack)
        } catch (e: Throwable) {
            FetchResult.Err(StickerImportError.IoFailure(e.message ?: e::class.java.simpleName))
        }
    }

    // --- استيراد حزمة جاهزة من صور WebP (تيليجرام) ---

    /// حزمة من صور WebP جاهزة، بمفتاح ثابت من (المصدر، معرّف الحزمة).
    ///
    /// المفتاح الثابت مقصود: إعادة استيراد نفس حزمة تيليجرام بتحدّث
    /// الحزمة اللي عند المستخدم بدل ما كل مرة تطلع تبويب جديد.
    fun importNamedWebpPack(
        sourceAuthority: String,
        externalPackId: String,
        name: String,
        publisher: String,
        uris: List<Uri>,
    ): FetchResult<StoredStickerPack> {
        if (uris.isEmpty()) return FetchResult.Err(StickerImportError.EmptyPack("No URIs provided"))
        val cleanAuthority = sourceAuthority.trim().ifBlank { "telegram" }
        val cleanId = externalPackId.trim()
        if (cleanId.isEmpty()) return FetchResult.Err(StickerImportError.InvalidIntent("pack id is empty"))
        val packKey = computePackKey(cleanAuthority, cleanId)
        val existing = db.getPackWithStickers(packKey)
        val finalDir = File(stickersRoot, packKey).apply { mkdirs() }
        val stickers = mutableListOf<StoredSticker>()
        var hasAnimated = false

        return try {
            for (u in uris.take(MAX_STICKERS_PER_PACK)) {
                val bytes = readBytesCapped(u, MAX_ANIM_STICKER_BYTES) ?: continue
                if (!isWebp(bytes)) continue
                val anim = isAnimatedWebp(bytes)
                if (anim) hasAnimated = true
                val fileName = "${sha256Hex(bytes).take(16)}.webp"
                val dest = resolveSafeChild(finalDir, fileName)
                if (!dest.exists()) dest.writeBytes(bytes)
                if (stickers.none { it.fileName == fileName }) {
                    stickers += StoredSticker(
                        fileName = fileName,
                        absolutePath = dest.absolutePath,
                        emojis = emptyList(),
                        isAnimated = anim,
                        sortOrder = stickers.size,
                    )
                }
            }
            if (stickers.isEmpty()) {
                return FetchResult.Err(StickerImportError.InvalidFormat("No valid WebP images"))
            }
            val pack = StoredStickerPack(
                packKey = packKey,
                sourceAuthority = cleanAuthority,
                externalPackId = cleanId,
                name = existing?.name?.takeIf { it.isNotBlank() } ?: name.ifBlank { cleanId },
                publisher = publisher.ifBlank { "تيليجرام" },
                trayIconPath = stickers.first().absolutePath,
                imageDataVersion = System.currentTimeMillis().toString(),
                isAnimated = hasAnimated,
                dirPath = finalDir.absolutePath,
                installedAtMs = System.currentTimeMillis(),
                stickerCount = stickers.size,
                stickers = stickers,
            )
            db.upsertPack(pack)
            FetchResult.Ok(pack)
        } catch (e: Throwable) {
            FetchResult.Err(StickerImportError.IoFailure(e.message ?: e::class.java.simpleName))
        }
    }

    // --- قراءة من ContentProvider المرسل ---

    private data class RawMeta(
        val id: String,
        val name: String,
        val publisher: String,
        val trayIconFile: String,
        val imageDataVersion: String,
        val isAnimated: Boolean,
    )

    private fun queryMetadataRow(authority: String, packId: String): RawMeta? {
        val directUri = Uri.Builder().scheme("content").authority(authority)
            .appendPath("metadata").appendPath(packId).build()
        resolver.query(directUri, null, null, null, null)?.use { c ->
            extractMetaFromCursor(c, packId)?.let { return it }
        }
        // بعض التطبيقات بتدعم /metadata بس وبترجع كل الحزم.
        val listUri = Uri.Builder().scheme("content").authority(authority)
            .appendPath("metadata").build()
        resolver.query(listUri, null, null, null, null)?.use { c ->
            return extractMetaFromCursor(c, packId)
        }
        if (appContext.packageManager.resolveContentProvider(authority, 0) == null) {
            throw IllegalArgumentException("Provider not found: $authority")
        }
        return null
    }

    private fun extractMetaFromCursor(c: Cursor, targetPackId: String): RawMeta? {
        val colId = c.getColumnIndex(COL_PACK_ID)
        val colName = c.getColumnIndex(COL_PACK_NAME)
        val colPub = c.getColumnIndex(COL_PACK_PUBLISHER)
        val colIcon = c.getColumnIndex(COL_PACK_ICON)
        val colVer = c.getColumnIndex(COL_IMAGE_DATA_VERSION)
        val colAnim = c.getColumnIndex(COL_ANIMATED_PACK)

        while (c.moveToNext()) {
            val id = if (colId >= 0) c.getString(colId).orEmpty() else ""
            if (id != targetPackId && c.count > 1) continue
            return RawMeta(
                id = id.ifBlank { targetPackId },
                name = if (colName >= 0) c.getString(colName).orEmpty() else "",
                publisher = if (colPub >= 0) c.getString(colPub).orEmpty() else "",
                trayIconFile = if (colIcon >= 0) c.getString(colIcon).orEmpty() else "",
                imageDataVersion = if (colVer >= 0) c.getString(colVer).orEmpty().ifBlank { "1" } else "1",
                isAnimated = colAnim >= 0 && c.getInt(colAnim) == 1,
            )
        }
        return null
    }

    private fun queryStickerEntries(authority: String, packId: String): List<Pair<String, List<String>>> {
        val uri = Uri.Builder().scheme("content").authority(authority)
            .appendPath("stickers").appendPath(packId).build()
        val out = mutableListOf<Pair<String, List<String>>>()
        resolver.query(uri, null, null, null, null)?.use { c ->
            val colFile = c.getColumnIndex(COL_STICKER_FILE)
            val colEmoji = c.getColumnIndex(COL_STICKER_EMOJI)
            while (c.moveToNext()) {
                val file = if (colFile >= 0) c.getString(colFile).orEmpty() else ""
                if (file.isBlank()) continue
                val emojiRaw = if (colEmoji >= 0) c.getString(colEmoji).orEmpty() else ""
                val emojis = emojiRaw.split(",").map { it.trim() }.filter { it.isNotEmpty() }
                out += file to emojis
            }
        }
        return out
    }

    private fun buildAssetUri(authority: String, packId: String, fileName: String): Uri =
        Uri.Builder().scheme("content").authority(authority)
            .appendPath("stickers_asset").appendPath(packId).appendPath(fileName).build()

    /// تصنيف رفض المصدر — بـ`PackageManager`، **مش** بالـstack trace.
    ///
    /// أندرويد بيعيد بناء `SecurityException(message)` محليًا عند المستدعي
    /// (`Parcel.createExceptionOrNull`)، فالـstack **عمره** ما هيبان فيه كلاس
    /// التطبيق التاني. أي تشخيص مبني على الـstack بيطلع غلط دايمًا.
    ///
    /// الأنواع:
    ///  - `PROVIDER_NOT_VISIBLE`: الـauthority مش موجود/مش مرئي ليّا.
    ///  - `PROVIDER_NOT_EXPORTED`: التطبيق مانع أي حد يقرب — مفيش أي صلاحية
    ///    تفتحه، المسار الوحيد مشاركة الملف.
    ///  - `MANIFEST_READ_OR_PATH_PERMISSION`: `readPermission` أو
    ///    `<path-permission>` مش ممنوحة ليّا.
    ///  - `PROVIDER_CODE_WHITELIST`: البروفايدر مسموح ومفيش صلاحية ناقصة،
    ///    والفشل لسه بيحصل ⟹ الفلترة جوه كود التطبيق التاني (واتساب بس).
    private fun describeRefusal(authority: String, firstSegment: String, error: SecurityException): String {
        val message = error.message.orEmpty()
        val info = try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                appContext.packageManager.resolveContentProvider(
                    authority,
                    PackageManager.ComponentInfoFlags.of(0),
                )
            } else {
                @Suppress("DEPRECATION")
                appContext.packageManager.resolveContentProvider(authority, 0)
            }
        } catch (_: Throwable) {
            null
        } ?: return "PROVIDER_NOT_VISIBLE: $authority :: $message"

        if (!info.exported) {
            return "PROVIDER_NOT_EXPORTED: ${info.packageName}/$authority :: $message"
        }

        val wanted = "/$firstSegment"
        var required: String? = null
        val pathPermissions = info.pathPermissions
        if (pathPermissions != null) {
            for (permission in pathPermissions) {
                // `PathPermission` مفيهاش ثابت READ/WRITE: نوعها هو نوع مطابقة
                // النمط، والقراءة والكتابة بيتحددوا من الحقلين نفسهم. فبناخد
                // `readPermission` لو مش null.
                val prefix = permission.path.orEmpty().trimEnd('*')
                if (wanted.startsWith(prefix) || prefix.startsWith(wanted)) {
                    val read = permission.readPermission
                    if (read != null) required = read
                }
            }
        }
        if (required == null) required = info.readPermission

        val granted = required == null ||
            appContext.checkCallingOrSelfPermission(required) == PackageManager.PERMISSION_GRANTED
        return when {
            !granted ->
                "MANIFEST_READ_OR_PATH_PERMISSION(required=$required, granted=false): $message"
            message.contains("Permission Denial") && message.contains("requires") ->
                "MANIFEST_PERMISSION: $message"
            else ->
                "PROVIDER_CODE_WHITELIST(package=${info.packageName}, exported=true, " +
                    "required=$required): $message"
        }
    }

    // --- حفظ ذري ---

    private fun swapTempDirAndSave(
        tempDir: File,
        finalDir: File,
        packKey: String,
        sourceAuthority: String,
        externalPackId: String,
        name: String,
        publisher: String,
        trayIconName: String,
        imageDataVersion: String,
        isAnimated: Boolean,
        stickers: List<StoredSticker>,
    ): StoredStickerPack {
        val backupDir = File(stickersRoot, ".bak_${UUID.randomUUID()}")
        val hadExisting = finalDir.exists()
        if (hadExisting && !finalDir.renameTo(backupDir)) {
            throw IllegalStateException("Failed to backup existing pack dir")
        }
        if (!tempDir.renameTo(finalDir)) {
            if (hadExisting) backupDir.renameTo(finalDir)
            throw IllegalStateException("Failed to move temp dir into place")
        }
        val pack = StoredStickerPack(
            packKey = packKey,
            sourceAuthority = sourceAuthority,
            externalPackId = externalPackId,
            name = name,
            publisher = publisher,
            trayIconPath = File(finalDir, trayIconName).absolutePath,
            imageDataVersion = imageDataVersion,
            isAnimated = isAnimated,
            dirPath = finalDir.absolutePath,
            installedAtMs = System.currentTimeMillis(),
            stickerCount = stickers.size,
            stickers = stickers,
        )
        try {
            db.upsertPack(pack)
            if (backupDir.exists()) backupDir.deleteRecursively()
        } catch (e: Throwable) {
            finalDir.deleteRecursively()
            if (hadExisting) backupDir.renameTo(finalDir)
            throw e
        }
        return pack
    }

    // --- فحص البايتات والمسارات ---

    private fun readBytesCapped(uri: Uri, maxBytes: Int): ByteArray? {
        return openStream(uri)?.use { stream ->
            readStreamCapped(stream, maxBytes)
        }
    }

    // --- فتح ستريم من provider تابع لتطبيق تاني ---

    /// المسار اللي نجح فعلاً مع كل authority.
    ///
    /// `openInputStream` بيمرّ على `openAssetFile` بس. فيه providers بتنفّذ
    /// `openFile` وترفض `openAssetFile` (أو العكس)، وساعتها القراءة بتفشل
    /// بـ`SecurityException` وكأن المصدر رافض — وهو أصلاً بيسمح. بنجرّب
    /// المسارات الأربعة بالترتيب وبنفتكر الناجح، فما بنعيدش المحاولات
    /// الفاشلة مع كل ملصق في نفس الحزمة.
    private val openModeByAuthority = mutableMapOf<String, OpenMode>()

    private enum class OpenMode { ASSET, TYPED_ASSET, PROVIDER_FILE, STREAM }

    private fun openStream(uri: Uri): InputStream? {
        val authority = uri.authority.orEmpty()
        val preferred = openModeByAuthority[authority]
        val order = if (preferred == null) {
            OpenMode.values().toList()
        } else {
            listOf(preferred) + OpenMode.values().filter { it != preferred }
        }
        var firstError: Throwable? = null
        for (mode in order) {
            val stream = try {
                when (mode) {
                    OpenMode.ASSET -> resolver.openAssetFileDescriptor(uri, "r")?.createInputStream()
                    OpenMode.TYPED_ASSET ->
                        resolver.openTypedAssetFileDescriptor(uri, "*/*", null)?.createInputStream()
                    // `openFileDescriptor` مش مسار مختلف فعليًا: ContentResolver
                    // بيوصّل لـ`openAssetFile` زي الأول. المسار الوحيد اللي بينادي
                    // `ContentProvider.openFile` على طول هو الـclient المباشر —
                    // وده اللي بيفرق مع provider بيفشّل `openAssetFile` وبيسيب
                    // `openFile` شغال.
                    OpenMode.PROVIDER_FILE -> {
                        val client = resolver.acquireUnstableContentProviderClient(uri)
                        try {
                            // `ParcelFileDescriptor` معندهاش `createInputStream`؛
                            // الـAutoClose هي اللي بتقفل الـfd مع الستريم.
                            client?.openFile(uri, "r")?.let { pfd ->
                                ParcelFileDescriptor.AutoCloseInputStream(pfd)
                            }
                        } finally {
                            client?.release()
                        }
                    }
                    OpenMode.STREAM -> resolver.openInputStream(uri)
                }
            } catch (e: Throwable) {
                // SecurityException هي الإشارة المهمة (رفض صلاحية حقيقي)؛
                // بنحتفظ بيها لو مفيش غيرها.
                if (firstError == null || (firstError !is SecurityException && e is SecurityException)) {
                    firstError = e
                }
                null
            }
            if (stream != null) {
                openModeByAuthority[authority] = mode
                return stream
            }
        }
        val error = firstError ?: return null
        throw error
    }

    private fun readStreamCapped(stream: InputStream, maxBytes: Int): ByteArray {
        val out = ByteArrayOutputStream()
        val buf = ByteArray(8192)
        var total = 0
        while (true) {
            val n = stream.read(buf)
            if (n <= 0) break
            total += n
            if (total > maxBytes) throw SizeExceededException("File exceeded $maxBytes bytes")
            out.write(buf, 0, n)
        }
        return out.toByteArray()
    }

    private fun isWebp(bytes: ByteArray): Boolean {
        return bytes.size >= 12 &&
            bytes[0] == 'R'.code.toByte() &&
            bytes[1] == 'I'.code.toByte() &&
            bytes[2] == 'F'.code.toByte() &&
            bytes[3] == 'F'.code.toByte() &&
            bytes[8] == 'W'.code.toByte() &&
            bytes[9] == 'E'.code.toByte() &&
            bytes[10] == 'B'.code.toByte() &&
            bytes[11] == 'P'.code.toByte()
    }

    private fun isPng(bytes: ByteArray): Boolean {
        val sig = byteArrayOf(
            0x89.toByte(), 0x50.toByte(), 0x4E.toByte(), 0x47.toByte(),
            0x0D.toByte(), 0x0A.toByte(), 0x1A.toByte(), 0x0A.toByte(),
        )
        return bytes.size >= 8 && sig.indices.all { bytes[it] == sig[it] }
    }

    private fun isPngOrWebp(bytes: ByteArray): Boolean = isPng(bytes) || isWebp(bytes)

    /// فحص RIFF chunks لاكتشاف الـWebP المتحرك (bit الاتنين في VP8X أو ANIM).
    private fun isAnimatedWebp(bytes: ByteArray): Boolean {
        if (!isWebp(bytes)) return false
        var offset = 12
        while (offset + 8 <= bytes.size) {
            val tag = String(bytes, offset, 4, Charsets.US_ASCII)
            val chunkSize = (bytes[offset + 4].toLong() and 0xFF) or
                ((bytes[offset + 5].toLong() and 0xFF) shl 8) or
                ((bytes[offset + 6].toLong() and 0xFF) shl 16) or
                ((bytes[offset + 7].toLong() and 0xFF) shl 24)
            val payloadStart = offset + 8
            if (tag == "ANIM") return true
            if (tag == "VP8X" && chunkSize >= 1 && payloadStart < bytes.size) {
                if ((bytes[payloadStart].toInt() and 0x02) != 0) return true
            }
            val padded = chunkSize + (chunkSize and 1L)
            val next = payloadStart + padded
            if (next <= offset || next > bytes.size) break
            offset = next.toInt()
        }
        return false
    }

    /// اسم فريد جوّه الحزمة.
    ///
    /// `sanitizeFileName` بتحوّل كل حرف مش لاتيني لـ`_`، فاسمين مختلفين
    /// (ملصقين عربيين مثلًا) ممكن يطلعوا نفس الاسم وملف يدوس على التاني
    /// وملصق يختفي. بنضيف رقم تسلسلي عند التصادم والترتيب بيتحفظ زي ما هو.
    private fun uniqueName(used: MutableSet<String>, candidate: String): String {
        if (used.add(candidate)) return candidate
        val dot = candidate.lastIndexOf('.')
        val stem = if (dot <= 0) candidate else candidate.substring(0, dot)
        val ext = if (dot <= 0) "" else candidate.substring(dot)
        var index = 2
        while (true) {
            val next = "${stem}_$index$ext"
            if (used.add(next)) return next
            index++
        }
    }

    private fun sanitizeFileName(raw: String, fallback: String): String {
        val base = raw.substringAfterLast('/').substringAfterLast('\\')
            .replace(Regex("[^a-zA-Z0-9._-]"), "_")
            .trim('.')
        return if (base.isBlank() || base.contains("..")) fallback else base
    }

    private fun resolveSafeChild(parent: File, fileName: String): File {
        val child = File(parent, fileName)
        val pPath = parent.canonicalPath + File.separator
        val cPath = child.canonicalPath
        if (!cPath.startsWith(pPath)) throw SecurityException("Invalid path traversal: $fileName")
        return child
    }

    private fun computePackKey(authority: String, packId: String): String =
        sha256Hex("$authority|$packId".toByteArray(Charsets.UTF_8)).take(24)

    private fun sha256Hex(data: ByteArray): String {
        val digest = MessageDigest.getInstance("SHA-256").digest(data)
        return digest.joinToString("") { "%02x".format(it) }
    }

    private class SizeExceededException(msg: String) : Exception(msg)

    companion object {
        // أسماء الأعمدة في بروتوكول حزم الملصقات (نفس اللي واتساب بيقراه).
        private const val COL_PACK_ID = "sticker_pack_identifier"
        private const val COL_PACK_NAME = "sticker_pack_name"
        private const val COL_PACK_PUBLISHER = "sticker_pack_publisher"
        private const val COL_PACK_ICON = "sticker_pack_icon"
        private const val COL_IMAGE_DATA_VERSION = "image_data_version"
        private const val COL_ANIMATED_PACK = "animated_sticker_pack"
        private const val COL_STICKER_FILE = "sticker_file_name"
        private const val COL_STICKER_EMOJI = "sticker_emoji"

        private const val LOCAL_ZIP_AUTHORITY = "local.wastickers.zip"
        private const val LOCAL_SHARE_AUTHORITY = "local.shared.webp"

        private const val MAX_STICKERS_PER_PACK = 30
        private const val MAX_PACK_BYTES = 15L * 1024L * 1024L
        private const val MAX_TRAY_BYTES = 256 * 1024
        private const val MAX_STATIC_STICKER_BYTES = 512 * 1024
        private const val MAX_ANIM_STICKER_BYTES = 2 * 1024 * 1024
    }
}

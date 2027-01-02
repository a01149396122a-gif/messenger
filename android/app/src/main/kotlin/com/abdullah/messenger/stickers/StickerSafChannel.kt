package com.abdullah.messenger.stickers

import android.app.Activity
import android.content.ContentResolver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.util.Log
import androidx.activity.ComponentActivity
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.contract.ActivityResultContract
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.security.MessageDigest
import java.util.concurrent.Executors

/// قناة استيراد الملصقات من مجلد واتساب عبر SAF.
///
/// ليه SAF: مجلد واتساب فيه `.nomedia` فـMediaStore بيرجّع صفر، و
/// `java.io.File` على `Android/media/<تطبيق تاني>` مش موثوق من أندرويد ١١.
/// SAF بيتجاوز الاتنين، والصلاحية بتفضل بعد أول اختيار
/// (`takePersistableUriPermission`).
///
/// القراءة بتتم بـ`DocumentsContract.buildChildDocumentsUriUsingTree` +
/// `ContentResolver.query` مباشرة — مش `DocumentFile.listFiles()`، اللي
/// بيعمل نداء لكل ملف وبيبقى بطيء جدًا على آلاف الملفات.
object StickerSafChannel {
    const val CHANNEL = "rasayel/sticker_saf"

    private const val TAG = "StickerSafChannel"

    /// المجلدان اللي بنقراهم بس تحت `WhatsApp/Media`.
    private val TARGET_FOLDERS = listOf(
        "whatsapp stickers",
        "whatsapp backup excluded stickers",
    )

    /// سقف الملف الواحد اللي بنقراه في الذاكرة (٢ ميجا): أكبر من حد
    /// الملصق المتحرك (٥٠٠ ك.ب) بهامش، وأصغر من إن ملف غلط يبلع الذاكرة.
    private const val MAX_READ_BYTES = 2 * 1024 * 1024

    /// سقف عدد الملفات اللي بنعدّي عليها في المجلد الواحد.
    private const val MAX_FILES = 4000

    private val ioExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    @Volatile
    private var pending: MethodChannel.Result? = null

    private var launcher: ActivityResultLauncher<Uri?>? = null

    fun attach(activity: ComponentActivity, messenger: BinaryMessenger) {
        val channel = MethodChannel(messenger, CHANNEL)
        try {
            // التسجيل لازم يحصل قبل STARTED، وعشان كده بيتعمل هنا وقت
            // إنشاء الـengine مش وقت أول ضغطة.
            launcher = activity.registerForActivityResult(StickerTreeContract()) { uri ->
                val result = pending
                pending = null
                if (uri == null) {
                    result?.success(mapOf("cancelled" to true))
                    return@registerForActivityResult
                }
                persistPermission(activity, uri)
                ioExecutor.execute {
                    val payload = try {
                        readFolder(activity, uri)
                    } catch (error: Throwable) {
                        Log.e(TAG, "reading sticker folder failed", error)
                        mapOf<String, Any?>(
                            "cancelled" to false,
                            "treeUri" to uri.toString(),
                            "folderName" to "",
                            "files" to emptyList<Map<String, Any?>>(),
                            "message" to "مش قادرين نقرا المجلد ده. جرّب تختاره تاني.",
                        )
                    }
                    mainHandler.post { result?.success(payload) }
                }
            }
        } catch (error: Throwable) {
            // مش هيحصل في الاستخدام العادي؛ لو حصل، الشاشة بتقول إن
            // الاستيراد مش متاح بدل ما الزرار يعلّق.
            Log.e(TAG, "could not register folder picker", error)
            launcher = null
        }

        channel.setMethodCallHandler { call: MethodCall, result: MethodChannel.Result ->
            when (call.method) {
                "pickWhatsAppFolder" -> launchPicker(activity, result)
                "readStickerBytes" -> readBytes(call, activity, result)
                else -> result.notImplemented()
            }
        }
    }

    private fun launchPicker(activity: Activity, result: MethodChannel.Result) {
        val activeLauncher = launcher
        if (activeLauncher == null) {
            result.error("UNAVAILABLE", "قراءة مجلد واتساب مش متاحة على النسخة دي.", null)
            return
        }
        if (pending != null) {
            result.error("BUSY", "فيه اختيار مجلد شغال بالفعل.", null)
            return
        }
        pending = result
        try {
            activeLauncher.launch(initialUri(activity))
        } catch (error: Throwable) {
            pending = null
            Log.e(TAG, "folder picker failed to open", error)
            result.error("UNAVAILABLE", "مش قادرين نفتح منتقي المجلدات.", null)
        }
    }

    private fun readBytes(call: MethodCall, context: Context, result: MethodChannel.Result) {
        val raw = call.argument<String>("uri")
        if (raw.isNullOrEmpty()) {
            result.error("BAD_URI", "مفيش ملف محدد.", null)
            return
        }
        ioExecutor.execute {
            val bytes = try {
                context.contentResolver.openInputStream(Uri.parse(raw))?.use { stream ->
                    readCapped(stream, MAX_READ_BYTES)
                }
            } catch (error: Throwable) {
                Log.e(TAG, "reading sticker bytes failed", error)
                null
            }
            mainHandler.post {
                try {
                    result.success(bytes)
                } catch (_: Throwable) {
                    // القناة اتقفلت (الشاشة اتقفلت) — مفيش مستلم للرد.
                }
            }
        }
    }

    /// مجلد البداية في المنتقي: مجلد ميديا واتساب، أو واتساب بيزنس لو
    /// هو المثبّت.
    private fun initialUri(context: Context): Uri? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return null
        val packageName = whatsAppPackage(context) ?: "com.whatsapp"
        val documentId = "primary:Android/media/$packageName/WhatsApp/Media"
        return try {
            DocumentsContract.buildTreeDocumentUri(
                "com.android.externalstorage.documents",
                documentId,
            )
        } catch (error: Throwable) {
            Log.e(TAG, "could not build initial uri", error)
            null
        }
    }

    /// واتساب العادي لو مثبّت، وإلا بيزنس، وإلا null (مش عارفين).
    private fun whatsAppPackage(context: Context): String? {
        for (name in listOf("com.whatsapp", "com.whatsapp.w4b")) {
            val installed = try {
                context.packageManager.getPackageInfo(name, 0)
                true
            } catch (_: Throwable) {
                false
            }
            if (installed) return name
        }
        return null
    }

    private fun persistPermission(context: Context, uri: Uri) {
        try {
            context.contentResolver.takePersistableUriPermission(
                uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION,
            )
        } catch (error: Throwable) {
            // بعض المزوّدين بيرفضوا الصلاحية الدائمة؛ القراءة في الجلسة
            // دي لسه شغالة، والمستخدم ببساطة هيختار المجلد تاني بعدين.
            Log.w(TAG, "could not persist folder permission", error)
        }
    }

    /// بيقرا المجلدين المستهدفين تحت الجذر اللي المستخدم اختاره.
    ///
    /// لو المستخدم اختار مجلد الملصقات نفسه (مش `Media`)، بنقرا الجذر
    /// نفسه كأنه مجلد ملصقات.
    private fun readFolder(context: Context, treeUri: Uri): Map<String, Any?> {
        val resolver = context.contentResolver
        val rootId = DocumentsContract.getTreeDocumentId(treeUri)
        val rootChildren = queryChildren(resolver, treeUri, rootId)

        val targets = rootChildren.filter { child ->
            TARGET_FOLDERS.contains(child.displayName.trim().lowercase())
        }
        val folders: List<Pair<String, List<DocumentEntry>>> = if (targets.isEmpty()) {
            val own = rootChildren.filter { it.mimeType == DocumentsContract.Document.MIME_TYPE_DIR }
            if (own.isEmpty()) {
                listOf(folderNameOf(treeUri) to rootChildren)
            } else {
                own.map { entry -> entry.displayName to queryChildren(resolver, treeUri, entry.documentId) }
            }
        } else {
            targets.map { entry ->
                entry.displayName to queryChildren(resolver, treeUri, entry.documentId)
            }
        }

        val files = ArrayList<Map<String, Any?>>()
        var folderName = ""
        for ((name, entries) in folders) {
            if (folderName.isEmpty()) folderName = name
            for (entry in entries) {
                if (files.size >= MAX_FILES) break
                val lower = entry.displayName.lowercase()
                if (!lower.endsWith(".webp")) continue
                if (lower.endsWith(".was")) continue
                files.add(describeFile(resolver, treeUri, entry))
            }
        }

        return mapOf(
            "cancelled" to false,
            "treeUri" to treeUri.toString(),
            "folderName" to folderName,
            "files" to files,
            "message" to if (files.isEmpty()) {
                "مفيش ملفات WebP في المجلد ده. اتأكد إن واتساب فيه حزم ملصقات منزّلة."
            } else {
                null
            },
        )
    }

    private fun folderNameOf(treeUri: Uri): String {
        val id = DocumentsContract.getTreeDocumentId(treeUri)
        val cut = id.lastIndexOf('/')
        return if (cut >= 0 && cut + 1 < id.length) id.substring(cut + 1) else id
    }

    private class DocumentEntry(
        val documentId: String,
        val displayName: String,
        val mimeType: String,
        val size: Long,
    )

    private fun queryChildren(
        resolver: ContentResolver,
        treeUri: Uri,
        parentDocumentId: String,
    ): List<DocumentEntry> {
        val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, parentDocumentId)
        val out = ArrayList<DocumentEntry>()
        try {
            resolver.query(
                childrenUri,
                arrayOf(
                    DocumentsContract.Document.COLUMN_DOCUMENT_ID,
                    DocumentsContract.Document.COLUMN_DISPLAY_NAME,
                    DocumentsContract.Document.COLUMN_MIME_TYPE,
                    DocumentsContract.Document.COLUMN_SIZE,
                ),
                null,
                null,
                null,
            )?.use { cursor ->
                val idIndex = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DOCUMENT_ID)
                val nameIndex = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DISPLAY_NAME)
                val mimeIndex = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_MIME_TYPE)
                val sizeIndex = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_SIZE)
                while (cursor.moveToNext() && out.size < MAX_FILES) {
                    val id = if (idIndex >= 0) cursor.getString(idIndex) else null
                    if (id.isNullOrEmpty()) continue
                    out.add(
                        DocumentEntry(
                            documentId = id,
                            displayName = if (nameIndex >= 0) cursor.getString(nameIndex) ?: "" else "",
                            mimeType = if (mimeIndex >= 0) cursor.getString(mimeIndex) ?: "" else "",
                            size = if (sizeIndex >= 0 && !cursor.isNull(sizeIndex)) cursor.getLong(sizeIndex) else -1L,
                        ),
                    )
                }
            }
        } catch (error: Throwable) {
            Log.e(TAG, "querying folder children failed", error)
        }
        return out
    }

    /// بيانات ملف واحد: أبعاده وعلامة الحركة من هيدر الـWebP، وبصمته،
    /// وبيانات الحزمة من الـEXIF.
    private fun describeFile(
        resolver: ContentResolver,
        treeUri: Uri,
        entry: DocumentEntry,
    ): Map<String, Any?> {
        val uri = DocumentsContract.buildDocumentUriUsingTree(treeUri, entry.documentId)
        val base = mapOf<String, Any?>(
            "uri" to uri.toString(),
            "name" to entry.displayName,
            "size" to entry.size,
        )
        val bytes = try {
            resolver.openInputStream(uri)?.use { readCapped(it, MAX_READ_BYTES) }
        } catch (error: Throwable) {
            Log.e(TAG, "reading sticker header failed", error)
            null
        }
        if (bytes == null || bytes.isEmpty()) {
            return base + mapOf("skipReason" to "الملف مش مقروء")
        }
        // بيانات الحزمة (packId/name/publisher/emojis) مش بتتقرا هنا:
        // تحليل الـEXIF كله في الـDart (whatsapp_sticker_metadata.dart)،
        // وبيتقرا من نفس البايتات اللي بتوصل هناك. القناة دي بتقول
        // الأبعاد وعلامة الحركة والبصمة بس.
        val header = webpHeader(bytes)
        return base + mapOf(
            "width" to header?.width,
            "height" to header?.height,
            "animated" to (header?.animated ?: false),
            "hash" to sha256Hex(bytes),
        )
    }

    private class WebpHeader(val width: Int, val height: Int, val animated: Boolean)

    /// أبعاد وعلامة الحركة من أول ٣٠ بايت — نفس قراءة الطبقة الـDart.
    private fun webpHeader(bytes: ByteArray): WebpHeader? {
        if (bytes.size < 30) return null
        if (!tag(bytes, 0, "RIFF") || !tag(bytes, 8, "WEBP")) return null
        val chunk = String(bytes, 12, 4, Charsets.US_ASCII)
        return when (chunk) {
            "VP8 " -> {
                if (bytes[23].toInt() and 0xFF != 0x9D) return null
                val width = (bytes[26].toInt() and 0xFF) or ((bytes[27].toInt() and 0x3F) shl 8)
                val height = (bytes[28].toInt() and 0xFF) or ((bytes[29].toInt() and 0x3F) shl 8)
                if (width <= 0 || height <= 0) null else WebpHeader(width, height, false)
            }
            "VP8L" -> {
                if (bytes[20].toInt() and 0xFF != 0x2F) return null
                val bits = (bytes[21].toInt() and 0xFF) or
                    ((bytes[22].toInt() and 0xFF) shl 8) or
                    ((bytes[23].toInt() and 0xFF) shl 16) or
                    ((bytes[24].toInt() and 0xFF) shl 24)
                val width = (bits and 0x3FFF) + 1
                val height = ((bits shr 14) and 0x3FFF) + 1
                WebpHeader(width, height, false)
            }
            "VP8X" -> {
                val flags = bytes[20].toInt() and 0xFF
                val width = ((bytes[24].toInt() and 0xFF) or
                    ((bytes[25].toInt() and 0xFF) shl 8) or
                    ((bytes[26].toInt() and 0xFF) shl 16)) + 1
                val height = ((bytes[27].toInt() and 0xFF) or
                    ((bytes[28].toInt() and 0xFF) shl 8) or
                    ((bytes[29].toInt() and 0xFF) shl 16)) + 1
                WebpHeader(width, height, (flags and 0x02) != 0)
            }
            else -> null
        }
    }

    private fun tag(bytes: ByteArray, offset: Int, value: String): Boolean {
        if (offset + value.length > bytes.size) return false
        for (i in value.indices) {
            if (bytes[offset + i].toInt() != value[i].code) return false
        }
        return true
    }

    private fun sha256Hex(bytes: ByteArray): String {
        val digest = MessageDigest.getInstance("SHA-256").digest(bytes)
        val builder = StringBuilder(digest.size * 2)
        for (byte in digest) {
            builder.append(Character.forDigit((byte.toInt() shr 4) and 0xF, 16))
            builder.append(Character.forDigit(byte.toInt() and 0xF, 16))
        }
        return builder.toString()
    }

    private fun readCapped(stream: java.io.InputStream, maxBytes: Int): ByteArray {
        val out = ByteArrayOutputStream()
        val buffer = ByteArray(16 * 1024)
        var total = 0
        while (true) {
            val read = stream.read(buffer)
            if (read <= 0) break
            val keep = minOf(read, maxBytes - total)
            if (keep > 0) {
                out.write(buffer, 0, keep)
                total += keep
            }
            if (total >= maxBytes) break
        }
        return out.toByteArray()
    }

    /// عقد اختيار المجلد: ACTION_OPEN_DOCUMENT_TREE مع الصلاحية الدائمة
    /// ومجلد بداية.
    private class StickerTreeContract : ActivityResultContract<Uri?, Uri?>() {
        override fun createIntent(context: Context, input: Uri?): Intent {
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)
            intent.addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PREFIX_URI_PERMISSION,
            )
            if (input != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                intent.putExtra(DocumentsContract.EXTRA_INITIAL_URI, input)
            }
            return intent
        }

        override fun parseResult(resultCode: Int, intent: Intent?): Uri? =
            if (resultCode == Activity.RESULT_OK) intent?.data else null
    }
}

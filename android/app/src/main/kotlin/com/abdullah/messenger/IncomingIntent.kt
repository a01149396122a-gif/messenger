package com.abdullah.messenger

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.OpenableColumns
import java.io.File
import java.io.FileOutputStream

/// الحاجات اللي بتيجي من بره التطبيق: «شارك مع Kokly» من تطبيق تاني،
/// أو لينك بيفتح محادثة.
///
/// الملفات بتتنسخ هنا مش في Dart: اللي بييجي من تطبيق تاني بيبقى
/// `content://` ومش مضمون إنه يفضل متاح بعد ما الـIntent يخلص.
object IncomingIntent {
    private const val MAX_SHARED_BYTES = 150L * 1024L * 1024L

    fun read(context: Context, intent: Intent?): Map<String, Any?>? {
        if (intent == null) return null
        return when (intent.action) {
            Intent.ACTION_SEND -> share(context, intent)
            Intent.ACTION_SEND_MULTIPLE -> shareMultiple(context, intent)
            Intent.ACTION_VIEW -> link(intent)
            else -> null
        }
    }

    /// نص المشاركة: تطبيق تاني ممكن يحط أي نوع مكان النص، و`getStringExtra`
    /// بيرمي ClassCastException في الحالة دي — والنداء ده جوه `onCreate`
    /// بتاع MainActivity قبل ما Flutter يشتغل.
    private fun sharedText(intent: Intent): String? {
        val raw = try {
            @Suppress("DEPRECATION")
            intent.extras?.get(Intent.EXTRA_TEXT)
        } catch (_: Throwable) {
            null
        } ?: return null
        val text = when (raw) {
            is String -> raw
            is Number, is Boolean, is CharSequence -> raw.toString()
            else -> null
        }
        return text?.trim()?.takeIf { it.isNotEmpty() }
    }

    private fun share(context: Context, intent: Intent): Map<String, Any?>? {
        val stream = streamUri(intent)
        val text = sharedText(intent)
        if (stream == null) {
            if (text == null) return null
            return mapOf("kind" to "share", "text" to text)
        }
        val type = intent.type
            ?: context.contentResolver.getType(stream)
            ?: "application/octet-stream"
        val length = sizeOf(context, stream)
        if (length != null && length > MAX_SHARED_BYTES) {
            return mapOf("kind" to "share", "error" to "too_large")
        }
        val copied = copyToCache(context, stream, type)
        if (copied == null) {
            return mapOf("kind" to "share", "text" to text, "error" to "copy_failed")
        }
        return mapOf(
            "kind" to "share",
            "text" to text,
            "path" to copied.first.absolutePath,
            "name" to copied.second,
            "mime" to type,
        )
    }

    // أكتر من ملف في مشاركة واحدة (اختيار كذا صورة من الجاليري).
    // اللي أكبر من الحد بيتخطّى، والباقي بيوصل، والمستخدم بيتبلّغ باللي فات.
    private fun shareMultiple(context: Context, intent: Intent): Map<String, Any?>? {
        val uris = streams(intent)
        if (uris.isEmpty()) return null
        val text = sharedText(intent)
        val paths = ArrayList<String>()
        val names = ArrayList<String>()
        var type = intent.type?.takeIf { it.isNotBlank() && it != "*/*" }
        var skipped = false
        for (uri in uris) {
            val length = sizeOf(context, uri)
            if (length != null && length > MAX_SHARED_BYTES) {
                skipped = true
                continue
            }
            val itemType = context.contentResolver.getType(uri) ?: "application/octet-stream"
            if (type == null) type = itemType
            val copied = copyToCache(context, uri, itemType)
            if (copied == null) {
                skipped = true
                continue
            }
            paths.add(copied.first.absolutePath)
            names.add(copied.second)
        }
        if (paths.isEmpty()) {
            return mapOf(
                "kind" to "share",
                "error" to if (skipped) "too_large" else "copy_failed",
            )
        }
        return mapOf(
            "kind" to "share",
            "text" to text,
            "paths" to paths,
            "names" to names,
            "mime" to type,
            "partial" to skipped,
        )
    }

    private fun streams(intent: Intent): List<Uri> {
        val list = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)
        }
        return list?.filterNotNull() ?: emptyList()
    }

    private fun link(intent: Intent): Map<String, Any?>? {
        val data = intent.data ?: return null
        return mapOf("kind" to "link", "url" to data.toString())
    }

    private fun streamUri(intent: Intent): Uri? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra(Intent.EXTRA_STREAM)
        }
    }

    internal fun sizeOf(context: Context, uri: Uri): Long? = try {
        context.contentResolver.openAssetFileDescriptor(uri, "r")?.use { it.length }
            ?.takeIf { it >= 0L }
    } catch (error: Exception) {
        null
    }

    internal fun copyToCache(context: Context, uri: Uri, type: String): Pair<File, String>? {
        val name = displayName(context, uri, type)
        val dir = File(context.cacheDir, "shared_in")
        if (!dir.exists() && !dir.mkdirs()) return null
        val target = uniqueFile(dir, name)
        return try {
            val input = context.contentResolver.openInputStream(uri) ?: return null
            input.use { source ->
                FileOutputStream(target).use { output -> source.copyTo(output) }
            }
            target to target.name
        } catch (error: Exception) {
            target.delete()
            null
        }
    }

    /// نسخة بسقف بايتات: القراءة بتتقف عند [maxBytes] بدل ما تكمل لآخر
    /// الملف. بيرجّع null لو الملف عدّى السقف، والنص-مكتوب بيتشال في
    /// كل مسار خروج (فشل/تجاوز/استثناء).
    ///
    /// الفرق عن `copyToCache`: ده بيسأل عن الحجم **بعد** ما ينسخ، يعني
    /// ملف كبير بيتكتب على القرص كامل قبل ما يترفض.
    internal fun copyToCacheCapped(
        context: Context,
        uri: Uri,
        type: String,
        maxBytes: Long,
    ): Pair<File, String>? {
        val name = displayName(context, uri, type)
        val dir = File(context.cacheDir, "shared_in")
        if (!dir.exists() && !dir.mkdirs()) return null
        val target = uniqueFile(dir, name)
        var complete = false
        return try {
            val input = context.contentResolver.openInputStream(uri) ?: return null
            input.use { source ->
                FileOutputStream(target).use { output ->
                    val buffer = ByteArray(64 * 1024)
                    var total = 0L
                    while (true) {
                        val read = source.read(buffer)
                        if (read <= 0) break
                        total += read
                        if (total > maxBytes) return null
                        output.write(buffer, 0, read)
                    }
                }
            }
            complete = true
            target to target.name
        } catch (error: Exception) {
            null
        } finally {
            if (!complete) target.delete()
        }
    }

    private fun displayName(context: Context, uri: Uri, type: String): String {
        var name: String? = null
        try {
            val cursor = context.contentResolver.query(uri, null, null, null, null)
            cursor?.use {
                if (it.moveToFirst()) {
                    val index = it.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (index >= 0) name = it.getString(index)
                }
            }
        } catch (error: Exception) {
            name = null
        }
        val raw = name?.trim()?.takeIf { it.isNotEmpty() } ?: "shared"
        val clean = raw.replace('/', '_').replace('\\', '_').trim().trimStart('.')
        val safe = if (clean.isEmpty()) "shared" else clean
        if (safe.contains('.')) return safe
        return safe + extensionFor(type)
    }

    private fun uniqueFile(dir: File, name: String): File {
        var candidate = File(dir, name)
        if (!candidate.exists()) return candidate
        val dot = name.lastIndexOf('.')
        val stem = if (dot <= 0) name else name.substring(0, dot)
        val ext = if (dot <= 0) "" else name.substring(dot)
        var index = 1
        while (candidate.exists() && index < 1000) {
            candidate = File(dir, "$stem ($index)$ext")
            index++
        }
        return candidate
    }

    private fun extensionFor(type: String): String = when {
        type == "image/jpeg" -> ".jpg"
        type == "image/png" -> ".png"
        type == "image/webp" -> ".webp"
        type == "image/gif" -> ".gif"
        type == "image/heic" -> ".heic"
        type == "video/mp4" -> ".mp4"
        type == "video/quicktime" -> ".mov"
        type == "audio/mp4" -> ".m4a"
        type == "audio/mpeg" -> ".mp3"
        type == "audio/ogg" -> ".ogg"
        type == "application/pdf" -> ".pdf"
        type == "text/plain" -> ".txt"
        else -> ""
    }
}

package com.abdullah.messenger

import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import androidx.core.content.FileProvider
import java.io.File
import java.io.FileOutputStream

/// حفظ الصورة/الفيديو في معرض الجهاز، ومشاركتها عبر شيت النظام.
///
/// الكود هنا مش في Dart لأن الاتنين محتاجين سياق أندرويد: MediaStore
/// للحفظ، وFileProvider + Intent للمشاركة. الملفات نفسها بتوصل من كاش
/// الميديا بتاع التطبيق (تحت filesDir)، فمساراتها مسموح بها في
/// file_paths.xml.
object MediaIo {
    private const val ALBUM = "Messenger"

    fun save(context: Context, path: String?, name: String?, mime: String?): Boolean {
        val source = path?.takeIf { it.isNotBlank() }?.let { File(it) } ?: return false
        if (!source.isFile || source.length() <= 0L) return false
        val type = mime?.takeIf { it.isNotBlank() } ?: guessMime(source.name)
        val display = displayName(name, source, type)
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                saveToMediaStore(context, source, display, type)
            } else {
                saveToPublicDir(context, source, display, type)
            }
        } catch (error: Exception) {
            false
        }
    }

    fun share(context: Context, path: String?, name: String?, mime: String?, text: String?): Boolean {
        val intent = shareIntent(context, path, name, mime, text) ?: return false
        return start(context, intent)
    }

    /// الـIntent بس، من غير startActivity: بناء FileProvider وقراءة النوع
    /// بيتعملوا بره المين ثريد، والفتح بيحصل عليه في MainActivity.
    fun shareIntent(
        context: Context,
        path: String?,
        name: String?,
        mime: String?,
        text: String?,
    ): Intent? {
        val file = path?.takeIf { it.isNotBlank() }?.let { File(it) }
        val uri = file?.let { contentUri(context, it) }
        if (uri == null || file == null) return shareTextIntent(text)
        val type = mime?.takeIf { it.isNotBlank() } ?: guessMime(file.name)
        return Intent(Intent.ACTION_SEND).apply {
            this.type = type
            putExtra(Intent.EXTRA_STREAM, uri)
            if (!text.isNullOrBlank()) putExtra(Intent.EXTRA_TEXT, text)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
    }

    fun shareText(context: Context, text: String?): Boolean {
        val intent = shareTextIntent(text) ?: return false
        return start(context, intent)
    }

    fun shareTextIntent(text: String?): Intent? {
        val body = text?.trim().orEmpty()
        if (body.isEmpty()) return null
        return Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_TEXT, body)
        }
    }

    private fun start(context: Context, intent: Intent): Boolean = try {
        context.startActivity(Intent.createChooser(intent, null))
        true
    } catch (error: Exception) {
        false
    }

    private fun contentUri(context: Context, file: File): Uri? = try {
        FileProvider.getUriForFile(context, context.packageName + ".fileprovider", file)
    } catch (error: Exception) {
        null
    }

    // أندرويد 10+: MediaStore بيكتب في المعرض من غير أي إذن تخزين.
    private enum class MediaKind { IMAGE, VIDEO, AUDIO, DOCUMENT }

    private fun kindOf(type: String): MediaKind = when {
        type.startsWith("video/") -> MediaKind.VIDEO
        type.startsWith("image/") -> MediaKind.IMAGE
        type.startsWith("audio/") -> MediaKind.AUDIO
        else -> MediaKind.DOCUMENT
    }

    private fun saveToMediaStore(
        context: Context,
        source: File,
        display: String,
        type: String,
    ): Boolean {
        // النوع مش فيديو/صورة (PDF، نص، صوت) مالوش مكان في Images: على
        // أندرويد 10+ الإدخال هناك بيترفض أو بيعمل صف بايظ. Downloads هو
        // المجموعة الصح للمستندات، وAudio للصوت.
        val kind = kindOf(type)
        val collection = when (kind) {
            MediaKind.VIDEO ->
                MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
            MediaKind.IMAGE ->
                MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
            MediaKind.AUDIO ->
                MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
            MediaKind.DOCUMENT ->
                MediaStore.Downloads.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        }
        val baseDir = when (kind) {
            MediaKind.VIDEO -> Environment.DIRECTORY_MOVIES
            MediaKind.IMAGE -> Environment.DIRECTORY_PICTURES
            MediaKind.AUDIO -> Environment.DIRECTORY_MUSIC
            MediaKind.DOCUMENT -> Environment.DIRECTORY_DOWNLOADS
        }
        val folder = "$baseDir/$ALBUM"
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, display)
            put(MediaStore.MediaColumns.MIME_TYPE, type)
            put(MediaStore.MediaColumns.RELATIVE_PATH, folder)
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }
        val resolver = context.contentResolver
        val uri = resolver.insert(collection, values) ?: return false
        return try {
            // من غير المسح هنا الصف بيفضل IS_PENDING = 1 للأبد ومش بيبان
            // في المعرض ولا بيتنضف.
            val out = resolver.openOutputStream(uri) ?: run {
                resolver.delete(uri, null, null)
                return false
            }
            out.use { stream -> source.inputStream().use { input -> input.copyTo(stream) } }
            val done = ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }
            resolver.update(uri, done, null, null)
            true
        } catch (error: Exception) {
            // ملف ناقص في المعرض أسوأ من رسالة خطأ: بنشيله.
            resolver.delete(uri, null, null)
            false
        }
    }

    // أندرويد 9 وأقدم: مجلد عام + إبلاغ المعرض، ومحتاج إذن التخزين
    // (معلن في المانيفست لحد 28 بس).
    @Suppress("DEPRECATION")
    private fun saveToPublicDir(
        context: Context,
        source: File,
        display: String,
        type: String,
    ): Boolean {
        val base = Environment.getExternalStoragePublicDirectory(
            when (kindOf(type)) {
                MediaKind.VIDEO -> Environment.DIRECTORY_MOVIES
                MediaKind.IMAGE -> Environment.DIRECTORY_PICTURES
                MediaKind.AUDIO -> Environment.DIRECTORY_MUSIC
                MediaKind.DOCUMENT -> Environment.DIRECTORY_DOWNLOADS
            },
        )
        val dir = File(base, ALBUM)
        if (!dir.exists() && !dir.mkdirs()) return false
        val target = uniqueFile(dir, display)
        try {
            FileOutputStream(target).use { stream ->
                source.inputStream().use { input -> input.copyTo(stream) }
            }
        } catch (error: Exception) {
            // نسخة ناقصة في المعرض أسوأ من رسالة خطأ: بنشيلها زي مسار
            // MediaStore بالظبط.
            try {
                if (target.exists()) target.delete()
            } catch (_: Exception) {
                // مفيش حاجة تانية نعملها
            }
            return false
        }
        MediaScannerConnection.scanFile(context, arrayOf(target.absolutePath), arrayOf(type), null)
        return true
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

    private fun displayName(name: String?, source: File, type: String): String {
        val raw = name?.trim()?.takeIf { it.isNotEmpty() } ?: source.name
        val clean = raw.replace('/', '_').replace('\\', '_').trim().trimStart('.')
        val safe = if (clean.isEmpty()) "media" else clean
        // نقطة في النص مش امتداد: «v1.0 photo» كان بياخد امتداد وهمي
        // فيضيع النوع. الامتداد = نقطة + ١–٥ حروف/أرقام في الآخر.
        val hasExtension = Regex("\\.[A-Za-z0-9]{1,5}$").containsMatchIn(safe)
        if (hasExtension) return safe
        return safe + extensionFor(type)
    }

    private fun extensionFor(type: String): String = when {
        type == "image/jpeg" -> ".jpg"
        type == "image/png" -> ".png"
        type == "image/webp" -> ".webp"
        type == "image/gif" -> ".gif"
        type == "image/heic" -> ".heic"
        type == "image/avif" -> ".avif"
        type == "video/mp4" -> ".mp4"
        type == "video/webm" -> ".webm"
        type == "video/quicktime" -> ".mov"
        type == "audio/mp4" -> ".m4a"
        type == "audio/mpeg" -> ".mp3"
        type == "audio/ogg" -> ".ogg"
        type == "application/pdf" -> ".pdf"
        type == "text/plain" -> ".txt"
        else -> ""
    }

    private fun guessMime(name: String): String {
        val dot = name.lastIndexOf('.')
        val ext = if (dot < 0) "" else name.substring(dot + 1).lowercase()
        return when (ext) {
            "jpg", "jpeg" -> "image/jpeg"
            "png" -> "image/png"
            "webp" -> "image/webp"
            "gif" -> "image/gif"
            "heic" -> "image/heic"
            "avif" -> "image/avif"
            "mp4" -> "video/mp4"
            "webm" -> "video/webm"
            "mov" -> "video/quicktime"
            "m4a" -> "audio/mp4"
            "mp3" -> "audio/mpeg"
            "ogg", "opus" -> "audio/ogg"
            "pdf" -> "application/pdf"
            "txt" -> "text/plain"
            else -> "application/octet-stream"
        }
    }
}

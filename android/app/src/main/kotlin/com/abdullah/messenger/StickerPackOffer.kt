package com.abdullah.messenger

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build

/// عرض حزمة ملصقات من تطبيق تاني: «ضيف الحزمة دي عندك».
///
/// البروتوكول اللي تطبيقات الملصقات بتستخدمه: بث (broadcast) بالأكشن
/// `com.whatsapp.intent.action.ENABLE_STICKER_PACK` ومعاه معرّف الحزمة
/// وسلطة الـContentProvider بتاع التطبيق اللي بيبعت. الرد بيرجع على البث
/// نفسه (`validation_result`) عشان التطبيق التاني يعرف إننا قبلنا.
///
/// إحنا بنقبل العرض **بس** لما يكون معاه ملف نقدر نقراه فعلاً (ملف
/// `.wastickers` على stream أو Uri). عرض من غير ملف مش بنقدر نكمّله،
/// فبنرد `false` بدل ما نقول «تمام» ونسيب المستخدم في الهوا — التطبيق
/// التاني ساعتها بيرجع لطريقة المشاركة العادية (SEND)، ودي مدعومة عندنا.
object StickerPackOffer {
    const val ACTION = "com.whatsapp.intent.action.ENABLE_STICKER_PACK"

    /// مفتاح نتيجة التحقق في البث الراجع.
    const val EXTRA_VALIDATION_RESULT = "validation_result"

    private const val EXTRA_IDENTIFIER = "sticker_pack_identifier"
    private const val EXTRA_IDENTIFIER_ALT = "sticker_pack_id"
    private const val EXTRA_NAME = "sticker_pack_name"
    private const val EXTRA_PUBLISHER = "sticker_pack_publisher"
    private const val EXTRA_AUTHORITY = "sticker_pack_authority"
    private const val EXTRA_URI = "sticker_pack_uri"

    /// نفس حد ملف الحزمة في الدارت (١٥ ميجا) — الرفض بيحصل هنا قبل القراءة.
    private const val MAX_BYTES = 15L * 1024L * 1024L

    /// معرّف الحزمة: حروف وأرقام و`_` و`-` و`.` ومسافة، لحد ١٢٨ حرف.
    /// المعرّف بيتبعت للعرض في الشاشة بس، مش بيتحفظ.
    private val identifierPattern = Regex("^[A-Za-z0-9_.\\- ]{1,128}$")

    /// العرض اللي مستني Dart. الريسيفر بيحطه، والـActivity بتاخده مرة واحدة.
    private val lock = Any()
    private var pending: Map<String, Any?>? = null

    fun takePending(): Map<String, Any?>? = synchronized(lock) {
        val offer = pending
        pending = null
        offer
    }

    fun putPending(offer: Map<String, Any?>) {
        synchronized(lock) { pending = offer }
    }

    /// بيقرا العرض من الـIntent، وبيحفظ الملف في الكاش.
    ///
    /// بيرجع null لو العرض ناقص أو مفيش ملف مقروء — وساعتها الرد بيبقى
    /// `validation_result = false`.
    fun read(context: Context, intent: Intent): Map<String, Any?>? {
        if (intent.action != ACTION) return null

        val identifier = (
            stringExtra(intent, EXTRA_IDENTIFIER)
                ?: stringExtra(intent, EXTRA_IDENTIFIER_ALT)
            )?.trim().orEmpty()
        if (!identifierPattern.matches(identifier)) return null

        val uri = payloadUri(intent) ?: return null
        // الحجم بيتفحص **قبل** النسخ لو التطبيق اللي بعت بيقول طول الملف،
        // والنسخة نفسها مسقوفة بالبايت: قبل كده كان الملف بيتنسخ كامل
        // وبعدين يترفض.
        val declared = IncomingIntent.sizeOf(context, uri)
        if (declared != null && declared > MAX_BYTES) return null
        val copied = IncomingIntent.copyToCacheCapped(
            context,
            uri,
            "application/octet-stream",
            MAX_BYTES,
        ) ?: return null

        return mapOf(
            "kind" to "sticker_pack",
            "identifier" to identifier,
            "name" to copied.second,
            "publisher" to stringExtra(intent, EXTRA_PUBLISHER)?.trim().orEmpty(),
            "authority" to stringExtra(intent, EXTRA_AUTHORITY)?.trim().orEmpty(),
            "path" to copied.first.absolutePath,
        )
    }

    /// قراءة نص من غير `getStringExtra`: الأخير بيرمي ClassCastException
    /// لو التطبيق التاني حط رقم أو أي نوع تاني مكان النص.
    internal fun stringExtra(intent: Intent, key: String): String? {
        val raw = try {
            @Suppress("DEPRECATION")
            intent.extras?.get(key)
        } catch (_: Throwable) {
            null
        } ?: return null
        return when (raw) {
            is String -> raw
            is Number, is Boolean, is CharSequence -> raw.toString()
            else -> null
        }
    }

    /// نتيجة البث الراجع: نفس المفاتيح اللي التطبيق التاني بيقراها.
    fun resultExtras(
        identifier: String?,
        valid: Boolean,
        name: String? = null,
    ): android.os.Bundle {
        val extras = android.os.Bundle()
        extras.putBoolean(EXTRA_VALIDATION_RESULT, valid)
        if (identifier != null) {
            extras.putString(EXTRA_IDENTIFIER, identifier)
            extras.putString(EXTRA_IDENTIFIER_ALT, identifier)
        }
        if (!name.isNullOrBlank()) extras.putString(EXTRA_NAME, name)
        return extras
    }

    /// الملف اللي جاي مع العرض: `sticker_pack_uri`، أو `EXTRA_STREAM`،
    /// أو `intent.data`. كلهم بيتفحصوا لأن التطبيقات مش متفقين على واحد.
    private fun payloadUri(intent: Intent): Uri? {
        val direct = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(EXTRA_URI, Uri::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra<Uri>(EXTRA_URI)
        }
        if (direct != null) return direct

        val stream = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
        }
        if (stream != null) return stream

        val data = intent.data ?: return null
        val scheme = data.scheme ?: return null
        return if (scheme == "content" || scheme == "file") data else null
    }
}

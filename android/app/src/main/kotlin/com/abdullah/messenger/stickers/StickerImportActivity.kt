package com.abdullah.messenger.stickers

import android.app.Activity
import android.content.Intent
import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.widget.Button
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import java.util.concurrent.Executors

/// نافذة إضافة حزمة ملصقات لرسايل.
///
/// ليه Activity منفصلة ومش MainActivity: تطبيقات الملصقات بتفتحنا بـ
/// startActivityForResult، وأندرويد بيبعت للمرسل RESULT_CANCELED فورًا لو
/// الـActivity اللي اتنادت launchMode بتاعها singleTask/singleTop مع
/// taskAffinity مختلف. `standard` هنا معناها العملية بتكمل للآخر.
///
/// وكمان: النافذة دي شغالة من غير ما تشغّل محرك Flutter خالص — صفر
/// اعتماديات، وبتفتح حتى لو التطبيق مقفول تمامًا.
class StickerImportActivity : Activity() {
    private val ioExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private lateinit var importer: StickerPackImporter

    private lateinit var card: LinearLayout
    private var currentPreview: PackMetadataPreview? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        importer = StickerPackImporter(applicationContext)

        val root = FrameLayout(this).apply {
            layoutDirection = View.LAYOUT_DIRECTION_RTL
            setOnClickListener { cancelAndFinish("cancelled_by_user") }
        }
        card = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            layoutDirection = View.LAYOUT_DIRECTION_RTL
            setPadding(dp(20), dp(18), dp(20), dp(20))
            background = roundRect(COLOR_CARD_BG, dp(22).toFloat(), COLOR_BORDER, dp(1))
            isClickable = true
            isFocusable = true
        }
        val lp = FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.MATCH_PARENT,
            FrameLayout.LayoutParams.WRAP_CONTENT,
            Gravity.BOTTOM,
        ).apply {
            marginStart = dp(12)
            marginEnd = dp(12)
            bottomMargin = dp(20)
        }
        root.addView(card, lp)
        setContentView(root)

        dispatchIntent(intent)
    }

    override fun onDestroy() {
        ioExecutor.shutdownNow()
        super.onDestroy()
    }

    @Deprecated("السلوك القديم هو المطلوب: رجوع = إلغاء برد واضح للمرسل")
    override fun onBackPressed() {
        cancelAndFinish("cancelled_by_user")
    }

    private fun dispatchIntent(i: Intent?) {
        if (i == null) {
            showErrorAndFinishOption(StickerImportError.InvalidIntent("Null intent"))
            return
        }
        when (i.action) {
            ACTION_ENABLE_STICKER_PACK -> handleEnableStickerPack(i)
            Intent.ACTION_VIEW -> handleZipView(i.data)
            Intent.ACTION_SEND -> handleSendSingle(i)
            Intent.ACTION_SEND_MULTIPLE -> handleSendMultiple(i)
            else -> showErrorAndFinishOption(
                StickerImportError.InvalidIntent("Unsupported action: ${i.action}")
            )
        }
    }

    private fun handleEnableStickerPack(i: Intent) {
        // المعرّف بييجي باسمين في التطبيقات المختلفة؛ واتساب نفسه بيستخدم
        // sticker_pack_identifier، وغيرها sticker_pack_id.
        val packId = (i.getStringExtra(EXTRA_PACK_ID)
            ?: i.getStringExtra(EXTRA_PACK_IDENTIFIER)).orEmpty()
        val authority = i.getStringExtra(EXTRA_PACK_AUTHORITY).orEmpty()
        val packName = i.getStringExtra(EXTRA_PACK_NAME)

        showLoading("بقرا حزمة الملصقات…")
        ioExecutor.execute {
            val res = importer.fetchPreviewFromProvider(authority, packId, packName)
            mainHandler.post {
                if (isFinishing || isDestroyed) return@post
                when (res) {
                    is FetchResult.Ok -> {
                        currentPreview = res.value
                        showPreview(res.value)
                    }
                    is FetchResult.Err -> showErrorAndFinishOption(res.error)
                }
            }
        }
    }

    private fun handleZipView(uri: Uri?) {
        if (uri == null) {
            showErrorAndFinishOption(StickerImportError.InvalidIntent("Missing archive URI"))
            return
        }
        showLoading("بستورد ملف الملصقات…")
        ioExecutor.execute {
            val res = importer.importFromWastickersZip(uri, uri.lastPathSegment)
            mainHandler.post { handleCommitResult(res) }
        }
    }

    private fun handleSendSingle(i: Intent) {
        val uri = i.compatParcelableUri(Intent.EXTRA_STREAM)
        if (uri == null) {
            showErrorAndFinishOption(StickerImportError.InvalidIntent("Missing stream URI"))
            return
        }
        showLoading("بضيف الملصق لرسايل…")
        ioExecutor.execute {
            val mime = contentResolver.getType(uri).orEmpty()
            val res = if (mime.contains("zip") || uri.toString().endsWith(".wastickers", true)) {
                importer.importFromWastickersZip(uri, uri.lastPathSegment)
            } else {
                importer.importFromWebpUris(listOf(uri))
            }
            mainHandler.post { handleCommitResult(res) }
        }
    }

    private fun handleSendMultiple(i: Intent) {
        val uris = i.compatParcelableUriList(Intent.EXTRA_STREAM)
        if (uris.isEmpty()) {
            showErrorAndFinishOption(StickerImportError.InvalidIntent("No URIs shared"))
            return
        }
        showLoading("بضيف ${uris.size} ملصق لرسايل…")
        ioExecutor.execute {
            val res = importer.importFromWebpUris(uris)
            mainHandler.post { handleCommitResult(res) }
        }
    }

    private fun onConfirmAdd() {
        val preview = currentPreview ?: return
        showLoading("بحفظ «${preview.name}»…")
        ioExecutor.execute {
            val res = importer.commitImportFromProvider(preview)
            mainHandler.post { handleCommitResult(res) }
        }
    }

    private fun handleCommitResult(res: FetchResult<StoredStickerPack>) {
        if (isFinishing || isDestroyed) return
        when (res) {
            is FetchResult.Ok -> {
                // الرد للمرسل بيتحط قبل أي حاجة: تطبيق الملصقات بيقفل
                // الانتظار بمجرد ما العملية تخلص.
                setResult(Activity.RESULT_OK, Intent().putExtra(EXTRA_PACK_KEY, res.value.packKey))
                StickerBridgeChannel.notifyPacksChanged()
                showSuccess(res.value)
            }
            is FetchResult.Err -> showErrorAndFinishOption(res.error)
        }
    }

    // --- الواجهة (من غير أي مكتبة خارجية) ---

    private fun showLoading(message: String) {
        card.removeAllViews()
        val row = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(0, dp(10), 0, dp(10))
        }
        row.addView(ProgressBar(this), LinearLayout.LayoutParams(dp(28), dp(28)))
        row.addView(
            TextView(this).apply {
                text = message
                setTextColor(COLOR_TEXT_PRIMARY)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f)
                setPadding(dp(14), 0, 0, 0)
            }
        )
        card.addView(row)
    }

    private fun showPreview(p: PackMetadataPreview) {
        card.removeAllViews()

        val header = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        val iconView = ImageView(this).apply {
            scaleType = ImageView.ScaleType.FIT_CENTER
            background = roundRect(COLOR_TRACK_BG, dp(14).toFloat(), COLOR_BORDER, dp(1))
            setPadding(dp(8), dp(8), dp(8), dp(8))
        }
        p.trayIconPreviewBytes?.let { bytes ->
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size)?.let(iconView::setImageBitmap)
        }
        header.addView(iconView, LinearLayout.LayoutParams(dp(64), dp(64)))

        val meta = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(14), 0, 0, 0)
        }
        meta.addView(TextView(this).apply {
            text = p.name
            setTextColor(COLOR_TEXT_PRIMARY)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 18f)
            setTypeface(typeface, Typeface.BOLD)
            maxLines = 1
        })
        meta.addView(TextView(this).apply {
            val animLabel = if (p.isAnimated) " • متحركة" else ""
            text = "${p.publisher} • ${p.stickerEntries.size} ملصق$animLabel"
            setTextColor(COLOR_TEXT_SECONDARY)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
            setPadding(0, dp(3), 0, 0)
        })
        if (p.isSameVersion || p.isUpdate) {
            meta.addView(TextView(this).apply {
                text = if (p.isSameVersion) {
                    "الحزمة دي مضافة عندك بالفعل"
                } else {
                    "في تحديث جديد للحزمة دي"
                }
                setTextColor(COLOR_MINT_TEXT)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 12.5f)
                setPadding(0, dp(4), 0, 0)
            })
        }
        header.addView(meta, LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f))
        card.addView(header)

        val buttons = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            setPadding(0, dp(20), 0, 0)
        }
        val primaryLabel = when {
            p.isUpdate -> "تحديث في رسايل"
            p.isSameVersion -> "إعادة الإضافة"
            else -> "ضيفها لرسايل"
        }
        val addBtn = buildButton(primaryLabel, COLOR_ACCENT_SOLID, COLOR_ON_ACCENT, null) {
            onConfirmAdd()
        }
        val cancelBtn = buildButton("إلغاء", COLOR_TRACK_BG, COLOR_TEXT_PRIMARY, COLOR_BORDER) {
            cancelAndFinish("cancelled_by_user")
        }
        buttons.addView(addBtn, LinearLayout.LayoutParams(0, dp(48), 0.68f))
        buttons.addView(View(this), LinearLayout.LayoutParams(dp(10), 1))
        buttons.addView(cancelBtn, LinearLayout.LayoutParams(0, dp(48), 0.32f))
        card.addView(buttons)
    }

    private fun showSuccess(pack: StoredStickerPack) {
        card.removeAllViews()
        card.addView(TextView(this).apply {
            text = "اتضافت «${pack.name}» في رسايل"
            setTextColor(COLOR_MINT_TEXT)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 17f)
            setTypeface(typeface, Typeface.BOLD)
        })
        card.addView(TextView(this).apply {
            text = "اتحفظت ${pack.stickerCount} ملصق على جهازك، وهتلاقيها في قائمة الملصقات جوه أي شات."
            setTextColor(COLOR_TEXT_SECONDARY)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 13.5f)
            setPadding(0, dp(6), 0, dp(16))
        })

        val buttons = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }
        val doneBtn = buildButton("تمام", COLOR_ACCENT_SOLID, COLOR_ON_ACCENT, null) { finish() }
        val openBtn = buildButton("افتح رسايل", COLOR_TRACK_BG, COLOR_TEXT_PRIMARY, COLOR_BORDER) {
            packageManager.getLaunchIntentForPackage(packageName)?.let { launch ->
                launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                startActivity(launch)
            }
            finish()
        }
        buttons.addView(doneBtn, LinearLayout.LayoutParams(0, dp(48), 0.55f))
        buttons.addView(View(this), LinearLayout.LayoutParams(dp(10), 1))
        buttons.addView(openBtn, LinearLayout.LayoutParams(0, dp(48), 0.45f))
        card.addView(buttons)

        // تطبيق الملصقات مستني الرد: بنقفل بعد ما المستخدم يشوف التأكيد،
        // بدل ما يفضل معلّق لحد ما يدوس زرار.
        mainHandler.postDelayed({ if (!isFinishing && !isDestroyed) finish() }, SUCCESS_LINGER_MS)
    }

    private fun showErrorAndFinishOption(err: StickerImportError) {
        card.removeAllViews()
        card.addView(TextView(this).apply {
            text = "معرفناش نضيف الحزمة"
            setTextColor(COLOR_ERROR)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 17f)
            setTypeface(typeface, Typeface.BOLD)
        })
        card.addView(TextView(this).apply {
            text = err.userMessageAr
            setTextColor(COLOR_TEXT_SECONDARY)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 13.5f)
            setPadding(0, dp(6), 0, dp(16))
        })
        val closeBtn = buildButton("إغلاق", COLOR_TRACK_BG, COLOR_TEXT_PRIMARY, COLOR_BORDER) {
            cancelAndFinish("${err.code}: ${err.techMessage}")
        }
        card.addView(
            closeBtn,
            LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, dp(48)),
        )
    }

    private fun cancelAndFinish(validationError: String) {
        val data = Intent().putExtra(EXTRA_VALIDATION_ERROR, validationError)
        setResult(Activity.RESULT_CANCELED, data)
        finish()
    }

    private fun buildButton(
        label: String,
        bgColor: Int,
        textColor: Int,
        strokeColor: Int?,
        onClick: () -> Unit,
    ): Button = Button(this).apply {
        text = label
        isAllCaps = false
        setTextColor(textColor)
        setTextSize(TypedValue.COMPLEX_UNIT_SP, 14.5f)
        setTypeface(typeface, Typeface.BOLD)
        background = roundRect(bgColor, dp(12).toFloat(), strokeColor, if (strokeColor != null) dp(1) else 0)
        setOnClickListener { onClick() }
    }

    private fun roundRect(fill: Int, radius: Float, stroke: Int?, strokeWidth: Int): GradientDrawable =
        GradientDrawable().apply {
            shape = GradientDrawable.RECTANGLE
            cornerRadius = radius
            setColor(fill)
            if (stroke != null && strokeWidth > 0) setStroke(strokeWidth, stroke)
        }

    private fun dp(v: Int): Int =
        TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v.toFloat(), resources.displayMetrics).toInt()

    @Suppress("DEPRECATION")
    private fun Intent.compatParcelableUri(key: String): Uri? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            getParcelableExtra(key, Uri::class.java)
        } else {
            getParcelableExtra(key)
        }

    @Suppress("DEPRECATION")
    private fun Intent.compatParcelableUriList(key: String): List<Uri> =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            getParcelableArrayListExtra(key, Uri::class.java).orEmpty()
        } else {
            getParcelableArrayListExtra<Uri>(key).orEmpty()
        }

    companion object {
        const val ACTION_ENABLE_STICKER_PACK = "com.whatsapp.intent.action.ENABLE_STICKER_PACK"
        const val EXTRA_PACK_ID = "sticker_pack_id"
        const val EXTRA_PACK_IDENTIFIER = "sticker_pack_identifier"
        const val EXTRA_PACK_AUTHORITY = "sticker_pack_authority"
        const val EXTRA_PACK_NAME = "sticker_pack_name"
        const val EXTRA_PACK_KEY = "sticker_pack_key"
        const val EXTRA_VALIDATION_ERROR = "validation_error"

        private const val SUCCESS_LINGER_MS = 3000L

        // هوية «رسايل»: نفس ألوان التطبيق (التباين 4.81:1 على الزر الأخضر).
        private val COLOR_CARD_BG = Color.parseColor("#141A1E")
        private val COLOR_TRACK_BG = Color.parseColor("#1D262B")
        private val COLOR_BORDER = Color.parseColor("#263138")
        private val COLOR_TEXT_PRIMARY = Color.parseColor("#E9EDEF")
        private val COLOR_TEXT_SECONDARY = Color.parseColor("#9BA9B1")
        private val COLOR_ACCENT_SOLID = Color.parseColor("#118348")
        private val COLOR_ON_ACCENT = Color.parseColor("#FFFFFF")
        private val COLOR_MINT_TEXT = Color.parseColor("#7FE0A9")
        private val COLOR_ERROR = Color.parseColor("#F28B82")
    }
}

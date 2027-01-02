package com.abdullah.messenger.stickers

import android.app.Activity
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.widget.Button
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast
import java.util.concurrent.Executors

/// نافذة إضافة حزمة ملصقات لـKokly.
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
        // كل حاجة من أول السطر ده لآخر onCreate جوّه try: أي استثناء قبل
        // ما الكارت يترسم (فتح مجلد الملفات، بناء قاعدة البيانات، بناء
        // الواجهة، أو بيانات الـIntent) كان بيقفل التطبيق قبل ما يظهر أي
        // حاجة على الشاشة — وده أسوأ نوع عيب لأن مفيش أثر يتشخّص.
        try {
            buildAndDispatch()
        } catch (error: Throwable) {
            Log.e(TAG, "sticker import screen failed to start", error)
            crashSafeFinish(error)
        }
    }

    private fun buildAndDispatch() {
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

        // أي استثناء هنا كان بيقتل التطبيق قبل ما أي واجهة تظهر (ده اللي
        // بيطلّع «التطبيق توقف» من غير أي تفسير). بقى بيتحوّل لكارت خطأ
        // فيه نوع الاستثناء ونصه، فلو حصل تاني السبب يبقى في لقطة واحدة.
        try {
            dispatchIntent(intent)
        } catch (error: Throwable) {
            Log.e(TAG, "sticker import intent failed", error)
            runCatching {
                showErrorAndFinishOption(StickerImportError.InvalidIntent(describe(error)))
            }
        }
    }

    /// آخر خط دفاع: الكارت بيترسم **ويفضل** لحد ما المستخدم يقفله.
    ///
    /// قبل كده كان بينادي `cancelAndFinish` (اللي جواها `finish()`) في نفس
    /// اللحظة، فالكارت كان بيلمع ويختفي — أسوأ من مفيش كارت خالص، لأن
    /// المستخدم مش بيلحق يقرأ نص الاستثناء ولا يبعته.
    ///
    /// الرد للمرسل (`RESULT_CANCELED`) بيتبعت لما المستخدم يدوس «إغلاق»؛
    /// ولو الكارت نفسه فشل يترسم، بنرد على طول عشان التطبيق التاني ما يعلّقش.
    private fun crashSafeFinish(error: Throwable) {
        val detail = fullErrorText(error)
        runCatching {
            val fallback = FrameLayout(this)
            val scroll = ScrollView(this)
            val box = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                layoutDirection = View.LAYOUT_DIRECTION_RTL
                setPadding(dp(20), dp(18), dp(20), dp(20))
                background = roundRect(COLOR_CARD_BG, dp(22).toFloat(), COLOR_BORDER, dp(1))
            }
            box.addView(TextView(this).apply {
                text = "معرفناش نفتح شاشة إضافة الحزمة"
                setTextColor(COLOR_ERROR)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 18f)
                setTypeface(typeface, Typeface.BOLD)
            })
            // النص كامل وقابل للتحديد، والكارت بيتسكرول لو طويل.
            box.addView(TextView(this).apply {
                text = detail
                setTextColor(COLOR_TEXT_SECONDARY)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
                setTextIsSelectable(true)
                setPadding(0, dp(8), 0, dp(16))
            })
            box.addView(
                buildButton("انسخ الخطأ", COLOR_TRACK_BG, COLOR_TEXT_PRIMARY, COLOR_BORDER) {
                    copyErrorToClipboard(detail)
                },
                LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, dp(48)),
            )
            box.addView(
                buildButton("إغلاق", COLOR_TRACK_BG, COLOR_TEXT_PRIMARY, COLOR_BORDER) {
                    cancelAndFinish("startup_failed: ${describe(error)}")
                },
                LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, dp(48)).apply {
                    topMargin = dp(8)
                },
            )
            scroll.addView(box)
            // سقف ٦٠٪ من الشاشة: الكارت بيسكرول جواه لو النص طويل، وما
            // بيتقصّش من فوق لما يكون أطول من الشاشة.
            val maxCardHeight = (resources.displayMetrics.heightPixels * 0.6f).toInt()
            fallback.addView(
                scroll,
                FrameLayout.LayoutParams(
                    FrameLayout.LayoutParams.MATCH_PARENT,
                    maxCardHeight,
                    Gravity.BOTTOM,
                ).apply {
                    marginStart = dp(12)
                    marginEnd = dp(12)
                    bottomMargin = dp(20)
                },
            )
            setContentView(fallback)
        }.onFailure {
            // الكارت نفسه ما اترسمش: لازم نرد على المرسل بدل ما نعلّقه.
            runCatching { cancelAndFinish("startup_failed: ${describe(error)}") }
                .onFailure { finish() }
        }
    }

    /// نوع الاستثناء + نصه + أول ٦ سطور من الستاك — النص اللي بيتعرض في
    /// الكارت وبيتنسخ بزر «انسخ الخطأ».
    private fun fullErrorText(error: Throwable): String {
        val head = "${error::class.java.name}: ${error.message.orEmpty()}".trim()
        val frames = error.stackTrace
            .take(6)
            .joinToString("\n") { "    at $it" }
        return if (frames.isEmpty()) head else "$head\n$frames"
    }

    /// بينسخ نص الخطأ كامل للحافظة. الفشل بيتبلع: النسخ رفاهية، مش شرط
    /// لإن الكارت يظهر.
    private fun copyErrorToClipboard(text: String) {
        runCatching {
            val manager = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
            manager.setPrimaryClip(ClipData.newPlainText("Kokly sticker import error", text))
            Toast.makeText(this, "اتنسخ", Toast.LENGTH_SHORT).show()
        }
    }

    override fun onDestroy() {
        runCatching { ioExecutor.shutdownNow() }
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
        val packId = (stringExtra(i, EXTRA_PACK_ID)
            ?: stringExtra(i, EXTRA_PACK_IDENTIFIER)).orEmpty()
        val authority = stringExtra(i, EXTRA_PACK_AUTHORITY).orEmpty()
        val packName = stringExtra(i, EXTRA_PACK_NAME)

        showLoading("بقرا حزمة الملصقات…")
        ioExecutor.execute {
            // الخيط ده كان ممكن يموت باستثناء غير ملتقط (فتح قاعدة
            // البيانات مثلًا)، والاستثناء ده بيقتل العملية كلها برضه.
            val res = try {
                importer.fetchPreviewFromProvider(authority, packId, packName)
            } catch (error: Throwable) {
                Log.e(TAG, "sticker preview failed", error)
                FetchResult.Err(StickerImportError.IoFailure(describe(error)))
            }
            mainHandler.post {
                if (isFinishing || isDestroyed) return@post
                when (res) {
                    is FetchResult.Ok -> {
                        currentPreview = res.value
                        guardUi { showPreview(res.value) }
                    }
                    is FetchResult.Err -> {
                        val fallback = payloadUri(i)
                        if (fallback != null && res.error is StickerImportError.SecurityBlocked) {
                            // المصدر رفض القراءة، بس مع الـIntent نفسه فيه ملف
                            // مقروء: نستورده بدل ما نرفض حزمة المستخدم بعتها بنفسه.
                            importPayloadFallback(fallback, res.error)
                        } else {
                            guardUi { showErrorAndFinishOption(res.error) }
                        }
                    }
                }
            }
        }
    }

    /// ملف جاي مع نفس الـIntent.
    ///
    /// بعض التطبيقات بتبعت الحزمة كملف مع grant قراءة بدل ما تسيبنا نقرا
    /// من الـprovider بتاعها. قبل كده كنا بنتجاهل الملف ونروح للـprovider
    /// على طول، فلما الـprovider يرفض كنا نقول للمستخدم «صدّرها
    /// `.wastickers` وابعتها» — وهو أصلاً بعتها.
    private fun payloadUri(i: Intent): Uri? {
        val stream = i.compatParcelableUri(Intent.EXTRA_STREAM)
        if (stream != null) return stream
        val declared = stringExtra(i, "sticker_pack_uri")?.trim().orEmpty()
        if (declared.isNotEmpty()) {
            val parsed = runCatching { Uri.parse(declared) }.getOrNull()
            if (parsed != null && (parsed.scheme == "content" || parsed.scheme == "file")) return parsed
        }
        // الـclipData قناة تالتة للـgrant: التطبيقات اللي بتحط الملف في
        // clip بدل EXTRA_STREAM بتدي grant على الـURI اللي جواه، وده كان
        // الضايع علينا — كنا بنقرا data وEXTRA_STREAM وبس.
        val clip = i.clipData
        if (clip != null) {
            for (index in 0 until clip.itemCount) {
                val itemUri = clip.getItemAt(index).uri ?: continue
                if (itemUri.scheme == "content" || itemUri.scheme == "file") return itemUri
            }
        }
        val data = i.data ?: return null
        return if (data.scheme == "content" || data.scheme == "file") data else null
    }

    /// يحاول يستورد الملف اللي جاي مع العرض. لو فشل، بيرجّع خطأ المصدر
    /// الأصلي — مش خطأ الملف — عشان الرسالة تفضل عن السبب الحقيقي.
    private fun importPayloadFallback(uri: Uri, original: StickerImportError) {
        showLoading("بستورد ملف الحزمة…")
        ioExecutor.execute {
            val res = try {
                importer.importFromWastickersZip(uri, uri.lastPathSegment)
            } catch (error: Throwable) {
                Log.e(TAG, "sticker payload fallback failed", error)
                FetchResult.Err(StickerImportError.IoFailure(describe(error)))
            }
            mainHandler.post {
                if (isFinishing || isDestroyed) return@post
                when (res) {
                    is FetchResult.Ok -> handleCommitResult(res)
                    is FetchResult.Err -> guardUi { showErrorAndFinishOption(original) }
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
            val res = try {
                importer.importFromWastickersZip(uri, uri.lastPathSegment)
            } catch (error: Throwable) {
                Log.e(TAG, "sticker zip import failed", error)
                FetchResult.Err(StickerImportError.IoFailure(describe(error)))
            }
            mainHandler.post { handleCommitResult(res) }
        }
    }

    private fun handleSendSingle(i: Intent) {
        val uri = i.compatParcelableUri(Intent.EXTRA_STREAM)
        if (uri == null) {
            showErrorAndFinishOption(StickerImportError.InvalidIntent("Missing stream URI"))
            return
        }
        showLoading("بضيف الملصق لـKokly…")
        ioExecutor.execute {
            val res = try {
                val mime = contentResolver.getType(uri).orEmpty()
                if (mime.contains("zip") || uri.toString().endsWith(".wastickers", true)) {
                    importer.importFromWastickersZip(uri, uri.lastPathSegment)
                } else {
                    importer.importFromWebpUris(listOf(uri))
                }
            } catch (error: Throwable) {
                Log.e(TAG, "sticker share import failed", error)
                FetchResult.Err(StickerImportError.IoFailure(describe(error)))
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
        showLoading("بضيف ${uris.size} ملصق لـKokly…")
        ioExecutor.execute {
            val res = try {
                importer.importFromWebpUris(uris)
            } catch (error: Throwable) {
                Log.e(TAG, "sticker multi import failed", error)
                FetchResult.Err(StickerImportError.IoFailure(describe(error)))
            }
            mainHandler.post { handleCommitResult(res) }
        }
    }

    private fun onConfirmAdd() {
        val preview = currentPreview ?: return
        showLoading("بحفظ «${preview.name}»…")
        ioExecutor.execute {
            val res = try {
                importer.commitImportFromProvider(preview)
            } catch (error: Throwable) {
                Log.e(TAG, "sticker commit failed", error)
                FetchResult.Err(StickerImportError.IoFailure(describe(error)))
            }
            mainHandler.post { handleCommitResult(res) }
        }
    }

    private fun handleCommitResult(res: FetchResult<StoredStickerPack>) {
        if (isFinishing || isDestroyed) return
        when (res) {
            is FetchResult.Ok -> {
                // الرد للمرسل بيتحط قبل أي حاجة: تطبيق الملصقات بيقفل
                // الانتظار بمجرد ما العملية تخلص.
                setResult(Activity.RESULT_OK, successResult(res.value))
                StickerBridgeChannel.notifyPacksChanged()
                guardUi { showSuccess(res.value) }
            }
            is FetchResult.Err -> guardUi { showErrorAndFinishOption(res.error) }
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
            runCatching { decodeCapped(bytes) }.getOrNull()?.let(iconView::setImageBitmap)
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
            p.isUpdate -> "تحديث في Kokly"
            p.isSameVersion -> "إعادة الإضافة"
            else -> "ضيفها لـKokly"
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
            text = "اتضافت «${pack.name}» في Kokly"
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
        val openBtn = buildButton("افتح Kokly", COLOR_TRACK_BG, COLOR_TEXT_PRIMARY, COLOR_BORDER) {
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
            setPadding(0, dp(6), 0, dp(6))
        })
        // Technical details help diagnose ordinary import failures, but a
        // permission denial includes another app's provider/URI internals.
        // Keep that detail in the error object for diagnostics, not on screen.
        if (err.showTechnicalDetailsToUser && err.techMessage.isNotBlank()) {
            card.addView(TextView(this).apply {
                text = err.techMessage
                setTextColor(COLOR_TEXT_SECONDARY)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 11.5f)
                setPadding(0, 0, 0, dp(14))
                setTextIsSelectable(true)
            })
        }
        // المستخدم بيعيد المحاولة بنفس الحزمة وهو مش عارف إن المتحرك مش مدعوم.
        // سطر واحد يوقفه قبل ما يضيّع وقته تاني.
        if (err is StickerImportError.SecurityBlocked) {
            card.addView(TextView(this).apply {
                text = "الملصقات المتحركة مش مدعومة بعد."
                setTextColor(COLOR_TEXT_SECONDARY)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
                setPadding(0, dp(2), 0, 0)
            })
        }
        // رفض الصلاحية مش بنعرض تفاصيله على الشاشة (فيها مسارات provider
        // تابع لتطبيق تاني)، بس لازم نقدر نوصلها للتشخيص. زرار نسخ صريح
        // بدل ما التفاصيل تفضل حبيسة اللوج — من غيرها أي رفض بيتحوّل لتخمين.
        if (!err.showTechnicalDetailsToUser && err.techMessage.isNotBlank()) {
            card.addView(
                buildButton("انسخ تفاصيل الرفض", COLOR_TRACK_BG, COLOR_TEXT_SECONDARY, COLOR_BORDER) {
                    copyErrorToClipboard("${err.code}: ${err.techMessage}")
                },
                LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, dp(44)).apply {
                    topMargin = dp(4)
                    bottomMargin = dp(8)
                },
            )
        }
        val closeBtn = buildButton("إغلاق", COLOR_TRACK_BG, COLOR_TEXT_PRIMARY, COLOR_BORDER) {
            cancelAndFinish(err.validationErrorForSender)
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

    /// رد النجاح بالشكل اللي بروتوكول حزم الملصقات بيقوله.
    ///
    /// من غير `validation_result=true` التطبيق اللي بعت بيفتكر إننا
    /// رفضنا الحزمة (وده كان بيخلي «ADD TO WHATSAPP» يبان فاشل عند
    /// المستخدم حتى لو الحزمة اتحفظت عندنا فعلًا).
    private fun successResult(pack: StoredStickerPack): Intent = Intent().apply {
        putExtra(EXTRA_VALIDATION_RESULT, true)
        putExtra(EXTRA_PACK_ID, pack.externalPackId)
        putExtra(EXTRA_PACK_IDENTIFIER, pack.externalPackId)
        putExtra(EXTRA_PACK_NAME, pack.name)
        putExtra(EXTRA_PACK_KEY, pack.packKey)
        putExtra(EXTRA_OPEN_PACK_KEY, pack.packKey)
    }

    /// قراءة نص من الـIntent من غير ما نقع.
    ///
    /// `getStringExtra` بيعمل cast لـString وبيرمي `ClassCastException`
    /// لو التطبيق التاني حط رقم أو أي نوع تاني — وده كان بيحصل جوه
    /// `onCreate` قبل أي واجهة، يعني التطبيق كان بيقفل من غير أي تفسير.
    @Suppress("DEPRECATION")
    private fun stringExtra(intent: Intent, key: String): String? {
        val raw = try {
            intent.extras?.get(key)
        } catch (error: Throwable) {
            // extras نفسها ممكن تكون مش قابلة للفك (BadParcelableException)
            Log.e(TAG, "unreadable intent extra: $key", error)
            null
        } ?: return null
        return when (raw) {
            is String -> raw
            is Number, is Boolean, is CharSequence -> raw.toString()
            else -> null
        }
    }

    /// نوع الاستثناء ونصه وأول سطر من الستاك — اللي بيظهر للمستخدم
    /// في الكارت. من غيره أي خطأ تاني محتاج لوج من الكمبيوتر عشان نعرفه.
    private fun describe(error: Throwable): String {
        val where = error.stackTrace.firstOrNull()?.let {
            " @${it.className}.${it.methodName}:${it.lineNumber}"
        }.orEmpty()
        val text = "${error::class.java.simpleName}: ${error.message.orEmpty()}$where".trim()
        return if (text.length > 300) text.take(300) else text
    }

    /// أي استثناء في رسم الكارت بيتحوّل لكارت خطأ بدل ما العملية تقع.
    private fun guardUi(block: () -> Unit) {
        try {
            block()
        } catch (error: Throwable) {
            Log.e(TAG, "sticker import ui failed", error)
            runCatching {
                card.removeAllViews()
                card.addView(TextView(this).apply {
                    text = "حصل خطأ وأنا بعرض الحزمة\n${describe(error)}"
                    setTextColor(COLOR_ERROR)
                    setTextSize(TypedValue.COMPLEX_UNIT_SP, 13.5f)
                    setTextIsSelectable(true)
                })
            }
        }
    }

    /// فك أيقونة الحزمة بحد أقصى [maxSide] بكسل.
    ///
    /// الأيقونة بتيجي من تطبيق تاني: صورة ضخمة كانت بتفك لمئات الميجا
    /// وتقتل العملية بـOutOfMemoryError قبل ما أي حاجة تظهر.
    private fun decodeCapped(bytes: ByteArray, maxSide: Int = 256): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
        var sample = 1
        while (bounds.outWidth / sample > maxSide || bounds.outHeight / sample > maxSide) {
            sample *= 2
        }
        val options = BitmapFactory.Options().apply { inSampleSize = sample }
        return BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options)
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
        const val EXTRA_OPEN_PACK_KEY = "open_sticker_pack_key"
        const val EXTRA_VALIDATION_RESULT = "validation_result"
        const val EXTRA_VALIDATION_ERROR = "validation_error"

        private const val TAG = "StickerImport"

        private const val SUCCESS_LINGER_MS = 3000L

        // هوية «Kokly»: نفس ألوان التطبيق (التباين 4.81:1 على الزر الأخضر).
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

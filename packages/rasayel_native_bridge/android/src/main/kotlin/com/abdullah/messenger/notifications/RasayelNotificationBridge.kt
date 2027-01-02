package com.abdullah.messenger.notifications

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.Rect
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.app.Person
import androidx.core.app.RemoteInput
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

/// جسر الإشعارات الأصلي: كارت MessagingStyle مجمّع لكل محادثة، رد مباشر من
/// شاشة القفل، مسح الإشعار لما الرسالة تتشال، طابور تسليم مضمون (at-least-once)
/// للردود اللي بتتكتب والتطبيق مقفول، وتبديل أيقونة التطبيق عن بُعد.
///
/// ليه Kotlin أصلي مش مكتبة: مفيش أي باكدج زيادة على حجم الـAPK، وسجل آخر
/// رسائل كل محادثة بيتحفظ على الجهاز عشان الكارت يعرض المحادثة الأخيرة مش
/// رسالة واحدة بتتمسح.
///
/// كل الأرقام اللي هنا (عدد الرسائل المحفوظة، مقاس الصورة، معرف الملخّص)
/// ثوابت بالاسم تحت — زي قاعدة design_tokens في Flutter: مفيش رقم سايب في
/// وسط الكود.
object RasayelNotificationBridge : MethodChannel.MethodCallHandler {

    const val METHOD_CHANNEL = "rasayel/native_bridge"

    // ===== القنوات =====
    // الاسم فيه إصدار (v1): أندرويد بيثبّت إعدادات القناة أول ما تتعمل، وأي
    // تغيير في الأهمية أو الصوت بعد كده بيتجاهله النظام. التغيير = قناة جديدة
    // بإصدار جديد، والقناة القديمة بتتشال لما الإصدار القديم يخرج من الخدمة.
    const val CHANNEL_DIRECT = "direct_messages_v1"
    const val CHANNEL_GROUPS = "group_messages_v1"
    const val CHANNEL_CALLS = "calls_v1"
    const val CHANNEL_REACTIONS = "reactions_v1"
    const val CHANNEL_UPLOAD = "media_upload_v1"
    const val CHANNEL_ANNOUNCEMENTS = "announcements_v1"

    // مصفوفة الصوت/الاهتزاز: القناة هي اللي بتحدد الصوت والاهتزاز في
    // أندرويد ٨+، فكل تركيبة ليها قناة. الأسماء فيها v1 لنفس سبب الباقي:
    // إعدادات القناة بتتثبّت أول ما تتعمل.
    const val CHANNEL_SOUND_VIBRATE = "messages_sound_vibrate_v1"
    const val CHANNEL_SOUND = "messages_sound_v1"
    const val CHANNEL_VIBRATE = "messages_vibrate_v1"
    const val CHANNEL_SILENT = "messages_silent_v1"

    /// «باهت»: بيوصل الدرج من غير نافذة فوق الشاشة (IMPORTANCE_LOW).
    const val CHANNEL_QUIET = "messages_quiet_v1"

    // ===== الأكشنات والحمولات =====
    // مبنية على اسم الباكدج الفعلي: البث بييجي من برّه التطبيق (النظام)،
    // فالأكشن لازم يكون فريد على الجهاز.
    const val ACTION_INLINE_REPLY = "com.abdullah.messenger.ACTION_INLINE_REPLY"
    const val ACTION_MARK_READ = "com.abdullah.messenger.ACTION_MARK_READ"
    const val ACTION_MUTE_CHAT = "com.abdullah.messenger.ACTION_MUTE_CHAT"

    const val KEY_REPLY_TEXT = "key_rasayel_inline_reply"
    const val EXTRA_CHAT_ID = "extra_chat_id"
    const val EXTRA_OWNER_ID = "extra_owner_id"
    const val EXTRA_CHAT_TITLE = "extra_chat_title"
    const val EXTRA_MESSAGE_ID = "extra_message_id"
    const val EXTRA_CHANNEL_ID = "extra_channel_id"
    const val EXTRA_IS_GROUP = "extra_is_group"

    // ===== الحدود =====
    /// آخر ٨ رسائل لكل محادثة: الكارت بيعرض المحادثة الأخيرة مش سجل كامل،
    /// والتخزين على الجهاز مايكبرش مع كل رسالة.
    private const val MAX_HISTORY_PER_CHAT = 8

    /// أقصى مقاس لصورة المرسل في الكارت (البكسل) — أكبر من كده مش بيبان
    /// أحسن، وبياكل ذاكرة في عملية الإشعار.
    private const val MAX_AVATAR_PX = 192

    /// حد نص الرسالة، **نفس** `kMaxMessageChars` في
    /// `lib/data/message_limits.dart` (قيد `messages_content_len` على
    /// الجدول: ٤٠٠٠ حرف). الرد المباشر من الإشعار مكانش بيفحصه أصلًا،
    /// فكان بيدخل الطابور والسيرفر يرفضه بقيد check ورسالة غامضة.
    const val MAX_REPLY_CHARS = 4000

    /// معرف إشعار الملخّص. ثابت وبره نطاق معرّفات المحادثات (اللي بتتحسب من
    /// النص) عشان ما يتصادمش معاها.
    private const val SUMMARY_NOTIFICATION_ID = 900001

    /// مجموعة الإشعارات: كل المحادثات في مجموعة واحدة بملخّص واحد.
    private const val GROUP_MESSAGES = "messages"
    private const val LEGACY_CARD_ID = 0
    private const val LEGACY_SUMMARY_TAG = "msg_summary"
    private const val LEGACY_SUMMARY_ID = 1

    /// اسم التطبيق في الملخّص — المانيفست بيعرّفه كنص مباشر (android:label).
    private const val APP_LABEL = "Kokly"

    /// اسم المرسل لما مفيش أي اسم متاح. **مش فاضي**: كارت من غير اسم بيدوّر
    /// زي إشعار بايظ، والمستخدم مش عارف مين كلّمه.
    private const val FALLBACK_SENDER = "رسالة جديدة"

    /// لون الإشعار لو ريسورس `rasayel_notif_accent` مش موجود (نفس قيمته).
    private const val FALLBACK_ACCENT = 0xFFB0263A.toInt()

    // ===== التخزين =====
    private const val PREF_HISTORY = "rasayel_notif_history"
    private const val PREF_LAUNCHER = "rasayel_launcher"
    private const val KEY_PENDING_ALIAS = "pending_icon_alias"

    // ===== الأيقونة البديلة =====
    /// أسماء الأيقونات المسموح التبديل بينها. كل اسم هنا لازم يكون
    /// `<activity-alias>` معلن في AndroidManifest.xml ومعه أيقونة موجودة في
    /// `res/mipmap-*`. الاسم الجاي من Dart بيتحوّل لاسم الـalias من الخريطة دي
    /// بس — أي اسم تاني بيترفض بخطأ، عشان مفيش alias عشوائي يتفعّل.
    ///
    /// «default» بس دلوقتي: نسخ الأيقونات التانية (دهبي/سماوي) مش موجودة في
    /// المشروع، وإضافة رسم جديد للتطبيق قرار تصميم مش من شغل الطبقة دي.
    /// إضافة شكل جديد = بلوك `<activity-alias>` في المانيفست + ميب في
    /// `res/mipmap-*` + سطر هنا.
    private val ALLOWED_ICON_ALIASES: Map<String, String> = mapOf(
        "default" to "IconDefault",
    )

    @Volatile
    private var appContext: Context? = null

    /// راية الباك-إند + لقطة ترحيل القناة (SharedPreferences الأصلية).
    @Volatile
    private var flagStore: NotificationFlagStore? = null

    /// قنوات الرسائل: الإنشاء الكسول والترحيل من messages_channel_v2.
    @Volatile
    private var messageChannels: RasayelNotificationChannels? = null

    private fun flags(context: Context): NotificationFlagStore {
        return flagStore ?: synchronized(this) {
            flagStore ?: NotificationFlagStore(context.applicationContext).also { flagStore = it }
        }
    }

    private fun channels(context: Context): RasayelNotificationChannels {
        return messageChannels ?: synchronized(this) {
            messageChannels ?: RasayelNotificationChannels(
                context.applicationContext,
                flags(context),
            ).also { messageChannels = it }
        }
    }

    /// ربط الجسر بعملية التطبيق.
    ///
    /// `applicationContext` بس — مفيش Activity هنا: البلجن بيتوصل بمحرّك
    /// الإشعارات في الخلفية كمان، والمحرّك ده مالوش Activity. القناة نفسها
    /// ملك `RasayelBridgeHost` لأن أكتر من محرّك بيتشاركها.
    fun attach(context: Context) {
        appContext = context.applicationContext
        appContext?.let { ensureChannels(it) }
    }

    /// فك الربط مع محرّك واحد.
    ///
    /// الـappContext مابيتشالش: هو خاص بالعملية كلها مش بالمحرّك، ولو
    /// المحرّك الخلفي اتفك والقناة اتشالت معاه، الجسر كان هيتعطّل للواجهة
    /// كمان.
    fun detach() {
        // مفيش حاجة نعملها: القناة ملك RasayelBridgeHost
    }

    // ================= القنوات =================

    /// القناة المناسبة لتركيبة الصوت/الاهتزاز.
    ///
    /// لو المستدعي بعت قناة صريحة (مكالمات/تفاعلات/رفع) بنحترمها زي ما هي.
    fun channelFor(playSound: Boolean, vibrate: Boolean, requested: String?): String {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return requested ?: CHANNEL_SOUND_VIBRATE
        }
        val resolved = channels(appContext ?: return requested ?: CHANNEL_SOUND_VIBRATE)
            .resolveAndEnsureMessageChannel(requested, playSound, vibrate)
        if (resolved != null) return resolved
        // مكتوم على مستوى النظام: الاسم بيرجع زي ما هو، والإشعار بيتعرض على
        // قناة مكتومة (النظام بيبلعه) — نفس السلوك اللي كان قبل الترحيل.
        return when {
            playSound && vibrate -> CHANNEL_SOUND_VIBRATE
            playSound -> CHANNEL_SOUND
            vibrate -> CHANNEL_VIBRATE
            else -> CHANNEL_SILENT
        }
    }

    /// بتنشئ القنوات الناقصة بس.
    ///
    /// `createNotificationChannels` بيعدّي على الموجود من غير ما يغيّر
    /// إعداداته، بس بنسأل الأول عشان نضمن إننا **عمرنا** ما بنلمس قناة
    /// موجودة (المستخدم ممكن يكون غيّر صوتها بنفسه من إعدادات النظام).
    ///
    /// قنوات الرسائل نفسها (`messages_*_v1`) مابقتش تتعمل هنا: أندرويد
    /// بيثبّت إعدادات القناة أول ما تتعمل، فكل قناة زيادة بتفضل في شاشة
    /// إعدادات النظام للأبد. بتتعمل كسولة في [RasayelNotificationChannels]
    /// عند أول رسالة محتاجة القناة دي بالظبط.
    fun ensureChannels(context: Context) {
        channels(context).ensureBaseChannels()
    }

    // ================= قناة الطريقة =================

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val context = appContext
        if (context == null) {
            result.error("NO_CONTEXT", "Android context is not attached", null)
            return
        }

        // رد واحد بس لكل نداء: لو أي حاجة رمت بعد ما ردينا، الرد التاني
        // بيكسر القناة (IllegalStateException في المحرك).
        var replied = false
        fun ok(value: Any?) {
            if (replied) return
            replied = true
            result.success(value)
        }
        fun fail(code: String, message: String, detail: Any? = null) {
            if (replied) return
            replied = true
            result.error(code, message, detail)
        }

        // أي استثناء من الجسر (موديول مش موجود، إذن مرفوض، JSON بايظ،
        // صورة مش قابلة للفك) بيرجع فشل واضح لـDart — اللي بيستخدم
        // `flutter_local_notifications` كمسار بديل. مفيش crash من هنا.
        try {
            when (call.method) {
                "showMessageNotification" -> {
                    val chatId = call.argument<String>("chatId").orEmpty()
                    val messageId = call.argument<String>("messageId").orEmpty()
                    if (chatId.isEmpty() || messageId.isEmpty()) {
                        fail("INVALID_ARGS", "chatId and messageId are required")
                        return
                    }
                    val senderName = call.argument<String>("senderName").orEmpty()
                    val playSound = call.argument<Boolean>("playSound") ?: true
                    val vibrate = call.argument<Boolean>("vibrate") ?: true
                    // بيرجّع حالة صريحة مش `true`: الدارت محتاج يعرف الفرق
                    // بين «اتعرض» و«اتسكّت لتكرار» و«فشل من غير ما يتعرض».
                    ok(
                        showMessagingNotification(
                            context = context,
                            chatId = chatId,
                            chatTitle = call.argument<String>("chatTitle").orEmpty()
                                .ifEmpty { senderName },
                            senderName = senderName,
                            messageId = messageId,
                            body = call.argument<String>("body").orEmpty(),
                            requestedChannelId = call.argument<String>("channelId"),
                            isGroup = call.argument<Boolean>("isGroup") ?: false,
                            playSound = playSound,
                            vibrate = vibrate,
                            timestampMs = call.argument<Number>("timestampMs")?.toLong()
                                ?: System.currentTimeMillis(),
                            avatarBytes = call.argument<ByteArray>("avatarBytes"),
                            ownerId = call.argument<String>("ownerId"),
                        ),
                    )
                }
                "cancelChatNotification" -> {
                    val chatId = call.argument<String>("chatId").orEmpty()
                    if (chatId.isNotEmpty()) cancelChat(context, chatId)
                    ok(true)
                }
                "revokeMessageNotification" -> {
                    val chatId = call.argument<String>("chatId").orEmpty()
                    val messageId = call.argument<String>("messageId").orEmpty()
                    if (chatId.isNotEmpty() && messageId.isNotEmpty()) {
                        revokeMessage(context, chatId, messageId)
                    }
                    ok(true)
                }
                "recordMessageForSummary" -> {
                    val recorded = recordMessageForSummary(
                        context = context,
                        chatId = call.argument<String>("chatId").orEmpty(),
                        messageId = call.argument<String>("messageId").orEmpty(),
                        senderName = call.argument<String>("senderName").orEmpty(),
                        body = call.argument<String>("body").orEmpty(),
                        chatTitle = call.argument<String>("chatTitle").orEmpty(),
                        channelId = call.argument<String>("channelId").orEmpty()
                            .ifEmpty { CHANNEL_DIRECT },
                        isGroup = call.argument<Boolean>("isGroup") ?: false,
                        timestampMs = call.argument<Number>("timestampMs")?.toLong()
                            ?: System.currentTimeMillis(),
                    )
                    ok(recorded)
                }
                "peekPendingActions" -> ok(peekPendingActions(context))
                "ackPendingAction" -> {
                    val actionId = call.argument<String>("actionId").orEmpty()
                    if (actionId.isNotEmpty()) removePendingAction(context, actionId)
                    ok(true)
                }
                "getNotificationBackend" -> ok(flags(context).getBackend())
                "messageChannelState" -> ok(messageChannelState(context))
                "hasNotificationBackendChoice" -> ok(flags(context).hasBackendChoice())
                "setNotificationBackend" -> {
                    val backend = call.argument<String>("backend").orEmpty()
                    // A flag flip must leave the legacy channel and its user settings intact.
                    ok(flags(context).setBackend(backend))
                }
                "claimNotification" -> {
                    val dedupeKey = call.argument<String>("dedupeKey").orEmpty()
                    val chatId = call.argument<String>("chatId").orEmpty()
                    if (dedupeKey.isEmpty() || chatId.isEmpty()) {
                        fail("INVALID_ARGS", "dedupeKey and chatId are required")
                        return
                    }
                    ok(
                        claim(
                            context = context,
                            dedupeKey = dedupeKey,
                            chatId = chatId,
                            messageId = call.argument<String>("messageId"),
                            backend = call.argument<String>("backend") ?: "legacy",
                        ),
                    )
                }
                "markNotificationPosted" -> ok(
                    RasayelNotifDb.get(context).markPosted(
                        call.argument<String>("dedupeKey").orEmpty(),
                        call.argument<String>("claimToken").orEmpty(),
                    ),
                )
                "releaseNotificationClaim" -> ok(
                    RasayelNotifDb.get(context).releaseClaim(
                        call.argument<String>("dedupeKey").orEmpty(),
                        call.argument<String>("claimToken").orEmpty(),
                    ),
                )
                "scheduleLauncherIcon" -> {
                    val aliasKey = call.argument<String>("alias") ?: "default"
                    if (!ALLOWED_ICON_ALIASES.containsKey(aliasKey)) {
                        fail("UNKNOWN_ALIAS", "Alias not in the allow-list")
                        return
                    }
                    context.getSharedPreferences(PREF_LAUNCHER, Context.MODE_PRIVATE)
                        .edit()
                        .putString(KEY_PENDING_ALIAS, aliasKey)
                        .apply()
                    ok(true)
                }
                else -> {
                    replied = true
                    result.notImplemented()
                }
            }
        } catch (t: Throwable) {
            // `Throwable` مش `Exception` عن قصد: الجسر ده بيلف حاجات ممكن
            // ترمي `Error` من النظام (OutOfMemory على صورة كبيرة، أو
            // LinkageError لو كلاس مش موجود في نسخة أندرويد قديمة). لو
            // مسكنا `Exception` بس، أي واحدة منهم هتوصل للمحرك وتوقّع
            // التطبيق — وإشعار مش مستاهل. البديل دايمًا موجود في Dart
            // (flutter_local_notifications)، فبنرجّع فشل ونكمّل.
            fail("BRIDGE_FAILED", t.message ?: t.javaClass.simpleName)
        }
    }

    // ================= الأيقونة =================

    /// بتنفّذ تبديل الأيقونة المطلوب.
    ///
    /// بتتنادى من `MainActivity.onStop()` بس: تعطيل الـactivity اللي بيستقبل
    /// الـintent والتطبيق شغال في وش المستخدم بيقفله (أو بيطلّع شاشة بيضا).
    /// الترتيب مهم: نفعّل الجديدة الأول وبعدين نعطّل الباقي، وإلا في اللحظة
    /// اللي بينهم التطبيق مالوش أيقونة على الشاشة الرئيسية.
    fun applyPendingLauncherIcon(context: Context) {
        val prefs = context.getSharedPreferences(PREF_LAUNCHER, Context.MODE_PRIVATE)
        val requested = prefs.getString(KEY_PENDING_ALIAS, null) ?: return
        val targetSuffix = ALLOWED_ICON_ALIASES[requested] ?: return
        val manager = context.packageManager

        val target = ComponentName(context, "${context.packageName}.$targetSuffix")
        if (!isDeclared(manager, target)) {
            // الاسم في الخريطة بس الـalias مش معلن في المانيفست: منعملش
            // أي حاجة بدل ما نعطّل الأيقونات كلها ونسيب المستخدم من غير أيقونة.
            prefs.edit().remove(KEY_PENDING_ALIAS).apply()
            return
        }

        val targetState = manager.getComponentEnabledSetting(target)
        if (targetState != PackageManager.COMPONENT_ENABLED_STATE_ENABLED) {
            manager.setComponentEnabledSetting(
                target,
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                PackageManager.DONT_KILL_APP,
            )
            for (suffix in ALLOWED_ICON_ALIASES.values) {
                if (suffix == targetSuffix) continue
                val other = ComponentName(context, "${context.packageName}.$suffix")
                if (!isDeclared(manager, other)) continue
                manager.setComponentEnabledSetting(
                    other,
                    PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                    PackageManager.DONT_KILL_APP,
                )
            }
        }
        prefs.edit().remove(KEY_PENDING_ALIAS).apply()
    }

    private fun isDeclared(manager: PackageManager, component: ComponentName): Boolean {
        return try {
            manager.getActivityInfo(component, 0)
            true
        } catch (_: PackageManager.NameNotFoundException) {
            false
        }
    }

    // ================= عرض الإشعار =================

    /// بيعرض/بيحدّث كارت المحادثة ويرجّع حالة صريحة.
    ///
    /// الحالة (`status`) هي اللي بتقرر الدارت يعمل إيه:
    ///  * `posted` — الكارت اتعرض واتسجّل في السجل.
    ///  * `suppressed_duplicate` — الرسالة دي اتعرضت خلاص (أو حد تاني بيعرضها
    ///    دلوقتي). مفيش نداء تاني لـnotify.
    ///  * `suppressed_muted` — المستخدم كتم الرسائل على مستوى النظام.
    ///  * `failed_no_display` — فشل **قبل** notify: مضمون إن مفيش إشعار
    ///    اتعرض، فالمسار البديل يقدر يعرض من غير تكرار.
    ///  * `failed_ambiguous` — فشل بعد/أثناء notify: المسار البديل ممنوع،
    ///    وإلا ممكن يطلع إشعارين لنفس الرسالة.
    fun showMessagingNotification(
        context: Context,
        chatId: String,
        chatTitle: String,
        senderName: String,
        messageId: String,
        body: String,
        requestedChannelId: String?,
        isGroup: Boolean,
        playSound: Boolean,
        vibrate: Boolean,
        timestampMs: Long,
        avatarBytes: ByteArray? = null,
        ownerId: String? = null,
    ): Map<String, Any?> {
        // الاسم اللي بيتعرض مايطلعش فاضي أبدًا: اسم المرسل، وإلا اسم
        // المحادثة، وإلا «رسالة جديدة». الدارت بيبعت الاتنين فاضيين لما
        // القايمة المحلية تكون لسه ما اتحمّلتش (محادثة جديدة، أو التطبيق
        // لسه صاحي)، وكان الكارت بيطلع من غير اسم.
        val effectiveSender = senderName.ifBlank { chatTitle }.ifBlank { FALLBACK_SENDER }
        val effectiveChat = chatTitle.ifBlank { effectiveSender }

        // الحجز قبل أي بناء أو عرض: لو رسالة تانية بنفس المفتاح جاية من
        // isolate تاني، الخسران بيرجع هنا ومابيعملش notify خالص.
        val ledger = RasayelNotifDb.get(context)
        val dedupeKey = messageDedupeKey(chatId, messageId)
        val claim = ledger.claimNotification(
            dedupeKey = dedupeKey,
            chatId = chatId,
            messageId = messageId,
            backend = NotificationFlagStore.BACKEND_NATIVE,
        )
        val token = when (claim) {
            is ClaimResult.AlreadyPosted ->
                return mapOf("status" to "suppressed_duplicate", "reason" to "already_posted")
            is ClaimResult.InFlight ->
                return mapOf("status" to "suppressed_duplicate", "reason" to "in_flight")
            is ClaimResult.Acquired -> claim.claimToken
        }

        val channelId = channels(context)
            .resolveAndEnsureMessageChannel(requestedChannelId, playSound, vibrate)
        if (channelId == null) {
            ledger.releaseClaim(dedupeKey, token)
            return mapOf("status" to "suppressed_muted", "reason" to "os_channel_blocked")
        }

        val entry = try {
            ensureChannels(context)
            appendToHistory(
                context = context,
                chatId = chatId,
                messageId = messageId,
                senderName = effectiveSender,
                body = body,
                timestampMs = timestampMs,
                isSelf = false,
                chatTitle = effectiveChat,
                channelId = channelId,
                isGroup = isGroup,
                ownerId = ownerId,
            )
        } catch (t: Throwable) {
            // لسه مفيش notify: الحجز بيترجع والمسار البديل مسموح.
            ledger.releaseClaim(dedupeKey, token)
            return mapOf(
                "status" to "failed_no_display",
                "reason" to (t.message ?: "build_failed"),
            )
        }

        return try {
            val posted = postFromHistory(context, chatId, entry, playSound, avatarBytes)
            if (!posted) {
                ledger.releaseClaim(dedupeKey, token)
                mapOf("status" to "failed_no_display", "reason" to "permission_denied")
            } else {
                // markPosted **قبل** الرد على القناة: لو الرد ضاع، السجل
                // بيقول «اتعرضت» والدوسة التانية بتتسكّت بدل ما تكرر.
                ledger.markPosted(dedupeKey, token)
                mapOf("status" to "posted")
            }
        } catch (t: Throwable) {
            // بعد notify: الحجز بيفضل (بينتهي بالـlease) عشان أي مسار
            // تاني مايعرضش نفس الرسالة.
            mapOf(
                "status" to "failed_ambiguous",
                "reason" to (t.message ?: "notify_error"),
            )
        }
    }

    /// حالة قناة الرسايل على مستوى النظام: مكتومة ولا لأ.
    ///
    /// `areNotificationsEnabled` (اللي شاشة الإعدادات بتقراها) بتقول حالة
    /// **إذن التطبيق** بس. المستخدم ممكن يكتم قناة «الرسايل» لوحدها من إعدادات
    /// النظام، وساعتها [RasayelNotificationChannels.resolveAndEnsureMessageChannel]
    /// بترجّع null وكل إشعار بيتسكّت — والشاشة لسه بتقول «مفعّل».
    ///
    /// `known` = false لما مفيش قنوات متسجلة لسه (تنصيب جديد قبل أول رسالة).
    private fun messageChannelState(context: Context): Map<String, Any?> {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return mapOf("muted" to false, "known" to false)
        }
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            ?: return mapOf("muted" to false, "known" to false)
        val legacy = nm.getNotificationChannel(RasayelNotificationChannels.LEGACY_CHANNEL_V2)
        val variants = listOf(
            CHANNEL_SOUND_VIBRATE,
            CHANNEL_SOUND,
            CHANNEL_VIBRATE,
            CHANNEL_SILENT,
            CHANNEL_QUIET,
        ).mapNotNull { nm.getNotificationChannel(it) }
        val known = legacy != null || variants.isNotEmpty()
        val muted = when {
            // القناة القديمة هي اللي الترحيل بيقرا منها الأهمية، فحالتها هي
            // الحكم الأول (نفس منطق resolveAndEnsureMessageChannel).
            legacy != null -> legacy.importance == NotificationManager.IMPORTANCE_NONE
            variants.isNotEmpty() ->
                variants.all { it.importance == NotificationManager.IMPORTANCE_NONE }
            else -> false
        }
        return mapOf("muted" to muted, "known" to known)
    }

    /// مفتاح منع التكرار لرسالة واحدة.
    fun messageDedupeKey(chatId: String, messageId: String): String = "msg:$chatId:$messageId"

    /// حجز مفتاح إشعار لصالح الدارت (المسار القديم بيستخدمه قبل ما يعرض).
    fun claim(
        context: Context,
        dedupeKey: String,
        chatId: String,
        messageId: String?,
        backend: String,
    ): Map<String, Any?> {
        val ledger = RasayelNotifDb.get(context)
        return when (
            val claim = ledger.claimNotification(dedupeKey, chatId, messageId, backend)
        ) {
            is ClaimResult.AlreadyPosted -> mapOf("status" to "already_posted")
            is ClaimResult.InFlight -> mapOf("status" to "in_flight")
            is ClaimResult.Acquired -> mapOf(
                "status" to "acquired",
                "claimToken" to claim.claimToken,
            )
        }
    }

    /// بتضيف رد المستخدم نفسه للسجل وتعيد رسم الكارت بهدوء.
    ///
    /// ليه: بعد ما المستخدم يكتب الرد من الإشعار، أندرويد بيسيب مؤشر
    /// «جاري الإرسال» في الكارت لحد ما الإشعار يتحدّث. تحديثه برسالة «أنت: …»
    /// بيقفل المؤشر فورًا، والرد بيتسجل في السجل كجزء من المحادثة.
    fun appendSelfReplyAndRefresh(
        context: Context,
        chatId: String,
        replyText: String,
        chatTitle: String,
        channelId: String,
        isGroup: Boolean,
    ) {
        val entry = appendToHistory(
            context = context,
            chatId = chatId,
            messageId = "local_${UUID.randomUUID()}",
            senderName = "أنت",
            body = replyText,
            timestampMs = System.currentTimeMillis(),
            isSelf = true,
            chatTitle = chatTitle,
            channelId = channelId,
            isGroup = isGroup,
        )
        postFromHistory(context, chatId, entry, playSound = false, avatarBytes = null)
    }

    /// رد من الإشعار أطول من حد الرسالة: بيترفض قبل ما يدخل الطابور،
    /// وبنقول السبب في إشعار بدل ما يتحفظ كرسالة فاشلة برسالة خطأ غامضة.
    ///
    /// الضغط على الإشعار بيفتح المحادثة عشان المستخدم يبعته من هناك
    /// (شريط الكتابة بيقصّ وبيقول الحد).
    fun notifyReplyTooLong(
        context: Context,
        chatId: String,
        chatTitle: String,
        ownerId: String,
        maxChars: Int,
    ) {
        try {
            ensureChannels(context)
            val openIntent = Intent(context, RasayelNotificationTapActivity::class.java).apply {
                putExtra(EXTRA_CHAT_ID, chatId)
                putExtra(EXTRA_OWNER_ID, ownerId)
            }
            val openPending = PendingIntent.getActivity(
                context,
                stableId("too_long:$chatId"),
                openIntent,
                immutableFlags(),
            )
            val title = if (chatTitle.isBlank()) "الرد" else "الرد على «$chatTitle»"
            val body = "الرد أطول من $maxChars حرف، فما اتبعتش. " +
                "افتح المحادثة وابعته من هناك."
            val notification = NotificationCompat.Builder(context, CHANNEL_ANNOUNCEMENTS)
                .setSmallIcon(smallIconRes(context))
                .setColor(accentColor(context))
                .setContentTitle("$title ما اتبعتش")
                .setContentText(body)
                .setStyle(NotificationCompat.BigTextStyle().bigText(body))
                .setContentIntent(openPending)
                .setCategory(NotificationCompat.CATEGORY_ERROR)
                .setPriority(NotificationCompat.PRIORITY_DEFAULT)
                .setAutoCancel(true)
                .build()
            NotificationManagerCompat.from(context)
                .notify("reply_too_long_$chatId", stableId("too_long:$chatId"), notification)
        } catch (_: Throwable) {
            // إذن الإشعارات مرفوض أو أي فشل تاني: مفيش حاجة نقدر نعملها
            // من هنا، والرد نفسه اترفض على أي حال.
        }
    }

    /// بيعرض الكارت من السجل. بيرجّع `false` لما النظام يرفض العرض
    /// (إذن POST_NOTIFICATIONS مرفوض) — يعني مضمون إن الإشعار ماظهرش.
    private fun postFromHistory(
        context: Context,
        chatId: String,
        entry: JSONObject,
        playSound: Boolean,
        avatarBytes: ByteArray?,
    ): Boolean {
        val messages = entry.optJSONArray("messages") ?: return false
        if (messages.length() == 0) {
            cancelChat(context, chatId)
            return true
        }

        // المخزّن ممكن يكون فاضي (محادثة جديدة قبل ما القايمة تتحمّل).
        // عنوان الكارت بيقع على اسم التطبيق، لكن **اسم المرسل** مايقعش
        // عليه أبدًا — ده اللي كان بيخلي الإشعار يقول «Kokly» بدل اسم واحد.
        val storedChatTitle = entry.optString("chatTitle", "").trim()
        val chatTitle = storedChatTitle.ifBlank { APP_LABEL }
        val channelId = entry.optString("channelId", CHANNEL_DIRECT)
        val isGroup = entry.optBoolean("isGroup", false)

        // اسم المستخدم المحلي: MessagingStyle بيحسب «أنت» من الـPerson ده.
        val localUser = Person.Builder().setName("أنت").build()
        val style = NotificationCompat.MessagingStyle(localUser)
            .setGroupConversation(isGroup)
            .setConversationTitle(if (isGroup) chatTitle else null)

        for (index in 0 until messages.length()) {
            val message = messages.optJSONObject(index) ?: continue
            val isSelf = message.optBoolean("isSelf", false)
            val sender = if (isSelf) {
                null
            } else {
                val name = message.optString("sender", "").ifBlank { storedChatTitle }
                    .ifBlank { FALLBACK_SENDER }
                Person.Builder()
                    .setName(name)
                    .setKey("$chatId:$name")
                    .build()
            }
            style.addMessage(
                message.optString("text", ""),
                message.optLong("ts", System.currentTimeMillis()),
                sender,
            )
        }

        val ownerId = entry.optString("ownerId")
        // Start a private Activity directly; Android disallows broadcast-to-Activity
        // notification trampolines. No external deep link can enqueue a tap.
        val openIntent = Intent(context, RasayelNotificationTapActivity::class.java).apply {
            putExtra(EXTRA_CHAT_ID, chatId)
            putExtra(EXTRA_OWNER_ID, ownerId)
        }
        val openPending = PendingIntent.getActivity(
            context,
            stableId("open:$chatId"),
            openIntent,
            immutableFlags(),
        )

        // الرد المباشر: لازم FLAG_MUTABLE على أندرويد ١٢+، وإلا النظام مش
        // بيقدر يحط نص المستخدم في الـIntent والرد بيفشل من غير أي رسالة.
        val replyIntent = Intent(context, RasayelNotificationActionReceiver::class.java).apply {
            action = ACTION_INLINE_REPLY
            putExtra(EXTRA_CHAT_ID, chatId)
            putExtra(EXTRA_OWNER_ID, ownerId)
            putExtra(EXTRA_CHAT_TITLE, chatTitle)
            putExtra(EXTRA_CHANNEL_ID, channelId)
            putExtra(EXTRA_IS_GROUP, isGroup)
        }
        val replyPending = PendingIntent.getBroadcast(
            context,
            stableId("reply:$chatId"),
            replyIntent,
            mutableFlags(),
        )
        val remoteInput = RemoteInput.Builder(KEY_REPLY_TEXT)
            .setLabel("اكتب ردك...")
            .build()
        val replyAction = NotificationCompat.Action.Builder(
            android.R.drawable.ic_menu_send,
            "رد",
            replyPending,
        )
            .addRemoteInput(remoteInput)
            .setAllowGeneratedReplies(true)
            .setSemanticAction(NotificationCompat.Action.SEMANTIC_ACTION_REPLY)
            .setShowsUserInterface(false)
            .build()

        // تحديد كمقروء وكتم: مفيش حمولة بتترجع للتطبيق، فمفيش سبب تبقى
        // قابلة للتعديل — IMMUTABLE هو الافتراضي الآمن.
        val readIntent = Intent(context, RasayelNotificationActionReceiver::class.java).apply {
            action = ACTION_MARK_READ
            putExtra(EXTRA_CHAT_ID, chatId)
            putExtra(EXTRA_OWNER_ID, ownerId)
        }
        val readAction = NotificationCompat.Action.Builder(
            0,
            "تحديد كمقروء",
            PendingIntent.getBroadcast(
                context,
                stableId("read:$chatId"),
                readIntent,
                immutableFlags(),
            ),
        )
            .setSemanticAction(NotificationCompat.Action.SEMANTIC_ACTION_MARK_AS_READ)
            .setShowsUserInterface(false)
            .build()

        val muteIntent = Intent(context, RasayelNotificationActionReceiver::class.java).apply {
            action = ACTION_MUTE_CHAT
            putExtra(EXTRA_CHAT_ID, chatId)
            putExtra(EXTRA_OWNER_ID, ownerId)
        }
        val muteAction = NotificationCompat.Action.Builder(
            0,
            "كتم",
            PendingIntent.getBroadcast(
                context,
                stableId("mute:$chatId"),
                muteIntent,
                immutableFlags(),
            ),
        )
            .setShowsUserInterface(false)
            .build()

        val smallIcon = smallIconRes(context)
        val builder = NotificationCompat.Builder(context, channelId)
            .setSmallIcon(smallIcon)
            .setColor(accentColor(context))
            .setStyle(style)
            .setCategory(NotificationCompat.CATEGORY_MESSAGE)
            // كل قنوات الرسائل IMPORTANCE_HIGH، فالأولوية عالية دايمًا.
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setGroup(GROUP_MESSAGES)
            .setAutoCancel(true)
            .setOnlyAlertOnce(!playSound)
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            // نسخة شاشة القفل: من غيرها أندرويد بيعرض «محتويات مخفية» —
            // يعني المستخدم مش شايف حتى مين كلّمه. نفس سلوك مسار
            // `NotificationPrivacy.addPublicVersion` في الدارت.
            .setPublicVersion(
                NotificationCompat.Builder(context, channelId)
                    .setSmallIcon(smallIcon)
                    .setColor(accentColor(context))
                    .setContentTitle(chatTitle)
                    .setContentText("رسالة جديدة")
                    .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
                    .setOnlyAlertOnce(true)
                    .setSilent(true)
                    .build(),
            )

        if (ownerId.isNotEmpty()) {
            builder.setContentIntent(openPending).addAction(replyAction).addAction(readAction)
                .addAction(muteAction)
        }
        if (!playSound) builder.setSilent(true)

        avatarBytes?.let { bytes ->
            createCircularAvatar(bytes)?.let { builder.setLargeIcon(it) }
        }

        // هوية الرسالة في extras: السجل بيبص على الدرج بيها بعد ما العملية
        // تتقتل بين notify و markPosted، عشان مايعرضش نفس الرسالة تاني.
        val latestId = messages.optJSONObject(messages.length() - 1)?.optString("id")
        val extras = android.os.Bundle().apply {
            putString(RasayelNotifDb.EXTRA_CHAT_ID, chatId)
            if (!latestId.isNullOrEmpty()) {
                putString(RasayelNotifDb.EXTRA_MESSAGE_ID, latestId)
            }
        }
        builder.addExtras(extras)

        val notification = builder.build()
        try {
            NotificationManagerCompat.from(context).notify("chat_$chatId", LEGACY_CARD_ID, notification)
        } catch (_: SecurityException) {
            // إذن POST_NOTIFICATIONS مرفوض على أندرويد ١٣+: مفيش إشعار،
            // ومفيش حاجة تانية نقدر نعملها من هنا.
            return false
        }
        // After the card posts, a summary failure must not release its claim.
        if (!chatId.startsWith("preview-")) {
            runCatching { updateSummaryNotification(context, smallIcon) }
        }
        return true
    }

    /// الملخّص: إشعار واحد بيجمع المحادثات، وبيختفي لما تبقى محادثة واحدة.
    ///
    /// الأعداد بتتحسب من السجل المحفوظ مش من عدّاد في الذاكرة: العملية
    /// ممكن تكون اتقتلت ورجعت.
    private fun updateSummaryNotification(context: Context, smallIcon: Int) {
        val prefs = context.getSharedPreferences(PREF_HISTORY, Context.MODE_PRIVATE)
        var chats = 0
        var messages = 0
        for (key in prefs.all.keys) {
            if (key.startsWith("preview-")) continue
            val raw = prefs.getString(key, null) ?: continue
            val entry = try {
                JSONObject(raw)
            } catch (_: Exception) {
                continue
            }
            val count = entry.optJSONArray("messages")?.length() ?: 0
            if (count == 0) continue
            chats++
            messages += count
        }

        val manager = NotificationManagerCompat.from(context)
        manager.cancel(SUMMARY_NOTIFICATION_ID) // Old untagged summary.
        if (chats < 2) {
            manager.cancel(LEGACY_SUMMARY_TAG, LEGACY_SUMMARY_ID)
            return
        }
        val summaryChannel = if (flags(context).getBackend() == NotificationFlagStore.BACKEND_NATIVE) {
            channels(context).resolveAndEnsureMessageChannel(
                CHANNEL_QUIET, playSound = false, vibrate = false,
            ) ?: run {
                manager.cancel(LEGACY_SUMMARY_TAG, LEGACY_SUMMARY_ID)
                return
            }
        } else {
            RasayelNotificationChannels.LEGACY_CHANNEL_V2
        }
        val summary = NotificationCompat.Builder(context, summaryChannel)
            .setSilent(true)
            .setSmallIcon(smallIcon)
            .setColor(accentColor(context))
            .setContentTitle(APP_LABEL)
            .setContentText("لديك $chats محادثات غير مقروءة")
            .setStyle(
                NotificationCompat.InboxStyle().setSummaryText("$chats محادثات · $messages رسالة"),
            )
            .setGroup(GROUP_MESSAGES)
            .setGroupSummary(true)
            .setGroupAlertBehavior(NotificationCompat.GROUP_ALERT_CHILDREN)
            .setAutoCancel(true)
            .build()
        try {
            manager.notify(LEGACY_SUMMARY_TAG, LEGACY_SUMMARY_ID, summary)
        } catch (_: SecurityException) {
            // نفس سبب الإشعار العادي: الإذن مرفوض
        }
    }

    /// بتسجّل رسالة في سجل المحادثة عشان **الملخّص** يعدّها، من غير ما
    /// تعرض كارت.
    ///
    /// المسار البديل (`flutter_local_notifications`) بيعرض الكارت بنفسه،
    /// لكن عدّاد الملخّص هنا بيقرا من سجل الجسر. من غير الدالة دي كان
    /// الملخّص بيعدّ الرسايل اللي الجسر عرضها بس، ويبقى عندنا عدّادين
    /// لنفس الحاجة.
    fun recordMessageForSummary(
        context: Context,
        chatId: String,
        messageId: String,
        senderName: String,
        body: String,
        chatTitle: String,
        channelId: String,
        isGroup: Boolean,
        timestampMs: Long,
    ): Boolean {
        if (chatId.isEmpty() || messageId.isEmpty()) return false
        ensureChannels(context)
        appendToHistory(
            context = context,
            chatId = chatId,
            messageId = messageId,
            senderName = senderName.ifBlank { chatTitle }.ifBlank { FALLBACK_SENDER },
            body = body,
            timestampMs = timestampMs,
            isSelf = false,
            chatTitle = chatTitle.ifBlank { senderName }.ifBlank { FALLBACK_SENDER },
            channelId = channelId,
            isGroup = isGroup,
        )
        if (!chatId.startsWith("preview-")) updateSummaryNotification(context, smallIconRes(context))
        return true
    }

    fun cancelChat(context: Context, chatId: String) {
        context.getSharedPreferences(PREF_HISTORY, Context.MODE_PRIVATE)
            .edit()
            .remove(chatId)
            .apply()
        val manager = NotificationManagerCompat.from(context)
        manager.cancel("chat_$chatId", LEGACY_CARD_ID)
        manager.cancel(stableId("chat:$chatId")) // Pre-cutover native cards.
        updateSummaryNotification(context, smallIconRes(context))
    }

    /// مسح رسالة واحدة من كارت الإشعار (اتشالت أو اتحذفت للجميع).
    fun revokeMessage(context: Context, chatId: String, messageId: String) {
        val prefs = context.getSharedPreferences(PREF_HISTORY, Context.MODE_PRIVATE)
        val raw = prefs.getString(chatId, null) ?: return
        val entry = try {
            JSONObject(raw)
        } catch (_: Exception) {
            return
        }
        val oldMessages = entry.optJSONArray("messages") ?: return
        val remaining = JSONArray()
        for (index in 0 until oldMessages.length()) {
            val item = oldMessages.optJSONObject(index) ?: continue
            if (item.optString("id") != messageId) remaining.put(item)
        }
        if (remaining.length() == 0) {
            cancelChat(context, chatId)
            return
        }
        entry.put("messages", remaining)
        prefs.edit().putString(chatId, entry.toString()).apply()
        postFromHistory(context, chatId, entry, playSound = false, avatarBytes = null)
    }

    private fun appendToHistory(
        context: Context,
        chatId: String,
        messageId: String,
        senderName: String,
        body: String,
        timestampMs: Long,
        isSelf: Boolean,
        chatTitle: String,
        channelId: String,
        isGroup: Boolean,
        ownerId: String? = null,
    ): JSONObject {
        val prefs = context.getSharedPreferences(PREF_HISTORY, Context.MODE_PRIVATE)
        val entry = prefs.getString(chatId, null)?.let {
            try {
                JSONObject(it)
            } catch (_: Exception) {
                null
            }
        } ?: JSONObject()
        val oldMessages = entry.optJSONArray("messages") ?: JSONArray()

        // نفس الرسالة ممكن توصل مرتين (إعادة محاولة من السيرفر): بنستبدل
        // القديمة بدل ما نكررها في الكارت.
        val items = mutableListOf<JSONObject>()
        for (index in 0 until oldMessages.length()) {
            val item = oldMessages.optJSONObject(index) ?: continue
            if (item.optString("id") != messageId) items.add(item)
        }
        items.add(
            JSONObject()
                .put("id", messageId)
                .put("sender", senderName)
                .put("text", body)
                .put("ts", timestampMs)
                .put("isSelf", isSelf),
        )
        val kept = if (items.size > MAX_HISTORY_PER_CHAT) {
            items.subList(items.size - MAX_HISTORY_PER_CHAT, items.size)
        } else {
            items
        }
        val messages = JSONArray()
        kept.forEach { messages.put(it) }

        if (ownerId != null) entry.put("ownerId", ownerId)
        entry.put("chatTitle", chatTitle)
            .put("channelId", channelId)
            .put("isGroup", isGroup)
            .put("messages", messages)
        prefs.edit().putString(chatId, entry.toString()).apply()
        return entry
    }

    // ================= طابور التسليم =================

    /// بتسجّل رد/أمر من الإشعار في طابور على الجهاز لحد ما Flutter يأكّد
    /// استلامه ([removePendingAction]).
    ///
    /// من غير الطابور ده، الرد اللي بيتكتب والتطبيق مقفول (أو النت قاطع)
    /// كان بيضيع: أندرويد بيعتبره «اتسلّم» أول ما البث يخلص.
    fun enqueuePendingAction(
        context: Context,
        type: String,
        chatId: String,
        text: String = "",
        messageId: String? = null,
        ownerId: String,
    ) {
        // commit داخل معاملة SQLite: العنصر على القرص قبل ما البث يخلص،
        // وإلا العملية تتقتل والعنصر يضيع.
        RasayelNotifDb.get(context).enqueueAction(
            type = type,
            chatId = chatId,
            messageId = messageId,
            text = text,
            payloadJson = JSONObject().put("ownerId", ownerId).toString(),
        )

        // لو محرّك Flutter صاحي، نبلّغه فورًا بدل ما يستنى فتح التطبيق.
        RasayelBridgeHost.notifyPendingAction()
    }

    fun peekPendingActions(context: Context): List<Map<String, Any?>> {
        return RasayelNotifDb.get(context).peekActions().map { row ->
            mapOf(
                "actionId" to row.id,
                "type" to row.type,
                "chatId" to row.chatId,
                "text" to row.text,
                "messageId" to row.messageId,
                "payloadJson" to row.payloadJson,
                "createdAtMs" to row.createdAtMs,
            )
        }
    }

    fun removePendingAction(context: Context, actionId: String) {
        RasayelNotifDb.get(context).ackAction(actionId)
    }

    // ================= مساعدات =================

    /// requestCode ومعرّف إشعار من نص.
    ///
    /// `and 0x7FFFFFFF` مش `Math.abs`: `abs(Int.MIN_VALUE)` بترجع
    /// `Int.MIN_VALUE` نفسه (سالب)، فيبقى الـrequestCode سالب، وكمان
    /// `abs(x)` و`abs(-x)` بيدّوا نفس الرقم لقيمتين مختلفتين — يعني أزرار
    /// محادثتين بيتشاركوا نفس الـPendingIntent.
    private fun stableId(key: String): Int = key.hashCode() and 0x7FFFFFFF

    private fun immutableFlags(): Int {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
    }

    /// الرد المباشر: FLAG_MUTABLE إجباري من أندرويد ١٢ (S) عشان النظام
    /// يقدر يحط نص المستخدم في الـIntent. تحته الـflag مش موجود أصلاً.
    private fun mutableFlags(): Int {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
    }

    /// أيقونة الإشعار الأحادية اللي التطبيق بيستخدمها فعلاً (نفس اللي في
    /// مانيفست FCM)، مع أيقونة النظام كاحتياطي لو الاسم اتغيّر.
    private fun smallIconRes(context: Context): Int {
        val res = context.resources.getIdentifier("ic_stat_notify", "drawable", context.packageName)
        return if (res != 0) res else android.R.drawable.stat_notify_chat
    }

    /// لون التطبيق في الإشعار — نفس لون `rasayel_notif_accent` اللي
    /// مانيفست FCM بيستخدمه.
    private fun accentColor(context: Context): Int {
        // اللون معرّف في ريسورس التطبيق (`res/values/colors.xml`)، وموديول
        // المكتبة مابيشوفش كلاس R بتاع التطبيق: بنقراه بالاسم وقت التشغيل.
        // نفس الاسم اللي مانيفست FCM بيستخدمه، والقيمة الاحتياطية هي نفس
        // قيمته (#B0263A) لو الاسم اتغيّر يومًا.
        val id = context.resources.getIdentifier(
            "rasayel_notif_accent",
            "color",
            context.packageName,
        )
        if (id != 0) return ContextCompat.getColor(context, id)
        return FALLBACK_ACCENT
    }

    private fun createCircularAvatar(bytes: ByteArray): Bitmap? {
        return try {
            val raw = BitmapFactory.decodeByteArray(bytes, 0, bytes.size) ?: return null
            val side = minOf(raw.width, raw.height, MAX_AVATAR_PX)
            if (side <= 0) return null
            val scaled = Bitmap.createScaledBitmap(raw, side, side, true)
            val output = Bitmap.createBitmap(side, side, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(output)
            val paint = Paint(Paint.ANTI_ALIAS_FLAG)
            val rect = Rect(0, 0, side, side)
            canvas.drawARGB(0, 0, 0, 0)
            canvas.drawCircle(side / 2f, side / 2f, side / 2f, paint)
            paint.xfermode = PorterDuffXfermode(PorterDuff.Mode.SRC_IN)
            canvas.drawBitmap(scaled, rect, rect, paint)
            if (scaled !== raw) scaled.recycle()
            raw.recycle()
            output
        } catch (_: OutOfMemoryError) {
            null
        }
    }
}

/// مستقبل أزرار الإشعار (رد / تحديد كمقروء / كتم).
///
/// مسجّل في المانيفست بـ`exported="false"`: البث بييجي من النظام عن طريق
/// PendingIntent صريح على الكلاس ده، مش من تطبيق تاني.
class RasayelNotificationActionReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        val chatId = intent.getStringExtra(RasayelNotificationBridge.EXTRA_CHAT_ID) ?: return
        val ownerId = intent.getStringExtra(RasayelNotificationBridge.EXTRA_OWNER_ID) ?: return
        if (ownerId.isEmpty()) return
        when (intent.action) {
            RasayelNotificationBridge.ACTION_INLINE_REPLY -> {
                val replyText = RemoteInput.getResultsFromIntent(intent)
                    ?.getCharSequence(RasayelNotificationBridge.KEY_REPLY_TEXT)
                    ?.toString()
                    ?.trim()
                    .orEmpty()
                if (replyText.isEmpty()) return

                val chatTitle = intent.getStringExtra(RasayelNotificationBridge.EXTRA_CHAT_TITLE)
                    ?: ""
                val channelId = intent.getStringExtra(RasayelNotificationBridge.EXTRA_CHANNEL_ID)
                    ?: RasayelNotificationBridge.CHANNEL_DIRECT
                val isGroup = intent.getBooleanExtra(
                    RasayelNotificationBridge.EXTRA_IS_GROUP,
                    false,
                )

                // حد الرسالة نفسه (٤٠٠٠ حرف): السيرفر بيرفض الأطول بقيد
                // check (23514) ورسالة غامضة، فالرد الطويل بيترفض هنا
                // وبنقول السبب بدل ما يتحفظ كفاشل.
                if (replyText.length > RasayelNotificationBridge.MAX_REPLY_CHARS) {
                    RasayelNotificationBridge.notifyReplyTooLong(
                        context = context,
                        chatId = chatId,
                        chatTitle = chatTitle,
                        ownerId = ownerId,
                        maxChars = RasayelNotificationBridge.MAX_REPLY_CHARS,
                    )
                    return
                }

                RasayelNotificationBridge.enqueuePendingAction(
                    context = context,
                    type = "reply",
                    chatId = chatId,
                    text = replyText,
                    ownerId = ownerId,
                )
                // الكارت بيتحدّث فورًا برسالة «أنت: …» عشان مؤشر الانتظار
                // في الإشعار يقفل.
                RasayelNotificationBridge.appendSelfReplyAndRefresh(
                    context = context,
                    chatId = chatId,
                    replyText = replyText,
                    chatTitle = chatTitle,
                    channelId = channelId,
                    isGroup = isGroup,
                )
            }
            RasayelNotificationBridge.ACTION_MARK_READ -> {
                RasayelNotificationBridge.enqueuePendingAction(context, "mark_read", chatId, ownerId = ownerId)
                RasayelNotificationBridge.cancelChat(context, chatId)
            }
            RasayelNotificationBridge.ACTION_MUTE_CHAT -> {
                RasayelNotificationBridge.enqueuePendingAction(context, "mute_chat", chatId, ownerId = ownerId)
                RasayelNotificationBridge.cancelChat(context, chatId)
            }
        }
    }
}

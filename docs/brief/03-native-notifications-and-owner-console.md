دي الطبقة الثالثة والأخيرة في المعمارية — هنا بنقفل الحلقة كلها بكود حقيقي، كامل، وجاهز للتشغيل بدون أي اختصارات أو مكتبات خارجية جديدة:
 * كود Kotlin الأصلي لإشعارات MessagingStyle المجمّعة + RemoteInput (الرد المباشر من شاشة القفل) + مسح الإشعار عند حذف الرسالة (revoke_notification) + طابور at-least-once يمنع ضياع أي رد + تبديل أيقونة التطبيق عن بُعد (activity-alias) + تخطي قاتل الخلفية (Transsion XOS / MIUI / ColorOS / OneUI).
 * شاشة «لوحة تحكم الإمبراطور» الكاملة (owner_console_screen.dart) — محمية من السيرفر بـ is_app_owner()، مع فحص تباين الألوان الحي (WCAG)، منع قفل التطبيق بالخطأ (min_build > latest_build)، ترقية رقم إصدار صور الواجهة تلقائياً، نسب الإطلاق التدريجي، نشر الإعلانات، وسجل الأعطال.
 * قائمة الضغط المطوّل والتفاعلات (message_context_overlay.dart) — رفع الفقاعة في مكانها بالضبط، خلفية BackdropFilter ضبابية، شريط إيموجي متتابع يسحب قائمته من السيرفر، وإخفاء «تعديل / حذف للجميع» فور انتهاء النافذة الزمنية.
 * إعدادات AndroidManifest.xml + ربط دورة الحياة الكامل + الأخطاء القاتلة + برومبت المرحلة 3 الجاهز لـ «إنستيك».
أولاً: الثوابت المركزية للطبقة الثالثة (lib/core/design_tokens/owner_and_overlay_tokens.dart)
(ممنوع أي رقم بصري أو زمني سائب برّه design_tokens — جميع الملفات الجديدة تسحب منه مع NotifAndRemoteTokens.)
import 'package:flutter/material.dart';

abstract final class OwnerAndOverlayTokens {
  // أبعاد ومسافات لوحة المالك
  static const double pagePaddingH = 16.0;
  static const double pagePaddingV = 14.0;
  static const double sectionGap = 16.0;
  static const double fieldGap = 12.0;
  static const double cardRadius = 16.0;
  static const double cardPadding = 14.0;
  static const double borderWidth = 1.0;
  static const double badgeRadius = 999.0;
  static const double buttonHeight = 48.0;
  static const double iconSizeSm = 16.0;
  static const double iconSizeMd = 20.0;
  static const double iconSizeLg = 26.0;
  static const double fontSizeXs = 11.5;
  static const double fontSizeSm = 12.5;
  static const double fontSizeBody = 14.0;
  static const double fontSizeTitle = 16.5;

  // قيود التحقق داخل لوحة المالك
  static const int maxVoiceSecMin = 10;
  static const int maxVoiceSecMax = 3600;
  static const int maxMediaMbMin = 1;
  static const int maxMediaMbMax = 200;
  static const int maxEditWindowSec = 86400;
  static const int maxDeleteWindowSec = 604800;
  static const int maxStoryTtlHours = 168;
  static const int maxForwardChats = 20;
  static const int minBannerMs = 2000;
  static const int maxBannerMs = 12000;
  static const int maxAnnouncementHours = 720;
  static const int defaultAnnouncementHours = 24;
  static const int errorLogsLimit = 40;

  // أبعاد وتوقيتات قائمة الضغط المطوّل والتفاعلات
  static const double blurSigma = 12.0;
  static const double scrimAlpha = 0.62;
  static const double overlayMargin = 14.0;
  static const double overlayGap = 10.0;
  static const double reactionBarHeight = 52.0;
  static const double reactionBarRadius = 28.0;
  static const double reactionEmojiSize = 24.0;
  static const double reactionItemSize = 40.0;
  static const double actionMenuWidth = 236.0;
  static const double actionRowHeight = 46.0;
  static const double actionMenuRadius = 18.0;
  static const double previewShadowBlur = 28.0;
  static const double staggerStepFraction = 0.08;
  static const int overlayOpenMs = 220;
  static const int overlayCloseMs = 150;
}

ثانياً: جسر الإشعارات الأصلي بـ Kotlin (RasayelNotificationBridge.kt)
ليه بنكتب الكود ده في Kotlin الأصلي مش مكتبة خارجية؟ لأنك بتكسب:
 * 0KB زيادة في حجم الـ APK.
 * حفظ سجل آخر 8 رسائل لكل محادثة في SharedPreferences عشان لما تجيلك 3 رسائل ورا بعض من «أحمد»، كارت MessagingStyle يظهرهم كلهم تحت بعض مش يمسح القديمة.
 * طابور تسليم مضمون (At-Least-Once): لو المستخدم رد من شاشة القفل والتطبيق مقفول تماماً (أو النت قاطع)، الرد بيتحفظ محلياً جوه rasayel_pending_actions ويستناه لحد ما محرّك Flutter يرسله ويبعتله تأكيد مسح (ack).
 * مقاومة تصادم الـ requestCode مع قناع & 0x7FFFFFFF (عمر hashCode() السالب ما يعملش كراش أو يبدّل أزرار شاتين ببعض!).
احفظه في: android/app/src/main/kotlin/<your_package>/RasayelNotificationBridge.kt (غيّر سطر package باسم الباكدج الفعلي عندك).
package com.rasayel.app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ActivityNotFoundException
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
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.app.Person
import androidx.core.app.RemoteInput
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

object RasayelNotificationBridge : MethodChannel.MethodCallHandler {
    const val METHOD_CHANNEL = "rasayel/native_bridge"

    const val CHANNEL_DIRECT = "direct_messages_v1"
    const val CHANNEL_GROUPS = "group_messages_v1"
    const val CHANNEL_CALLS = "calls_v1"
    const val CHANNEL_REACTIONS = "reactions_v1"
    const val CHANNEL_ANNOUNCEMENTS = "announcements_v1"
    const val CHANNEL_UPLOAD = "media_upload_v1"

    const val ACTION_OPEN_CHAT = "com.rasayel.app.ACTION_OPEN_CHAT"
    const val ACTION_INLINE_REPLY = "com.rasayel.app.ACTION_INLINE_REPLY"
    const val ACTION_MARK_READ = "com.rasayel.app.ACTION_MARK_READ"
    const val ACTION_MUTE_CHAT = "com.rasayel.app.ACTION_MUTE_CHAT"

    const val KEY_REPLY_TEXT = "key_rasayel_inline_reply"
    const val EXTRA_CHAT_ID = "extra_chat_id"
    const val EXTRA_CHAT_TITLE = "extra_chat_title"
    const val EXTRA_MESSAGE_ID = "extra_message_id"
    const val EXTRA_CHANNEL_ID = "extra_channel_id"
    const val EXTRA_IS_GROUP = "extra_is_group"

    private const val GROUP_MESSAGES = "rasayel_messages_group"
    private const val SUMMARY_NOTIFICATION_ID = 900001
    private const val MAX_HISTORY_PER_CHAT = 8
    private const val MAX_AVATAR_PX = 192
    private const val CYAN_ACCENT_COLOR = 0xFF00E5FF.toInt()

    private const val PREF_HISTORY = "rasayel_notif_history"
    private const val PREF_PENDING = "rasayel_pending_actions"
    private const val PREF_LAUNCHER = "rasayel_launcher"
    private const val KEY_PENDING_LIST = "pending_list"
    private const val KEY_PENDING_ALIAS = "pending_icon_alias"

    // قائمة بيضاء فقط لأسماء الأيقونات المعرّفة في AndroidManifest.xml
    private val ALLOWED_ICON_ALIASES = mapOf(
        "default" to "IconDefault",
        "royal_gold" to "IconRoyalGold",
        "neon_cyan" to "IconNeonCyan"
    )

    @Volatile
    private var appContext: Context? = null

    @Volatile
    private var channel: MethodChannel? = null

    fun attach(context: Context, methodChannel: MethodChannel) {
        appContext = context.applicationContext
        channel = methodChannel
        ensureChannels(context.applicationContext)
        methodChannel.setMethodCallHandler(this)
    }

    fun detach() {
        channel?.setMethodCallHandler(null)
        channel = null
    }

    fun ensureChannels(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        val ringtoneUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
        val ringtoneAttrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()

        val channels = listOf(
            NotificationChannel(CHANNEL_DIRECT, "الرسائل الخاصة", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "إشعارات المحادثات الفردية مع الرد المباشر"
                enableVibration(true)
                enableLights(true)
                lightColor = CYAN_ACCENT_COLOR
                setShowBadge(true)
            },
            NotificationChannel(CHANNEL_GROUPS, "رسائل المجموعات", NotificationManager.IMPORTANCE_DEFAULT).apply {
                description = "إشعارات المجموعات"
                enableVibration(true)
                setShowBadge(true)
            },
            NotificationChannel(CHANNEL_CALLS, "المكالمات الواردة", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "تنبيهات المكالمات الصوتية والمرئية"
                setSound(ringtoneUri, ringtoneAttrs)
                enableVibration(true)
                lockscreenVisibility = NotificationCompat.VISIBILITY_PUBLIC
            },
            NotificationChannel(CHANNEL_REACTIONS, "التفاعلات", NotificationManager.IMPORTANCE_LOW).apply {
                description = "تفاعلات الإيموجي على رسائلك"
                enableVibration(false)
                setSound(null, null)
                setShowBadge(false)
            },
            NotificationChannel(CHANNEL_ANNOUNCEMENTS, "تحديثات وإعلانات رسايل", NotificationManager.IMPORTANCE_DEFAULT).apply {
                description = "إشعارات الإدارة والصيانة والتحديثات"
                setShowBadge(false)
            },
            NotificationChannel(CHANNEL_UPLOAD, "رفع الوسائط", NotificationManager.IMPORTANCE_LOW).apply {
                description = "تقدم رفع الصور والفيديوهات والصوتيات"
                enableVibration(false)
                setSound(null, null)
                setShowBadge(false)
            }
        )
        manager.createNotificationChannels(channels)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val ctx = appContext
        if (ctx == null) {
            result.error("NO_CONTEXT", "Android context is not attached", null)
            return
        }
        when (call.method) {
            "showMessageNotification" -> {
                val chatId = call.argument<String>("chatId").orEmpty()
                val chatTitle = call.argument<String>("chatTitle").orEmpty()
                val senderName = call.argument<String>("senderName").orEmpty()
                val messageId = call.argument<String>("messageId").orEmpty()
                val body = call.argument<String>("body").orEmpty()
                val channelId = call.argument<String>("channelId") ?: CHANNEL_DIRECT
                val isGroup = call.argument<Boolean>("isGroup") ?: false
                val playSound = call.argument<Boolean>("playSound") ?: true
                val timestamp = call.argument<Number>("timestampMs")?.toLong() ?: System.currentTimeMillis()
                val avatarBytes = call.argument<ByteArray>("avatarBytes")

                if (chatId.isEmpty() || messageId.isEmpty()) {
                    result.error("INVALID_ARGS", "chatId and messageId are required", null)
                    return
                }
                showMessagingNotification(
                    context = ctx,
                    chatId = chatId,
                    chatTitle = chatTitle.ifEmpty { senderName },
                    senderName = senderName,
                    messageId = messageId,
                    body = body,
                    channelId = channelId,
                    isGroup = isGroup,
                    playSound = playSound,
                    timestampMs = timestamp,
                    avatarBytes = avatarBytes
                )
                result.success(true)
            }
            "cancelChatNotification" -> {
                val chatId = call.argument<String>("chatId").orEmpty()
                if (chatId.isNotEmpty()) cancelChat(ctx, chatId)
                result.success(true)
            }
            "revokeMessageNotification" -> {
                val chatId = call.argument<String>("chatId").orEmpty()
                val messageId = call.argument<String>("messageId").orEmpty()
                if (chatId.isNotEmpty() && messageId.isNotEmpty()) {
                    revokeMessage(ctx, chatId, messageId)
                }
                result.success(true)
            }
            "peekPendingActions" -> {
                result.success(peekPendingActions(ctx))
            }
            "ackPendingAction" -> {
                val actionId = call.argument<String>("actionId").orEmpty()
                if (actionId.isNotEmpty()) removePendingAction(ctx, actionId)
                result.success(true)
            }
            "scheduleLauncherIcon" -> {
                val aliasKey = call.argument<String>("alias") ?: "default"
                if (!ALLOWED_ICON_ALIASES.containsKey(aliasKey)) {
                    result.error("UNKNOWN_ALIAS", "Alias not in whitelist", null)
                    return
                }
                ctx.getSharedPreferences(PREF_LAUNCHER, Context.MODE_PRIVATE)
                    .edit()
                    .putString(KEY_PENDING_ALIAS, aliasKey)
                    .apply()
                result.success(true)
            }
            "isIgnoringBatteryOptimizations" -> {
                val pm = ctx.getSystemService(Context.POWER_SERVICE) as PowerManager
                val ignoring = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    pm.isIgnoringBatteryOptimizations(ctx.packageName)
                } else {
                    true
                }
                result.success(ignoring)
            }
            "openBatterySettings" -> {
                openBatteryUnrestrictedSettings(ctx)
                result.success(true)
            }
            "openAutostartSettings" -> {
                result.success(openManufacturerAutostart(ctx))
            }
            else -> result.notImplemented()
        }
    }

    /** نفّذ التبديل في MainActivity.onStop() فقط حتى لا يُغلق التطبيق في وجه المستخدم */
    fun applyPendingLauncherIcon(context: Context) {
        val prefs = context.getSharedPreferences(PREF_LAUNCHER, Context.MODE_PRIVATE)
        val requested = prefs.getString(KEY_PENDING_ALIAS, null) ?: return
        val targetSuffix = ALLOWED_ICON_ALIASES[requested] ?: return
        val pm = context.packageManager

        val targetComponent = ComponentName(context, "${context.packageName}.$targetSuffix")
        val targetState = pm.getComponentEnabledSetting(targetComponent)
        if (targetState != PackageManager.COMPONENT_ENABLED_STATE_ENABLED) {
            // فعّل الأيقونة الجديدة أولاً قبل تعطيل الباقي لتفادي اختفاء الأيقونة
            pm.setComponentEnabledSetting(
                targetComponent,
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                PackageManager.DONT_KILL_APP
            )
            for ((_, suffix) in ALLOWED_ICON_ALIASES) {
                if (suffix == targetSuffix) continue
                pm.setComponentEnabledSetting(
                    ComponentName(context, "${context.packageName}.$suffix"),
                    PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                    PackageManager.DONT_KILL_APP
                )
            }
        }
        prefs.edit().remove(KEY_PENDING_ALIAS).apply()
    }

    fun showMessagingNotification(
        context: Context,
        chatId: String,
        chatTitle: String,
        senderName: String,
        messageId: String,
        body: String,
        channelId: String,
        isGroup: Boolean,
        playSound: Boolean,
        timestampMs: Long,
        avatarBytes: ByteArray? = null
    ) {
        ensureChannels(context)
        val history = appendToHistory(
            context = context,
            chatId = chatId,
            messageId = messageId,
            senderName = senderName,
            body = body,
            timestampMs = timestampMs,
            isSelf = false,
            chatTitle = chatTitle,
            channelId = channelId,
            isGroup = isGroup
        )
        postFromHistory(context, chatId, history, playSound, avatarBytes)
    }

    fun appendSelfReplyAndRefresh(
        context: Context,
        chatId: String,
        replyText: String,
        chatTitle: String,
        channelId: String,
        isGroup: Boolean
    ) {
        val localMsgId = "local_${UUID.randomUUID()}"
        val history = appendToHistory(
            context = context,
            chatId = chatId,
            messageId = localMsgId,
            senderName = "أنت",
            body = replyText,
            timestampMs = System.currentTimeMillis(),
            isSelf = true,
            chatTitle = chatTitle,
            channelId = channelId,
            isGroup = isGroup
        )
        postFromHistory(context, chatId, history, playSound = false, avatarBytes = null)
    }

    private fun postFromHistory(
        context: Context,
        chatId: String,
        entry: JSONObject,
        playSound: Boolean,
        avatarBytes: ByteArray?
    ) {
        val messages = entry.optJSONArray("messages") ?: return
        if (messages.length() == 0) {
            cancelChat(context, chatId)
            return
        }

        val chatTitle = entry.optString("chatTitle", "رسايل")
        val channelId = entry.optString("channelId", CHANNEL_DIRECT)
        val isGroup = entry.optBoolean("isGroup", false)
        val notifId = stableId("chat:$chatId")

        val localUser = Person.Builder().setName("أنت").build()
        val style = NotificationCompat.MessagingStyle(localUser)
            .setGroupConversation(isGroup)
            .setConversationTitle(if (isGroup) chatTitle else null)

        for (i in 0 until messages.length()) {
            val m = messages.optJSONObject(i) ?: continue
            val isSelf = m.optBoolean("isSelf", false)
            val sender = if (isSelf) {
                null
            } else {
                Person.Builder()
                    .setName(m.optString("sender", chatTitle))
                    .setKey("$chatId:${m.optString("sender", chatTitle)}")
                    .build()
            }
            style.addMessage(m.optString("text", ""), m.optLong("ts", System.currentTimeMillis()), sender)
        }

        // الضغط لفتح المحادثة (IMMUTABLE)
        val openIntent = context.packageManager.getLaunchIntentForPackage(context.packageName)?.apply {
            action = ACTION_OPEN_CHAT
            putExtra(EXTRA_CHAT_ID, chatId)
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
        } ?: Intent()
        val openPending = PendingIntent.getActivity(
            context,
            stableId("open:$chatId"),
            openIntent,
            immutableFlags()
        )

        // الرد المباشر من الإشعار — MUST be FLAG_MUTABLE على Android 12+
        val replyIntent = Intent(context, RasayelNotificationActionReceiver::class.java).apply {
            action = ACTION_INLINE_REPLY
            putExtra(EXTRA_CHAT_ID, chatId)
            putExtra(EXTRA_CHAT_TITLE, chatTitle)
            putExtra(EXTRA_CHANNEL_ID, channelId)
            putExtra(EXTRA_IS_GROUP, isGroup)
        }
        val replyPending = PendingIntent.getBroadcast(
            context,
            stableId("reply:$chatId"),
            replyIntent,
            mutableFlags()
        )
        val remoteInput = RemoteInput.Builder(KEY_REPLY_TEXT)
            .setLabel("اكتب ردك...")
            .build()
        val replyAction = NotificationCompat.Action.Builder(
            android.R.drawable.ic_menu_send,
            "رد",
            replyPending
        )
            .addRemoteInput(remoteInput)
            .setAllowGeneratedReplies(true)
            .setSemanticAction(NotificationCompat.Action.SEMANTIC_ACTION_REPLY)
            .setShowsUserInterface(false)
            .build()

        // تحديد كمقروء (IMMUTABLE)
        val readIntent = Intent(context, RasayelNotificationActionReceiver::class.java).apply {
            action = ACTION_MARK_READ
            putExtra(EXTRA_CHAT_ID, chatId)
        }
        val readAction = NotificationCompat.Action.Builder(
            0,
            "تحديد كمقروء",
            PendingIntent.getBroadcast(context, stableId("read:$chatId"), readIntent, immutableFlags())
        )
            .setSemanticAction(NotificationCompat.Action.SEMANTIC_ACTION_MARK_AS_READ)
            .setShowsUserInterface(false)
            .build()

        // كتم المحادثة (IMMUTABLE)
        val muteIntent = Intent(context, RasayelNotificationActionReceiver::class.java).apply {
            action = ACTION_MUTE_CHAT
            putExtra(EXTRA_CHAT_ID, chatId)
        }
        val muteAction = NotificationCompat.Action.Builder(
            0,
            "كتم",
            PendingIntent.getBroadcast(context, stableId("mute:$chatId"), muteIntent, immutableFlags())
        )
            .setShowsUserInterface(false)
            .build()

        // استبدل ic_stat_rasayel بأيقونة الإشعار الأحادية اللون الموجودة في res/drawable
        val smallIconRes = context.resources.getIdentifier("ic_stat_rasayel", "drawable", context.packageName)
            .takeIf { it != 0 } ?: android.R.drawable.stat_notify_chat

        val builder = NotificationCompat.Builder(context, channelId)
            .setSmallIcon(smallIconRes)
            .setColor(CYAN_ACCENT_COLOR)
            .setStyle(style)
            .setCategory(NotificationCompat.CATEGORY_MESSAGE)
            .setPriority(if (channelId == CHANNEL_DIRECT) NotificationCompat.PRIORITY_HIGH else NotificationCompat.PRIORITY_DEFAULT)
            .setGroup(GROUP_MESSAGES)
            .setAutoCancel(true)
            .setOnlyAlertOnce(!playSound)
            .setContentIntent(openPending)
            .addAction(replyAction)
            .addAction(readAction)
            .addAction(muteAction)
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)

        if (!playSound) {
            builder.setSilent(true)
        }

        avatarBytes?.let { bytes ->
            createCircularAvatar(bytes)?.let { builder.setLargeIcon(it) }
        }

        try {
            NotificationManagerCompat.from(context).notify(notifId, builder.build())
            updateSummaryNotification(context, smallIconRes)
        } catch (_: SecurityException) {
            // لم يمنح المستخدم إذن POST_NOTIFICATIONS على Android 13+
        }
    }

    private fun updateSummaryNotification(context: Context, smallIconRes: Int) {
        val prefs = context.getSharedPreferences(PREF_HISTORY, Context.MODE_PRIVATE)
        val count = prefs.all.size
        val nm = NotificationManagerCompat.from(context)

        if (count < 2) {
            nm.cancel(SUMMARY_NOTIFICATION_ID)
            return
        }
        val summary = NotificationCompat.Builder(context, CHANNEL_DIRECT)
            .setSmallIcon(smallIconRes)
            .setColor(CYAN_ACCENT_COLOR)
            .setContentTitle("رسايل")
            .setContentText("لديك $count محادثات غير مقروءة")
            .setStyle(
                NotificationCompat.InboxStyle()
                    .setSummaryText("$count محادثات")
            )
            .setGroup(GROUP_MESSAGES)
            .setGroupSummary(true)
            .setGroupAlertBehavior(NotificationCompat.GROUP_ALERT_CHILDREN)
            .setAutoCancel(true)
            .build()
        try {
            nm.notify(SUMMARY_NOTIFICATION_ID, summary)
        } catch (_: SecurityException) {
        }
    }

    fun cancelChat(context: Context, chatId: String) {
        context.getSharedPreferences(PREF_HISTORY, Context.MODE_PRIVATE)
            .edit()
            .remove(chatId)
            .apply()
        NotificationManagerCompat.from(context).cancel(stableId("chat:$chatId"))

        val smallIconRes = context.resources.getIdentifier("ic_stat_rasayel", "drawable", context.packageName)
            .takeIf { it != 0 } ?: android.R.drawable.stat_notify_chat
        updateSummaryNotification(context, smallIconRes)
    }

    fun revokeMessage(context: Context, chatId: String, messageId: String) {
        val prefs = context.getSharedPreferences(PREF_HISTORY, Context.MODE_PRIVATE)
        val raw = prefs.getString(chatId, null) ?: return
        val entry = JSONObject(raw)
        val oldArr = entry.optJSONArray("messages") ?: return
        val newArr = JSONArray()
        for (i in 0 until oldArr.length()) {
            val item = oldArr.optJSONObject(i) ?: continue
            if (item.optString("id") != messageId) newArr.put(item)
        }
        if (newArr.length() == 0) {
            cancelChat(context, chatId)
            return
        }
        entry.put("messages", newArr)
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
        isGroup: Boolean
    ): JSONObject {
        val prefs = context.getSharedPreferences(PREF_HISTORY, Context.MODE_PRIVATE)
        val entry = prefs.getString(chatId, null)?.let { JSONObject(it) } ?: JSONObject()
        val oldArr = entry.optJSONArray("messages") ?: JSONArray()

        // تجنّب إضافة نفس messageId مرتين في السجل
        val items = mutableListOf<JSONObject>()
        for (i in 0 until oldArr.length()) {
            val obj = oldArr.optJSONObject(i) ?: continue
            if (obj.optString("id") != messageId) items.add(obj)
        }
        items.add(
            JSONObject()
                .put("id", messageId)
                .put("sender", senderName)
                .put("text", body)
                .put("ts", timestampMs)
                .put("isSelf", isSelf)
        )
        val trimmed = if (items.size > MAX_HISTORY_PER_CHAT) {
            items.subList(items.size - MAX_HISTORY_PER_CHAT, items.size)
        } else {
            items
        }
        val finalArr = JSONArray()
        trimmed.forEach { finalArr.put(it) }

        entry.put("chatTitle", chatTitle)
            .put("channelId", channelId)
            .put("isGroup", isGroup)
            .put("messages", finalArr)
        prefs.edit().putString(chatId, entry.toString()).apply()
        return entry
    }

    fun enqueuePendingAction(context: Context, type: String, chatId: String, text: String = "") {
        val prefs = context.getSharedPreferences(PREF_PENDING, Context.MODE_PRIVATE)
        val arr = JSONArray(prefs.getString(KEY_PENDING_LIST, "[]"))
        val actionId = UUID.randomUUID().toString()
        val record = JSONObject()
            .put("actionId", actionId)
            .put("type", type)
            .put("chatId", chatId)
            .put("text", text)
            .put("createdAtMs", System.currentTimeMillis())
        arr.put(record)
        prefs.edit().putString(KEY_PENDING_LIST, arr.toString()).apply()

        // لو محرّك Flutter صاحي، نبّهه فوراً ليُرسل بدون انتظار
        channel?.invokeMethod(
            "onNativePendingAction",
            mapOf("actionId" to actionId, "type" to type, "chatId" to chatId, "text" to text)
        )
    }

    private fun peekPendingActions(context: Context): List> {
        val prefs = context.getSharedPreferences(PREF_PENDING, Context.MODE_PRIVATE)
        val arr = JSONArray(prefs.getString(KEY_PENDING_LIST, "[]"))
        val out = mutableListOf>()
        for (i in 0 until arr.length()) {
            val o = arr.optJSONObject(i) ?: continue
            out.add(
                mapOf(
                    "actionId" to o.optString("actionId"),
                    "type" to o.optString("type"),
                    "chatId" to o.optString("chatId"),
                    "text" to o.optString("text"),
                    "createdAtMs" to o.optLong("createdAtMs")
                )
            )
        }
        return out
    }

    private fun removePendingAction(context: Context, actionId: String) {
        val prefs = context.getSharedPreferences(PREF_PENDING, Context.MODE_PRIVATE)
        val arr = JSONArray(prefs.getString(KEY_PENDING_LIST, "[]"))
        val next = JSONArray()
        for (i in 0 until arr.length()) {
            val o = arr.optJSONObject(i) ?: continue
            if (o.optString("actionId") != actionId) next.put(o)
        }
        prefs.edit().putString(KEY_PENDING_LIST, next.toString()).apply()
    }

    private fun openBatteryUnrestrictedSettings(context: Context) {
        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                data = Uri.parse("package:${context.packageName}")
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
        } else {
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                data = Uri.parse("package:${context.packageName}")
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
        }
        try {
            context.startActivity(intent)
        } catch (_: ActivityNotFoundException) {
            val fallback = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                data = Uri.parse("package:${context.packageName}")
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(fallback)
        }
    }

    /** يفتح شاشة التشغيل التلقائي إن وُجدت في واجهات Transsion XOS / MIUI / ColorOS */
    private fun openManufacturerAutostart(context: Context): Boolean {
        val candidates = listOf(
            ComponentName("com.transsion.phonemaster", "com.cyin.himgr.autostart.AutoStartActivity"),
            ComponentName("com.miui.securitycenter", "com.miui.permcenter.autostart.AutoStartManagementActivity"),
            ComponentName("com.coloros.safecenter", "com.coloros.safecenter.permission.startup.StartupAppListActivity"),
            ComponentName("com.huawei.systemmanager", "com.huawei.systemmanager.optimize.process.ProtectActivity")
        )
        for (component in candidates) {
            val intent = Intent().apply {
                this.component = component
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            try {
                context.startActivity(intent)
                return true
            } catch (_: Exception) {
            }
        }
        return false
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

    private fun stableId(key: String): Int = key.hashCode() and 0x7FFFFFFF

    private fun immutableFlags(): Int =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }

    private fun mutableFlags(): Int =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
}

class RasayelNotificationActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val chatId = intent.getStringExtra(RasayelNotificationBridge.EXTRA_CHAT_ID) ?: return
        when (intent.action) {
            RasayelNotificationBridge.ACTION_INLINE_REPLY -> {
                val replyText = RemoteInput.getResultsFromIntent(intent)
                    ?.getCharSequence(RasayelNotificationBridge.KEY_REPLY_TEXT)
                    ?.toString()
                    ?.trim()
                    .orEmpty()
                if (replyText.isEmpty()) return

                val chatTitle = intent.getStringExtra(RasayelNotificationBridge.EXTRA_CHAT_TITLE) ?: "رسايل"
                val channelId = intent.getStringExtra(RasayelNotificationBridge.EXTRA_CHANNEL_ID)
                    ?: RasayelNotificationBridge.CHANNEL_DIRECT
                val isGroup = intent.getBooleanExtra(RasayelNotificationBridge.EXTRA_IS_GROUP, false)

                // حدّث كارت الإشعار فوراً برسالة "أنت: ..." لإيقاف مؤشر الانتظار في Android
                RasayelNotificationBridge.appendSelfReplyAndRefresh(
                    context = context,
                    chatId = chatId,
                    replyText = replyText,
                    chatTitle = chatTitle,
                    channelId = channelId,
                    isGroup = isGroup
                )
                RasayelNotificationBridge.enqueuePendingAction(context, "reply", chatId, replyText)
            }
            RasayelNotificationBridge.ACTION_MARK_READ -> {
                RasayelNotificationBridge.cancelChat(context, chatId)
                RasayelNotificationBridge.enqueuePendingAction(context, "mark_read", chatId)
            }
            RasayelNotificationBridge.ACTION_MUTE_CHAT -> {
                RasayelNotificationBridge.cancelChat(context, chatId)
                RasayelNotificationBridge.enqueuePendingAction(context, "mute_chat", chatId)
            }
        }
    }
}

الربط جوه MainActivity.kt + تسجيل AndroidManifest.xml
// داخل MainActivity.kt
override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    RasayelNotificationBridge.attach(
        this,
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, RasayelNotificationBridge.METHOD_CHANNEL)
    )
}

override fun onStop() {
    RasayelNotificationBridge.applyPendingLauncherIcon(this)
    super.onStop()
}

override fun onDestroy() {
    RasayelNotificationBridge.detach()
    super.onDestroy()
}

<!-- داخل <application> في android/app/src/main/AndroidManifest.xml -->
<receiver
    android:name=".RasayelNotificationActionReceiver"
    android:exported="false" />

<!-- احذف intent-filter الخاص بـ MAIN/LAUNCHER من <activity android:name=".MainActivity"> -->
<!-- وانقله إلى <activity-alias> حتى لا تظهر أيقونتان للتطبيق على الشاشة الرئيسية! -->
<activity-alias
    android:name=".IconDefault"
    android:enabled="true"
    android:exported="true"
    android:icon="@mipmap/ic_launcher"
    android:roundIcon="@mipmap/ic_launcher_round"
    android:targetActivity=".MainActivity">
    <intent-filter>
        <action android:name="android.intent.action.MAIN" />
        <category android:name="android.intent.category.LAUNCHER" />
    </intent-filter>
</activity-alias>

<activity-alias
    android:name=".IconRoyalGold"
    android:enabled="false"
    android:exported="true"
    android:icon="@mipmap/ic_launcher_gold"
    android:roundIcon="@mipmap/ic_launcher_gold_round"
    android:targetActivity=".MainActivity">
    <intent-filter>
        <action android:name="android.intent.action.MAIN" />
        <category android:name="android.intent.category.LAUNCHER" />
    </intent-filter>
</activity-alias>

<activity-alias
    android:name=".IconNeonCyan"
    android:enabled="false"
    android:exported="true"
    android:icon="@mipmap/ic_launcher_cyan"
    android:roundIcon="@mipmap/ic_launcher_cyan_round"
    android:targetActivity=".MainActivity">
    <intent-filter>
        <action android:name="android.intent.action.MAIN" />
        <category android:name="android.intent.category.LAUNCHER" />
    </intent-filter>
</activity-alias>

ثالثاً: قائمة الضغط المطوّل والتفاعلات (lib/features/chat/widgets/message_context_overlay.dart)
ليه بنفتحها بـ PageRouteBuilder(opaque: false) مش OverlayEntry عادي؟ لأن زر الرجوع في أندرويد بيقفل القائمة بس بسلاسة بدل ما يطرد المستخدم برّه الشات!
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/design_tokens/notif_and_remote_tokens.dart';
import '../../../core/design_tokens/owner_and_overlay_tokens.dart';

class MessageContextAction {
  const MessageContextAction({
    required this.id,
    required this.label,
    required this.icon,
    this.isDestructive = false,
  });

  final String id;
  final String label;
  final IconData icon;
  final bool isDestructive;

  /// يبني الأفعال المتاحة تلقائياً مع احترام نوافذ التعديل والحذف القادمة من السيرفر
  static List<MessageContextAction> buildStandardActions({
    required bool isMine,
    required bool hasText,
    required bool isPinned,
    required bool isStarred,
    required DateTime createdAt,
    required int editWindowSeconds,
    required int deleteEveryoneSeconds,
    DateTime? now,
  }) {
    final currentTime = now ?? DateTime.now();
    final ageSec = currentTime.difference(createdAt).inSeconds;
    final canEdit = isMine && hasText && ageSec <= editWindowSeconds;
    final canDeleteEveryone = isMine && ageSec <= deleteEveryoneSeconds;

    return <MessageContextAction>[
      const MessageContextAction(id: 'reply', label: 'رد', icon: Icons.reply_rounded),
      if (hasText)
        const MessageContextAction(id: 'copy', label: 'نسخ', icon: Icons.copy_rounded),
      const MessageContextAction(id: 'forward', label: 'تحويل', icon: Icons.forward_rounded),
      MessageContextAction(
        id: isPinned ? 'unpin' : 'pin',
        label: isPinned ? 'إلغاء التثبيت' : 'تثبيت',
        icon: Icons.push_pin_outlined,
      ),
      MessageContextAction(
        id: isStarred ? 'unstar' : 'star',
        label: isStarred ? 'إزالة التفضيل' : 'مفضلة',
        icon: isStarred ? Icons.star_rounded : Icons.star_border_rounded,
      ),
      if (canEdit)
        const MessageContextAction(id: 'edit', label: 'تعديل', icon: Icons.edit_outlined),
      if (canDeleteEveryone)
        const MessageContextAction(
          id: 'delete_everyone',
          label: 'حذف للجميع',
          icon: Icons.delete_forever_rounded,
          isDestructive: true,
        ),
      const MessageContextAction(
        id: 'delete_me',
        label: 'حذف لدي فقط',
        icon: Icons.delete_outline_rounded,
        isDestructive: true,
      ),
    ];
  }
}

/// استدعيها عند onLongPress للفقاعة بعد قياس RenderBox.localToGlobal
Future<void> showMessageContextOverlay({
  required BuildContext context,
  required Rect bubbleGlobalRect,
  required Widget bubblePreview,
  required List<String> reactionPalette,
  required Set<String> selectedReactions,
  required List<MessageContextAction> actions,
  required Color accentColor,
  required bool hapticsEnabled,
  required ValueChanged<String> onReactionSelected,
  required ValueChanged<String> onActionSelected,
}) {
  if (hapticsEnabled) HapticFeedback.mediumImpact();

  return Navigator.of(context, rootNavigator: true).push<void>(
    PageRouteBuilder<void>(
      opaque: false,
      barrierDismissible: true,
      transitionDuration:
          const Duration(milliseconds: OwnerAndOverlayTokens.overlayOpenMs),
      reverseTransitionDuration:
          const Duration(milliseconds: OwnerAndOverlayTokens.overlayCloseMs),
      pageBuilder: (routeCtx, animation, _) => _MessageContextOverlayPage(
        bubbleRect: bubbleGlobalRect,
        bubblePreview: bubblePreview,
        reactionPalette: reactionPalette,
        selectedReactions: selectedReactions,
        actions: actions,
        accentColor: accentColor,
        hapticsEnabled: hapticsEnabled,
        animation: animation,
        onReactionSelected: onReactionSelected,
        onActionSelected: onActionSelected,
      ),
    ),
  );
}

class _MessageContextOverlayPage extends StatelessWidget {
  const _MessageContextOverlayPage({
    required this.bubbleRect,
    required this.bubblePreview,
    required this.reactionPalette,
    required this.selectedReactions,
    required this.actions,
    required this.accentColor,
    required this.hapticsEnabled,
    required this.animation,
    required this.onReactionSelected,
    required this.onActionSelected,
  });

  final Rect bubbleRect;
  final Widget bubblePreview;
  final List<String> reactionPalette;
  final Set<String> selectedReactions;
  final List<MessageContextAction> actions;
  final Color accentColor;
  final bool hapticsEnabled;
  final Animation<double> animation;
  final ValueChanged<String> onReactionSelected;
  final ValueChanged<String> onActionSelected;

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final safe = MediaQuery.viewPaddingOf(context);
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final curve = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);

    final estimatedMenuHeight =
        actions.length * OwnerAndOverlayTokens.actionRowHeight + 16.0;
    final reactionNeeded = reactionPalette.isNotEmpty
        ? OwnerAndOverlayTokens.reactionBarHeight + OwnerAndOverlayTokens.overlayGap
        : 0.0;
    final totalBlockHeight =
        reactionNeeded + bubbleRect.height + OwnerAndOverlayTokens.overlayGap + estimatedMenuHeight;

    final minTop = safe.top + OwnerAndOverlayTokens.overlayMargin;
    final maxBottom = screen.height - safe.bottom - OwnerAndOverlayTokens.overlayMargin;
    final availableHeight = math.max(120.0, maxBottom - minTop);

    // ثبّت الفقاعة في مكانها الطبيعي إلا لو الشاشة غير كافية فترفعها بسلاسة
    double bubbleTop = bubbleRect.top;
    if (bubbleTop - reactionNeeded < minTop) {
      bubbleTop = minTop + reactionNeeded;
    }
    if (bubbleTop + bubbleRect.height + OwnerAndOverlayTokens.overlayGap + estimatedMenuHeight >
        maxBottom) {
      bubbleTop = math.max(
        minTop + reactionNeeded,
        maxBottom - estimatedMenuHeight - OwnerAndOverlayTokens.overlayGap - bubbleRect.height,
      );
    }

    final barLeft = (isRtl
            ? bubbleRect.right - math.min(screen.width - 28, reactionPalette.length * 46.0 + 16.0)
            : bubbleRect.left)
        .clamp(
          OwnerAndOverlayTokens.overlayMargin,
          math.max(
            OwnerAndOverlayTokens.overlayMargin,
            screen.width - OwnerAndOverlayTokens.overlayMargin - math.min(screen.width - 28, 320.0),
          ),
        );

    final menuLeft = (isRtl
            ? bubbleRect.right - OwnerAndOverlayTokens.actionMenuWidth
            : bubbleRect.left)
        .clamp(
          OwnerAndOverlayTokens.overlayMargin,
          math.max(
            OwnerAndOverlayTokens.overlayMargin,
            screen.width -
                OwnerAndOverlayTokens.actionMenuWidth -
                OwnerAndOverlayTokens.overlayMargin,
          ),
        );

    final maxMenuRenderHeight = math.max(
      OwnerAndOverlayTokens.actionRowHeight * 2,
      math.min(estimatedMenuHeight, availableHeight - bubbleRect.height - reactionNeeded),
    );

    return Material(
      color: Colors.transparent,
      child: Stack(
        children: [
          // خلفية ضبابية تغلق القائمة بالضغط في أي مكان فارغ
          Positioned.fill(
            child: GestureDetector(
              onTap: () => Navigator.of(context).pop(),
              child: FadeTransition(
                opacity: curve,
                child: BackdropFilter(
                  filter: ImageFilter.blur(
                    sigmaX: OwnerAndOverlayTokens.blurSigma,
                    sigmaY: OwnerAndOverlayTokens.blurSigma,
                  ),
                  child: Container(
                    color: NotifAndRemoteTokens.bgOled
                        .withValues(alpha: OwnerAndOverlayTokens.scrimAlpha),
                  ),
                ),
              ),
            ),
          ),

          // شريط الإيموجي المتتابع (Staggered Scale)
          if (reactionPalette.isNotEmpty)
            Positioned(
              top: math.max(
                minTop,
                bubbleTop -
                    OwnerAndOverlayTokens.reactionBarHeight -
                    OwnerAndOverlayTokens.overlayGap,
              ),
              left: barLeft,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.85, end: 1.0).animate(curve),
                child: FadeTransition(
                  opacity: curve,
                  child: Container(
                    height: OwnerAndOverlayTokens.reactionBarHeight,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      color: NotifAndRemoteTokens.surfaceCard,
                      borderRadius: BorderRadius.circular(
                        OwnerAndOverlayTokens.reactionBarRadius,
                      ),
                      border: Border.all(
                        color: accentColor.withValues(alpha: 0.35),
                        width: OwnerAndOverlayTokens.borderWidth,
                      ),
                    ),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: List<Widget>.generate(reactionPalette.length, (i) {
                          final emoji = reactionPalette[i];
                          final isSelected = selectedReactions.contains(emoji);
                          final start = (i * OwnerAndOverlayTokens.staggerStepFraction)
                              .clamp(0.0, 0.55);
                          final itemAnim = CurvedAnimation(
                            parent: animation,
                            curve: Interval(start, 1.0, curve: Curves.easeOutBack),
                          );
                          return ScaleTransition(
                            scale: itemAnim,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(999),
                              onTap: () {
                                if (hapticsEnabled) HapticFeedback.selectionClick();
                                Navigator.of(context).pop();
                                onReactionSelected(emoji);
                              },
                              child: Container(
                                width: OwnerAndOverlayTokens.reactionItemSize,
                                height: OwnerAndOverlayTokens.reactionItemSize,
                                alignment: Alignment.center,
                                decoration: isSelected
                                    ? BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: accentColor.withValues(alpha: 0.18),
                                      )
                                    : null,
                                child: Text(
                                  emoji,
                                  style: const TextStyle(
                                    fontSize: OwnerAndOverlayTokens.reactionEmojiSize,
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                      ),
                    ),
                  ),
                ),
              ),
            ),

          // نسخة الفقاعة المرفوعة في نفس إحداثياتها بالضبط
          Positioned(
            top: bubbleTop,
            left: bubbleRect.left,
            width: bubbleRect.width,
            child: IgnorePointer(
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.96, end: 1.02).animate(curve),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    boxShadow: [
                      BoxShadow(
                        color: accentColor.withValues(alpha: 0.2),
                        blurRadius: OwnerAndOverlayTokens.previewShadowBlur,
                      ),
                    ],
                  ),
                  child: bubblePreview,
                ),
              ),
            ),
          ),

          // قائمة الأفعال
          Positioned(
            top: totalBlockHeight <= availableHeight
                ? bubbleTop + bubbleRect.height + OwnerAndOverlayTokens.overlayGap
                : math.min(
                    maxBottom - maxMenuRenderHeight,
                    bubbleTop + bubbleRect.height + OwnerAndOverlayTokens.overlayGap,
                  ),
            left: menuLeft,
            width: OwnerAndOverlayTokens.actionMenuWidth,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxMenuRenderHeight),
              child: FadeTransition(
                opacity: curve,
                child: ScaleTransition(
                  scale: Tween<double>(begin: 0.92, end: 1.0).animate(curve),
                  alignment: AlignmentDirectional.topStart,
                  child: Container(
                    decoration: BoxDecoration(
                      color: NotifAndRemoteTokens.surfaceCard,
                      borderRadius: BorderRadius.circular(
                        OwnerAndOverlayTokens.actionMenuRadius,
                      ),
                      border: Border.all(
                        color: NotifAndRemoteTokens.borderSubtle,
                        width: OwnerAndOverlayTokens.borderWidth,
                      ),
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      itemCount: actions.length,
                      separatorBuilder: (_, __) => const Divider(
                        height: 1,
                        color: NotifAndRemoteTokens.borderSubtle,
                      ),
                      itemBuilder: (_, idx) {
                        final act = actions[idx];
                        final fg = act.isDestructive
                            ? NotifAndRemoteTokens.dangerRuby
                            : NotifAndRemoteTokens.textPrimary;
                        return InkWell(
                          onTap: () {
                            if (hapticsEnabled) HapticFeedback.lightImpact();
                            Navigator.of(context).pop();
                            onActionSelected(act.id);
                          },
                          child: SizedBox(
                            height: OwnerAndOverlayTokens.actionRowHeight,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 14),
                              child: Row(
                                children: [
                                  Icon(
                                    act.icon,
                                    size: OwnerAndOverlayTokens.iconSizeMd,
                                    color: act.isDestructive
                                        ? NotifAndRemoteTokens.dangerRuby
                                        : accentColor,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      act.label,
                                      style: TextStyle(
                                        color: fg,
                                        fontSize: OwnerAndOverlayTokens.fontSizeBody,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

رابعاً: شاشة «لوحة تحكم الإمبراطور» (lib/features/admin/owner_console_screen.dart)
(مقفولة بالكامل بـ verifyIsOwner() من السيرفر — Fail-Closed! بتعدّل كل إعدادات app_remote_config لحظياً + حماية تلقائية ضد كسر الألوان أو قفل التطبيق + إطلاق تدريجي + نشر إعلانات + مشاهدة أعطال المستخدمين.)
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/design_tokens/notif_and_remote_tokens.dart';
import '../../core/design_tokens/owner_and_overlay_tokens.dart';
import '../../core/remote_config/remote_config_service.dart';

class ClientErrorLogEntry {
  const ClientErrorLogEntry({
    required this.id,
    required this.appBuild,
    required this.deviceModel,
    required this.osVersion,
    required this.screenName,
    required this.errorMessage,
    required this.createdAt,
  });

  final String id;
  final int appBuild;
  final String deviceModel;
  final String osVersion;
  final String screenName;
  final String errorMessage;
  final DateTime createdAt;
}

class AnnouncementDraft {
  const AnnouncementDraft({
    required this.titleAr,
    required this.bodyAr,
    required this.imageUrl,
    required this.actionLabelAr,
    required this.actionDeepLink,
    required this.durationHours,
    required this.dismissible,
  });

  final String titleAr;
  final String bodyAr;
  final String imageUrl;
  final String actionLabelAr;
  final String actionDeepLink;
  final int durationHours;
  final bool dismissible;
}

/// اربط الواجهة دي بـ Supabase (RPC `is_app_owner`, update `app_remote_config`, insert `app_announcements`, select `client_error_logs`)
abstract interface class OwnerConsoleRepository {
  Future<bool> verifyIsOwner();
  Future<void> saveRemoteConfigPayload(Map<String, dynamic> payload);
  Future<void> publishAnnouncement(AnnouncementDraft draft);
  Future<List<ClientErrorLogEntry>> fetchRecentErrorLogs({int limit});
}

class OwnerConsoleScreen extends StatefulWidget {
  const OwnerConsoleScreen({
    super.key,
    required this.configService,
    required this.repository,
  });

  final RemoteConfigService configService;
  final OwnerConsoleRepository repository;

  @override
  State<OwnerConsoleScreen> createState() => _OwnerConsoleScreenState();
}

class _OwnerConsoleScreenState extends State<OwnerConsoleScreen> {
  static final RegExp _hex6Regex = RegExp(r'^#[0-9A-Fa-f]{6}$');
  static const List<String> _iconAliases = <String>['default', 'royal_gold', 'neon_cyan'];
  static const Map<String, String> _flagLabels = <String, String>{
    'voice_lock_enabled': 'تثبيت تسجيل الصوت (Lock)',
    'stories_enabled': 'الحالات / القصص',
    'calls_enabled': 'المكالمات الصوتية والمرئية',
    'stickers_enabled': 'الملصقات (WebP Stickers)',
    'dynamic_notif_enabled': 'الكبسولة الديناميكية للإشعارات',
    'inline_quick_reply': 'الرد السريع من داخل الإشعار',
    'registration_open': 'فتح تسجيل الحسابات الجديدة',
  };

  bool _checkingAuth = true;
  bool _isOwner = false;
  bool _saving = false;
  bool _publishing = false;
  bool _loadingLogs = false;
  String? _statusMessage;
  bool _statusIsError = false;

  late AppRemoteConfig _initial;
  late bool _maintenanceEnabled;
  late String _launcherIconAlias;
  late Map<String, bool> _flags;
  late Map<String, int> _rollouts;
  List<ClientErrorLogEntry> _errorLogs = const <ClientErrorLogEntry>[];

  // متحكمات حقول الإعدادات
  late final TextEditingController _maintMsgCtrl;
  late final TextEditingController _minBuildCtrl;
  late final TextEditingController _latestBuildCtrl;
  late final TextEditingController _updateUrlCtrl;
  late final TextEditingController _updateMsgCtrl;
  late final TextEditingController _appTitleCtrl;
  late final TextEditingController _devNameCtrl;
  late final TextEditingController _whatsappCtrl;
  late final TextEditingController _accentHexCtrl;
  late final TextEditingController _goldHexCtrl;
  late final TextEditingController _heroUrlCtrl;
  late final TextEditingController _wallUrlCtrl;
  late final TextEditingController _splashUrlCtrl;
  late final TextEditingController _maxVoiceCtrl;
  late final TextEditingController _maxMediaCtrl;
  late final TextEditingController _editWinCtrl;
  late final TextEditingController _delWinCtrl;
  late final TextEditingController _storyTtlCtrl;
  late final TextEditingController _maxFwdCtrl;
  late final TextEditingController _bannerMsCtrl;
  late final TextEditingController _emojisCtrl;
  late final TextEditingController _newRolloutKeyCtrl;

  // متحكمات الإعلانات
  late final TextEditingController _annTitleCtrl;
  late final TextEditingController _annBodyCtrl;
  late final TextEditingController _annImgCtrl;
  late final TextEditingController _annActionLabelCtrl;
  late final TextEditingController _annActionLinkCtrl;
  late final TextEditingController _annHoursCtrl;
  bool _annDismissible = true;

  @override
  void initState() {
    super.initState();
    _initial = widget.configService.current;
    _maintenanceEnabled = _initial.maintenanceEnabled;
    _launcherIconAlias = _iconAliases.contains(_initial.launcherIconAlias)
        ? _initial.launcherIconAlias
        : 'default';
    _flags = Map<String, bool>.from(_initial.flags);
    for (final k in _flagLabels.keys) {
      _flags.putIfAbsent(k, () => true);
    }
    _rollouts = <String, int>{
      'new_voice_ecg': 100,
      'experimental_theme_skin': 0,
      ..._initial.rollouts,
    };

    _maintMsgCtrl = TextEditingController(text: _initial.maintenanceMessageAr);
    _minBuildCtrl = TextEditingController(text: '${_initial.minBuild}');
    _latestBuildCtrl = TextEditingController(text: '${_initial.latestBuild}');
    _updateUrlCtrl = TextEditingController(text: _initial.updateUrl);
    _updateMsgCtrl = TextEditingController(text: _initial.updateMessageAr);
    _appTitleCtrl = TextEditingController(text: _initial.appTitle);
    _devNameCtrl = TextEditingController(text: _initial.developerName);
    _whatsappCtrl = TextEditingController(text: _initial.supportWhatsapp);
    _accentHexCtrl = TextEditingController(text: _colorToHex(_initial.accentColor))
      ..addListener(() => setState(() {}));
    _goldHexCtrl = TextEditingController(text: _colorToHex(_initial.goldColor))
      ..addListener(() => setState(() {}));
    _heroUrlCtrl = TextEditingController(text: _initial.heroBannerUrl);
    _wallUrlCtrl = TextEditingController(text: _initial.chatWallpaperUrl);
    _splashUrlCtrl = TextEditingController(text: _initial.splashOverlayUrl);
    _maxVoiceCtrl = TextEditingController(text: '${_initial.maxVoiceSeconds}');
    _maxMediaCtrl = TextEditingController(text: '${_initial.maxMediaMb}');
    _editWinCtrl = TextEditingController(text: '${_initial.editWindowSeconds}');
    _delWinCtrl = TextEditingController(text: '${_initial.deleteEveryoneSeconds}');
    _storyTtlCtrl = TextEditingController(text: '${_initial.storyTtlHours}');
    _maxFwdCtrl = TextEditingController(text: '${_initial.maxForwardChats}');
    _bannerMsCtrl = TextEditingController(text: '${_initial.notifBannerMs}');
    _emojisCtrl = TextEditingController(text: _initial.reactionPalette.join(', '));
    _newRolloutKeyCtrl = TextEditingController();

    _annTitleCtrl = TextEditingController();
    _annBodyCtrl = TextEditingController();
    _annImgCtrl = TextEditingController();
    _annActionLabelCtrl = TextEditingController();
    _annActionLinkCtrl = TextEditingController();
    _annHoursCtrl = TextEditingController(
      text: '${OwnerAndOverlayTokens.defaultAnnouncementHours}',
    );

    unawaited(_verifyAndLoad());
  }

  Future<void> _verifyAndLoad() async {
    try {
      final verified = await widget.repository.verifyIsOwner();
      if (!mounted) return;
      setState(() {
        _isOwner = verified;
        _checkingAuth = false;
      });
      if (verified) {
        unawaited(_refreshLogs());
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isOwner = false;
        _checkingAuth = false;
      });
    }
  }

  Future<void> _refreshLogs() async {
    setState(() => _loadingLogs = true);
    try {
      final rows = await widget.repository.fetchRecentErrorLogs(
        limit: OwnerAndOverlayTokens.errorLogsLimit,
      );
      if (!mounted) return;
      setState(() => _errorLogs = rows);
    } catch (e) {
      _showFeedback('تعذّر تحميل سجل الأعطال: $e', isError: true);
    } finally {
      if (mounted) setState(() => _loadingLogs = false);
    }
  }

  void _showFeedback(String message, {required bool isError}) {
    if (!mounted) return;
    setState(() {
      _statusMessage = message;
      _statusIsError = isError;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError
            ? NotifAndRemoteTokens.dangerRuby
            : NotifAndRemoteTokens.surfaceCard,
      ),
    );
  }

  bool _isValidHttpsOrEmpty(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return true;
    final uri = Uri.tryParse(trimmed);
    return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
  }

  double _contrastRatio(String rawHex) {
    if (!_hex6Regex.hasMatch(rawHex.trim())) return 0.0;
    final val = int.parse('FF${rawHex.trim().substring(1)}', radix: 16);
    final l1 = Color(val).computeLuminance();
    final l2 = NotifAndRemoteTokens.bgOled.computeLuminance();
    return (math.max(l1, l2) + 0.05) / (math.min(l1, l2) + 0.05);
  }

  String _colorToHex(Color c) {
    final rgb = c.toARGB32() & 0xFFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  int _parseClamped(TextEditingController c, int fallback, int min, int max) =>
      (int.tryParse(c.text.trim()) ?? fallback).clamp(min, max);

  Future<void> _saveConfig() async {
    if (_saving || !_isOwner) return;

    final minBuild = _parseClamped(_minBuildCtrl, _initial.minBuild, 0, 999999);
    final latestBuild = _parseClamped(_latestBuildCtrl, _initial.latestBuild, 0, 999999);
    if (minBuild > latestBuild) {
      _showFeedback(
        'خطأ حرج: min_build أكبر من latest_build — سيقفل التطبيق على المستخدمين!',
        isError: true,
      );
      return;
    }

    final accentHex = _accentHexCtrl.text.trim().toUpperCase();
    final goldHex = _goldHexCtrl.text.trim().toUpperCase();
    if (_contrastRatio(accentHex) < NotifAndRemoteTokens.minWcagContrast ||
        _contrastRatio(goldHex) < NotifAndRemoteTokens.minWcagContrast) {
      _showFeedback(
        'التباين اللوني أقل من ${NotifAndRemoteTokens.minWcagContrast} على خلفية OLED — اختر لوناً أفتح.',
        isError: true,
      );
      return;
    }

    final urls = <String, String>{
      'رابط التحديث': _updateUrlCtrl.text,
      'صورة الواجهة': _heroUrlCtrl.text,
      'خلفية الشات': _wallUrlCtrl.text,
      'شاشة البداية': _splashUrlCtrl.text,
    };
    for (final entry in urls.entries) {
      if (!_isValidHttpsOrEmpty(entry.value)) {
        _showFeedback('${entry.key} يجب أن يبدأ بـ https://', isError: true);
        return;
      }
    }

    final heroUrl = _heroUrlCtrl.text.trim();
    final wallUrl = _wallUrlCtrl.text.trim();
    final splashUrl = _splashUrlCtrl.text.trim();

    // ترقية إصدار الصورة تلقائياً عند تغيير رابطها لضمان تنزيلها فوراً لدى الجميع
    final heroVersion = heroUrl != _initial.heroBannerUrl
        ? _initial.heroBannerVersion + 1
        : _initial.heroBannerVersion;
    final wallVersion = wallUrl != _initial.chatWallpaperUrl
        ? _initial.chatWallpaperVersion + 1
        : _initial.chatWallpaperVersion;
    final splashVersion = splashUrl != _initial.splashOverlayUrl
        ? _initial.splashOverlayVersion + 1
        : _initial.splashOverlayVersion;

    final emojis = _emojisCtrl.text
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .take(12)
        .toList(growable: false);

    final payload = <String, dynamic>{
      'maintenance': <String, dynamic>{
        'enabled': _maintenanceEnabled,
        'message_ar': _maintMsgCtrl.text.trim(),
      },
      'version_gate': <String, dynamic>{
        'min_build': minBuild,
        'latest_build': latestBuild,
        'update_url': _updateUrlCtrl.text.trim(),
        'message_ar': _updateMsgCtrl.text.trim(),
      },
      'branding': <String, dynamic>{
        'app_title': _appTitleCtrl.text.trim(),
        'developer_name': _devNameCtrl.text.trim(),
        'support_whatsapp': _whatsappCtrl.text.trim(),
        'accent_hex': accentHex,
        'gold_hex': goldHex,
        'hero_banner_url': heroUrl,
        'hero_banner_version': heroVersion,
        'chat_wallpaper_url': wallUrl,
        'chat_wallpaper_version': wallVersion,
        'splash_overlay_url': splashUrl,
        'splash_overlay_version': splashVersion,
        'launcher_icon_alias': _launcherIconAlias,
      },
      'limits': <String, dynamic>{
        'max_voice_seconds': _parseClamped(
          _maxVoiceCtrl,
          _initial.maxVoiceSeconds,
          OwnerAndOverlayTokens.maxVoiceSecMin,
          OwnerAndOverlayTokens.maxVoiceSecMax,
        ),
        'max_media_mb': _parseClamped(
          _maxMediaCtrl,
          _initial.maxMediaMb,
          OwnerAndOverlayTokens.maxMediaMbMin,
          OwnerAndOverlayTokens.maxMediaMbMax,
        ),
        'edit_window_seconds': _parseClamped(
          _editWinCtrl,
          _initial.editWindowSeconds,
          0,
          OwnerAndOverlayTokens.maxEditWindowSec,
        ),
        'delete_everyone_seconds': _parseClamped(
          _delWinCtrl,
          _initial.deleteEveryoneSeconds,
          0,
          OwnerAndOverlayTokens.maxDeleteWindowSec,
        ),
        'story_ttl_hours': _parseClamped(
          _storyTtlCtrl,
          _initial.storyTtlHours,
          1,
          OwnerAndOverlayTokens.maxStoryTtlHours,
        ),
        'max_forward_chats': _parseClamped(
          _maxFwdCtrl,
          _initial.maxForwardChats,
          1,
          OwnerAndOverlayTokens.maxForwardChats,
        ),
        'notif_banner_ms': _parseClamped(
          _bannerMsCtrl,
          _initial.notifBannerMs,
          OwnerAndOverlayTokens.minBannerMs,
          OwnerAndOverlayTokens.maxBannerMs,
        ),
        'max_reaction_emojis': emojis.isEmpty ? _initial.reactionPalette : emojis,
      },
      'flags': _flags,
      'rollouts': _rollouts,
    };

    setState(() => _saving = true);
    try {
      await widget.repository.saveRemoteConfigPayload(payload);
      await widget.configService.refresh(force: true);
      if (!mounted) return;
      _initial = widget.configService.current;
      _showFeedback('تم حفظ الإعدادات وبثّها لحظياً عبر Realtime.', isError: false);
    } catch (e) {
      _showFeedback('فشل الحفظ: $e', isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _publishAnnouncement() async {
    if (_publishing || !_isOwner) return;
    final title = _annTitleCtrl.text.trim();
    final body = _annBodyCtrl.text.trim();
    if (title.isEmpty || body.isEmpty) {
      _showFeedback('اكتب عنوان الإعلان ونصه أولاً.', isError: true);
      return;
    }
    if (!_isValidHttpsOrEmpty(_annImgCtrl.text)) {
      _showFeedback('رابط صورة الإعلان يجب أن يبدأ بـ https://', isError: true);
      return;
    }
    final hours = _parseClamped(
      _annHoursCtrl,
      OwnerAndOverlayTokens.defaultAnnouncementHours,
      1,
      OwnerAndOverlayTokens.maxAnnouncementHours,
    );

    setState(() => _publishing = true);
    try {
      await widget.repository.publishAnnouncement(
        AnnouncementDraft(
          titleAr: title,
          bodyAr: body,
          imageUrl: _annImgCtrl.text.trim(),
          actionLabelAr: _annActionLabelCtrl.text.trim(),
          actionDeepLink: _annActionLinkCtrl.text.trim(),
          durationHours: hours,
          dismissible: _annDismissible,
        ),
      );
      _annTitleCtrl.clear();
      _annBodyCtrl.clear();
      _annImgCtrl.clear();
      _annActionLabelCtrl.clear();
      _annActionLinkCtrl.clear();
      _showFeedback('تم نشر الإعلان لجميع المستخدمين.', isError: false);
    } catch (e) {
      _showFeedback('فشل نشر الإعلان: $e', isError: true);
    } finally {
      if (mounted) setState(() => _publishing = false);
    }
  }

  @override
  void dispose() {
    for (final c in <TextEditingController>[
      _maintMsgCtrl,
      _minBuildCtrl,
      _latestBuildCtrl,
      _updateUrlCtrl,
      _updateMsgCtrl,
      _appTitleCtrl,
      _devNameCtrl,
      _whatsappCtrl,
      _accentHexCtrl,
      _goldHexCtrl,
      _heroUrlCtrl,
      _wallUrlCtrl,
      _splashUrlCtrl,
      _maxVoiceCtrl,
      _maxMediaCtrl,
      _editWinCtrl,
      _delWinCtrl,
      _storyTtlCtrl,
      _maxFwdCtrl,
      _bannerMsCtrl,
      _emojisCtrl,
      _newRolloutKeyCtrl,
      _annTitleCtrl,
      _annBodyCtrl,
      _annImgCtrl,
      _annActionLabelCtrl,
      _annActionLinkCtrl,
      _annHoursCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.configService.current.accentColor;
    final gold = widget.configService.current.goldColor;

    if (_checkingAuth) {
      return Scaffold(
        backgroundColor: NotifAndRemoteTokens.bgOled,
        body: Center(child: CircularProgressIndicator(color: accent)),
      );
    }

    if (!_isOwner) {
      return Scaffold(
        backgroundColor: NotifAndRemoteTokens.bgOled,
        appBar: AppBar(
          backgroundColor: NotifAndRemoteTokens.bgOled,
          foregroundColor: NotifAndRemoteTokens.textPrimary,
          title: const Text('صلاحية مرفوضة'),
        ),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(OwnerAndOverlayTokens.pagePaddingH),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.lock_person_rounded,
                  size: 48,
                  color: NotifAndRemoteTokens.dangerRuby,
                ),
                SizedBox(height: OwnerAndOverlayTokens.fieldGap),
                Text(
                  'هذه اللوحة محمية بصلاحيات المالك فقط من السيرفر.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: NotifAndRemoteTokens.textMuted),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        backgroundColor: NotifAndRemoteTokens.bgOled,
        appBar: AppBar(
          backgroundColor: NotifAndRemoteTokens.bgOled,
          foregroundColor: NotifAndRemoteTokens.textPrimary,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'لوحة تحكم المطور',
                style: TextStyle(fontSize: OwnerAndOverlayTokens.fontSizeTitle),
              ),
              Text(
                '${_initial.developerName} · v${_initial.version}',
                style: TextStyle(
                  fontSize: OwnerAndOverlayTokens.fontSizeXs,
                  color: gold,
                ),
              ),
            ],
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: FilledButton.icon(
                onPressed: _saving ? null : _saveConfig,
                style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: NotifAndRemoteTokens.bgOled,
                ),
                icon: const Icon(Icons.cloud_upload_rounded, size: OwnerAndOverlayTokens.iconSizeSm),
                label: Text(_saving ? 'جارٍ البث...' : 'حفظ وبث'),
              ),
            ),
          ],
          bottom: TabBar(
            isScrollable: true,
            indicatorColor: accent,
            labelColor: accent,
            unselectedLabelColor: NotifAndRemoteTokens.textMuted,
            tabs: const [
              Tab(text: 'التحكم'),
              Tab(text: 'الهوية والحدود'),
              Tab(text: 'الإطلاق التدريجي'),
              Tab(text: 'الإعلانات والأعطال'),
            ],
          ),
        ),
        body: Column(
          children: [
            if (_statusMessage != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                color: (_statusIsError ? NotifAndRemoteTokens.dangerRuby : accent)
                    .withValues(alpha: 0.14),
                child: Text(
                  _statusMessage!,
                  style: TextStyle(
                    fontSize: OwnerAndOverlayTokens.fontSizeSm,
                    color: _statusIsError ? NotifAndRemoteTokens.dangerRuby : accent,
                  ),
                ),
              ),
            Expanded(
              child: TabBarView(
                children: [
                  _buildControlTab(accent),
                  _buildBrandingAndLimitsTab(accent),
                  _buildRolloutsTab(accent),
                  _buildAnnouncementsAndLogsTab(accent, gold),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildControlTab(Color accent) {
    final minVal = int.tryParse(_minBuildCtrl.text.trim()) ?? 0;
    final latestVal = int.tryParse(_latestBuildCtrl.text.trim()) ?? 0;
    final lockoutRisk = minVal > latestVal;

    return ListView(
      padding: const EdgeInsets.symmetric(
        horizontal: OwnerAndOverlayTokens.pagePaddingH,
        vertical: OwnerAndOverlayTokens.pagePaddingV,
      ),
      children: [
        _sectionCard(
          title: 'وضع الصيانة الفوري',
          child: Column(
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                activeThumbColor: NotifAndRemoteTokens.dangerRuby,
                title: const Text(
                  'تفعيل وضع الصيانة',
                  style: TextStyle(color: NotifAndRemoteTokens.textPrimary),
                ),
                subtitle: const Text(
                  'يمنع الدخول مؤقتاً ويُظهر الرسالة لجميع المستخدمين',
                  style: TextStyle(
                    color: NotifAndRemoteTokens.textMuted,
                    fontSize: OwnerAndOverlayTokens.fontSizeSm,
                  ),
                ),
                value: _maintenanceEnabled,
                onChanged: (v) => setState(() => _maintenanceEnabled = v),
              ),
              const SizedBox(height: OwnerAndOverlayTokens.fieldGap),
              _darkField('رسالة الصيانة للمستخدمين', _maintMsgCtrl, maxLines: 2),
            ],
          ),
        ),
        const SizedBox(height: OwnerAndOverlayTokens.sectionGap),
        _sectionCard(
          title: 'بوابة الإصدارات والتحديث',
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(child: _numberField('min_build (إجباري)', _minBuildCtrl)),
                  const SizedBox(width: OwnerAndOverlayTokens.fieldGap),
                  Expanded(child: _numberField('latest_build (الأحدث)', _latestBuildCtrl)),
                ],
              ),
              if (lockoutRisk) ...[
                const SizedBox(height: 8),
                const Text(
                  'تحذير: min_build أعلى من latest_build — سيمنع الحفظ لحماية المستخدمين.',
                  style: TextStyle(
                    color: NotifAndRemoteTokens.dangerRuby,
                    fontSize: OwnerAndOverlayTokens.fontSizeSm,
                  ),
                ),
              ],
              const SizedBox(height: OwnerAndOverlayTokens.fieldGap),
              _darkField('رابط التحميل (https://...)', _updateUrlCtrl),
              const SizedBox(height: OwnerAndOverlayTokens.fieldGap),
              _darkField('رسالة التحديث', _updateMsgCtrl, maxLines: 2),
            ],
          ),
        ),
        const SizedBox(height: OwnerAndOverlayTokens.sectionGap),
        _sectionCard(
          title: 'مفاتيح التشغيل والإيقاف الفوري (Kill Switches)',
          child: Column(
            children: _flagLabels.entries.map((entry) {
              return SwitchListTile(
                contentPadding: EdgeInsets.zero,
                activeThumbColor: accent,
                title: Text(
                  entry.value,
                  style: const TextStyle(color: NotifAndRemoteTokens.textPrimary),
                ),
                subtitle: Text(
                  entry.key,
                  style: const TextStyle(
                    color: NotifAndRemoteTokens.textMuted,
                    fontSize: OwnerAndOverlayTokens.fontSizeXs,
                  ),
                ),
                value: _flags[entry.key] ?? true,
                onChanged: (v) => setState(() => _flags[entry.key] = v),
              );
            }).toList(growable: false),
          ),
        ),
      ],
    );
  }

  Widget _buildBrandingAndLimitsTab(Color accent) {
    final accentRatio = _contrastRatio(_accentHexCtrl.text);
    final goldRatio = _contrastRatio(_goldHexCtrl.text);

    return ListView(
      padding: const EdgeInsets.symmetric(
        horizontal: OwnerAndOverlayTokens.pagePaddingH,
        vertical: OwnerAndOverlayTokens.pagePaddingV,
      ),
      children: [
        _sectionCard(
          title: 'الهوية البصرية والدعم الفني',
          child: Column(
            children: [
              _darkField('اسم التطبيق', _appTitleCtrl),
              const SizedBox(height: OwnerAndOverlayTokens.fieldGap),
              _darkField('اسم المطور', _devNameCtrl),
              const SizedBox(height: OwnerAndOverlayTokens.fieldGap),
              _darkField('رقم دعم الواتساب', _whatsappCtrl),
              const SizedBox(height: OwnerAndOverlayTokens.fieldGap),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _darkField('لون الأكسنت (#RRGGBB)', _accentHexCtrl),
                        const SizedBox(height: 4),
                        _contrastBadge('تباين WCAG', accentRatio),
                      ],
                    ),
                  ),
                  const SizedBox(width: OwnerAndOverlayTokens.fieldGap),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _darkField('اللون الذهبي (#RRGGBB)', _goldHexCtrl),
                        const SizedBox(height: 4),
                        _contrastBadge('تباين WCAG', goldRatio),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: OwnerAndOverlayTokens.fieldGap),
              InputDecorator(
                decoration: _fieldDecoration('أيقونة الشاشة الرئيسية (تُطبَّق عند الخروج)'),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _launcherIconAlias,
                    dropdownColor: NotifAndRemoteTokens.surfaceCard,
                    style: const TextStyle(color: NotifAndRemoteTokens.textPrimary),
                    items: _iconAliases
                        .map((a) => DropdownMenuItem(value: a, child: Text(a)))
                        .toList(growable: false),
                    onChanged: (v) {
                      if (v != null) setState(() => _launcherIconAlias = v);
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: OwnerAndOverlayTokens.sectionGap),
        _sectionCard(
          title: 'صور الواجهة عن بُعد (ترقية الإصدار تلقائية)',
          child: Column(
            children: [
              _darkField('صورة البانر الرئيسي (v${_initial.heroBannerVersion})', _heroUrlCtrl),
              const SizedBox(height: OwnerAndOverlayTokens.fieldGap),
              _darkField('خلفية المحادثات (v${_initial.chatWallpaperVersion})', _wallUrlCtrl),
              const SizedBox(height: OwnerAndOverlayTokens.fieldGap),
              _darkField('صورة شاشة البداية (v${_initial.splashOverlayVersion})', _splashUrlCtrl),
            ],
          ),
        ),
        const SizedBox(height: OwnerAndOverlayTokens.sectionGap),
        _sectionCard(
          title: 'الحدود التشغيلية والتفاعلات',
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(child: _numberField('أقصى فويس (ث)', _maxVoiceCtrl)),
                  const SizedBox(width: OwnerAndOverlayTokens.fieldGap),
                  Expanded(child: _numberField('أقصى ملف (MB)', _maxMediaCtrl)),
                ],
              ),
              const SizedBox(height: OwnerAndOverlayTokens.fieldGap),
              Row(
                children: [
                  Expanded(child: _numberField('نافذة التعديل (ث)', _editWinCtrl)),
                  const SizedBox(width: OwnerAndOverlayTokens.fieldGap),
                  Expanded(child: _numberField('حذف للجميع (ث)', _delWinCtrl)),
                ],
              ),
              const SizedBox(height: OwnerAndOverlayTokens.fieldGap),
              Row(
                children: [
                  Expanded(child: _numberField('بقاء الحالة (س)', _storyTtlCtrl)),
                  const SizedBox(width: OwnerAndOverlayTokens.fieldGap),
                  Expanded(child: _numberField('أقصى تحويل شات', _maxFwdCtrl)),
                ],
              ),
              const SizedBox(height: OwnerAndOverlayTokens.fieldGap),
              _numberField('مدة كبسولة الإشعار (مللي ثانية)', _bannerMsCtrl),
              const SizedBox(height: OwnerAndOverlayTokens.fieldGap),
              _darkField('إيموجي التفاعلات (مفصولة بفاصلة)', _emojisCtrl),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildRolloutsTab(Color accent) {
    final keys = _rollouts.keys.toList(growable: false);
    return ListView(
      padding: const EdgeInsets.symmetric(
        horizontal: OwnerAndOverlayTokens.pagePaddingH,
        vertical: OwnerAndOverlayTokens.pagePaddingV,
      ),
      children: [
        _sectionCard(
          title: 'الإطلاق التدريجي (Canary Rollout %)',
          child: Column(
            children: [
              ...keys.map((key) {
                final pct = _rollouts[key] ?? 0;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              key,
                              style: const TextStyle(color: NotifAndRemoteTokens.textPrimary),
                            ),
                          ),
                          Text(
                            '$pct%',
                            style: TextStyle(color: accent, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                      Slider(
                        value: pct.toDouble(),
                        min: 0,
                        max: 100,
                        divisions: 20,
                        activeColor: accent,
                        inactiveColor: NotifAndRemoteTokens.surfaceInput,
                        onChanged: (v) => setState(() => _rollouts[key] = v.round()),
                      ),
                    ],
                  ),
                );
              }),
              const Divider(color: NotifAndRemoteTokens.borderSubtle),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: _darkField('إضافة مفتاح جديد (مثال: ai_summary)', _newRolloutKeyCtrl)),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    style: IconButton.styleFrom(backgroundColor: accent),
                    onPressed: () {
                      final key = _newRolloutKeyCtrl.text.trim();
                      if (key.isNotEmpty) {
                        setState(() {
                          _rollouts.putIfAbsent(key, () => 0);
                          _newRolloutKeyCtrl.clear();
                        });
                      }
                    },
                    icon: const Icon(Icons.add_rounded, color: NotifAndRemoteTokens.bgOled),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAnnouncementsAndLogsTab(Color accent, Color gold) {
    return ListView(
      padding: const EdgeInsets.symmetric(
        horizontal: OwnerAndOverlayTokens.pagePaddingH,
        vertical: OwnerAndOverlayTokens.pagePaddingV,
      ),
      children: [
        _sectionCard(
          title: 'نشر إعلان أو لافتة فورية',
          child: Column(
            children: [
              _darkField('العنوان', _annTitleCtrl),
              const SizedBox(height: OwnerAndOverlayTokens.fieldGap),
              _darkField('محتوى الإعلان', _annBodyCtrl, maxLines: 3),
              const SizedBox(height: OwnerAndOverlayTokens.fieldGap),
              _darkField('رابط صورة اختيارية (https://...)', _annImgCtrl),
              const SizedBox(height: OwnerAndOverlayTokens.fieldGap),
              Row(
                children: [
                  Expanded(child: _darkField('نص الزر', _annActionLabelCtrl)),
                  const SizedBox(width: OwnerAndOverlayTokens.fieldGap),
                  Expanded(child: _numberField('المدة (ساعات)', _annHoursCtrl)),
                ],
              ),
              const SizedBox(height: OwnerAndOverlayTokens.fieldGap),
              _darkField('Deep Link اختياري', _annActionLinkCtrl),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                activeThumbColor: gold,
                title: const Text(
                  'قابل للإغلاق من المستخدم',
                  style: TextStyle(color: NotifAndRemoteTokens.textPrimary),
                ),
                value: _annDismissible,
                onChanged: (v) => setState(() => _annDismissible = v),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                height: OwnerAndOverlayTokens.buttonHeight,
                child: FilledButton.icon(
                  onPressed: _publishing ? null : _publishAnnouncement,
                  style: FilledButton.styleFrom(
                    backgroundColor: gold,
                    foregroundColor: NotifAndRemoteTokens.bgOled,
                  ),
                  icon: const Icon(Icons.campaign_rounded),
                  label: Text(_publishing ? 'جارٍ النشر...' : 'نشر الإعلان الآن'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: OwnerAndOverlayTokens.sectionGap),
        _sectionCard(
          title: 'آخر أعطال الأجهزة (client_error_logs)',
          trailing: IconButton(
            onPressed: _loadingLogs ? null : _refreshLogs,
            icon: Icon(Icons.refresh_rounded, color: accent),
          ),
          child: _loadingLogs
              ? Center(child: CircularProgressIndicator(color: accent))
              : _errorLogs.isEmpty
                  ? const Text(
                      'لا توجد أعطال مسجّلة حالياً.',
                      style: TextStyle(color: NotifAndRemoteTokens.textMuted),
                    )
                  : Column(
                      children: _errorLogs.map((log) {
                        return Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: NotifAndRemoteTokens.surfaceInput,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: NotifAndRemoteTokens.borderSubtle),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'build ${log.appBuild} · ${log.deviceModel} · ${log.osVersion}',
                                style: TextStyle(
                                  color: gold,
                                  fontSize: OwnerAndOverlayTokens.fontSizeXs,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'الشاشة: ${log.screenName}',
                                style: const TextStyle(
                                  color: NotifAndRemoteTokens.textMuted,
                                  fontSize: OwnerAndOverlayTokens.fontSizeXs,
                                ),
                              ),
                              const SizedBox(height: 4),
                              SelectableText(
                                log.errorMessage,
                                style: const TextStyle(
                                  color: NotifAndRemoteTokens.textPrimary,
                                  fontSize: OwnerAndOverlayTokens.fontSizeSm,
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(growable: false),
                    ),
        ),
      ],
    );
  }

  Widget _contrastBadge(String label, double ratio) {
    final ok = ratio >= NotifAndRemoteTokens.minWcagContrast;
    final color = ok ? NotifAndRemoteTokens.defaultCyan : NotifAndRemoteTokens.dangerRuby;
    return Text(
      '$label: ${ratio.toStringAsFixed(2)} ${ok ? '✓ مقروء' : '✗ ضعيف'}',
      style: TextStyle(color: color, fontSize: OwnerAndOverlayTokens.fontSizeXs),
    );
  }

  Widget _sectionCard({required String title, required Widget child, Widget? trailing}) {
    return Container(
      padding: const EdgeInsets.all(OwnerAndOverlayTokens.cardPadding),
      decoration: BoxDecoration(
        color: NotifAndRemoteTokens.surfaceCard,
        borderRadius: BorderRadius.circular(OwnerAndOverlayTokens.cardRadius),
        border: Border.all(
          color: NotifAndRemoteTokens.borderSubtle,
          width: OwnerAndOverlayTokens.borderWidth,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: NotifAndRemoteTokens.textPrimary,
                    fontSize: OwnerAndOverlayTokens.fontSizeBody,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (trailing != null) trailing,
            ],
          ),
          const SizedBox(height: OwnerAndOverlayTokens.fieldGap),
          child,
        ],
      ),
    );
  }

  Widget _darkField(String label, TextEditingController controller, {int maxLines = 1}) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      style: const TextStyle(color: NotifAndRemoteTokens.textPrimary),
      decoration: _fieldDecoration(label),
    );
  }

  Widget _numberField(String label, TextEditingController controller) {
    return TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      style: const TextStyle(color: NotifAndRemoteTokens.textPrimary),
      decoration: _fieldDecoration(label),
    );
  }

  InputDecoration _fieldDecoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: NotifAndRemoteTokens.textMuted),
      filled: true,
      fillColor: NotifAndRemoteTokens.surfaceInput,
      isDense: true,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: NotifAndRemoteTokens.borderSubtle),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: NotifAndRemoteTokens.borderSubtle),
      ),
    );
  }
}

خامساً: دورة الحياة المتكاملة + 7 أخطاء قاتلة في الطبقة الثالثة
ربط دورة الحياة (AppLifecycleState) عشان ولا رد ولا إشعار يضيع
 * عند فتح التطبيق (bootstrap): شغّل peekPendingActions() من MethodChannel('rasayel/native_bridge') ← لكل إجراء:
   * لو reply: أضفه إلى OfflineOutboxQueue (ولا تنادِ ackPendingAction إلا بعد حفظه في الطابور بنجاح!).
   * لو mark_read: حدّث last_read_at على السيرفر وامسح الإشعار ثم ackPendingAction.
   * لو mute_chat: فعّل كتم المحادثة ثم ackPendingAction.
 * عند العودة من الخلفية (resumed): شغّل remoteConfigService.refresh() + outboxQueue.drainDue() + peekPendingActions().
 * عند تغيّر remoteConfig.launcherIconAlias: استدعِ scheduleLauncherIcon(alias) فقط؛ وKotlin يطبّقها أوتوماتيك جوه MainActivity.onStop().
الأخطاء الـ 7 اللي ممنوع «إنستيك» يقع فيها
 * ترك <intent-filter> الـ LAUNCHER جوه <activity> مع <activity-alias>: بيطلع للمستخدم أيقونتين للتطبيق على الموبايل!
 * استخدام FLAG_IMMUTABLE مع RemoteInput: على Android 12+، زر «رد» من الإشعار بيفشل بصمت ومبيبعتش حاجة!
 * استعمال Math.abs(hashCode) كـ requestCode: لو hashCode == Int.MIN_VALUE بيطلع سالب ويعمل تصادم. الحل: hashCode() and 0x7FFFFFFF.
 * مسح السجل في peekPendingActions قبل حفظه في Flutter: لو التطبيق قفل لحظة القراءة، رد المستخدم بيضيع للأبد. الحل: peek + ack!
 * تغيير launcher_icon_alias من قيمة عشوائية من السيرفر: الحل: القائمة البيضاء ALLOWED_ICON_ALIASES فقط.
 * رفع min_build فوق latest_build في لوحة المالك: بتقفل تطبيقك على كل المستخدمين فوراً! (OwnerConsoleScreen بتمنعها برمجياً).
 * إخفاء زر «تعديل / حذف للجميع» في Flutter بس: لو ما فرضتش نفس النافذة الزمنية جوه Postgres RLS / RPC، أي حد معدّل للتطبيق يقدر يعدّل رسائل قديمة.
سادساً: برومبت المرحلة الثالثة الجاهز للّصق في «إنستيك»
> انسخ النص ده وابعته لـ إنستيك بعد ما ينتهي من المرحلة الثانية:
> "نُكمّل المرحلة الثالثة والأخيرة لتطبيق رسايل (Flutter + Supabase + Kotlin Native، عربي RTL، OLED #030306 مع السياني #00E5FF، صفر مكتبات خارجية جديدة، صفر أرقام سائبة برّه design_tokens، وصفر كسر للاختبارات).
> المطلوب تنفيذه:
>  * أضف lib/core/design_tokens/owner_and_overlay_tokens.dart.
>  * أضف RasayelNotificationBridge.kt + RasayelNotificationActionReceiver (مع مطابقة package الفعلي للمشروع وربط ic_stat_rasayel بأيقونة الإشعار الأحادية الحالية)، وسجّل القنوات المرقّمة (direct_messages_v1, group_messages_v1, calls_v1, reactions_v1, announcements_v1, media_upload_v1) وMessagingStyle بسجل آخر 8 رسائل + RemoteInput بـ FLAG_MUTABLE + mark_read/mute بـ FLAG_IMMUTABLE + revokeMessageNotification + طابور peekPendingActions/ackPendingAction + scheduleLauncherIcon (قائمة بيضاء وتُطبّق في MainActivity.onStop() فقط) + إعدادات البطارية/التشغيل التلقائي.
>  * حدّث AndroidManifest.xml بتسجيل RasayelNotificationActionReceiver (exported="false") ونقل MAIN/LAUNCHER إلى <activity-alias> (.IconDefault, .IconRoyalGold, .IconNeonCyan).
>  * أضف lib/features/chat/widgets/message_context_overlay.dart بـ PageRouteBuilder(opaque: false)، رفع الفقاعة في مكانها عبر RenderBox.localToGlobal، خلفية ضبابية، إيموجي متتابعة من remoteConfig.reactionPalette، وتفعيل MessageContextAction.buildStandardActions بنوافذ editWindowSeconds وdeleteEveryoneSeconds.
>  * أضف lib/features/admin/owner_console_screen.dart مربوطة بـ Supabase (is_app_owner() RPC، app_remote_config, app_announcements, client_error_logs) مع منع min_build > latest_build، فحص WCAG حي، وترقية إصدار صور الواجهة تلقائياً عند تعديل الرابط.
>  * اربط peekPendingActions/ackPendingAction بدورة حياة التطبيق (bootstrap + resumed) مع OfflineOutboxQueue، وشغّل اختبارات وحدة + تحقق:
>    * MessageContextAction.buildStandardActions يُخفي edit وdelete_everyone فور انتهاء نافذة السيرفر.
>    * OwnerConsoleScreen يعرض شاشة رفض الصلاحية عند رجوع verifyIsOwner() == false.
>    * منع الحفظ عند min_build > latest_build أو عند تباين لوني < 4.5.
>    * شغّل flutter analyze وflutter test وأعطني الأرقام الدقيقة."
> 
كده إنستيك معاه المرجع الكامل للثلاث طبقات من أول لمسة إصبع على زر الريكورد لحد الإشعارات الأصلية بـ Kotlin ولوحة تحكمك الكاملة على السيرفر. لو فيه ملف معين عندك في المشروع عايز نكتبله كود الربط (Adapter) المباشر عليه — ابعت اسمه أو مقتطف منه وهظبّطهولك على مقاسه بالظبط.

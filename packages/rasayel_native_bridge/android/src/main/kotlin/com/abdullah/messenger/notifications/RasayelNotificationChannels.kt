package com.abdullah.messenger.notifications

import android.app.NotificationChannel
import android.app.NotificationChannelGroup
import android.app.NotificationManager
import android.content.Context
import android.media.AudioAttributes
import android.net.Uri
import android.os.Build
import android.provider.Settings

/// قنوات الرسائل: الترحيل من `messages_channel_v2` للقنوات المُصدَّرة `*_v1`.
///
/// أندرويد بيثبّت إعدادات القناة أول ما تتعمل: مفيش رفع أهمية بعد كده،
/// وتغيير الصوت بيتم تجاهله. عشان كده الترحيل لازم:
///  * يقرا القناة القديمة **قبل** أي مسح، وينقل أهميتها وصوتها واهتزازها
///    وكتمها زي ما هي (اختيار المستخدم مش حاجة نتجاوزه).
///  * مايعملش كل البدائل من الأول: القنوات الزيادة بتزحم شاشة إعدادات
///    النظام، والمستخدم مش عارف يختار أنهي واحدة.
class RasayelNotificationChannels(
    private val context: Context,
    private val flags: NotificationFlagStore,
) {

    private val nm: NotificationManager? =
        context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager

    /// القنوات اللي مش بتاعة الرسائل (مكالمات/تفاعلات/رفع/إعلانات) + مجموعة
    /// الرسائل + الترحيل. الرسائل نفسها بتتعمل عند أول استخدام.
    fun ensureBaseChannels() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = nm ?: return
        ensureMessageGroup()

        val ringtone = android.media.RingtoneManager.getDefaultUri(
            android.media.RingtoneManager.TYPE_RINGTONE,
        )
        val ringtoneAttrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()

        // قناة إشعارات FCM: النظام (Google Play Services) هو اللي بيرسم
        // إشعار الرسالة لما التطبيق مقفول، على القناة اللي في
        // `AndroidManifest`/`default_notification_channel_id` و
        // `channel_id` في حمولة FCM — وهي `messages_channel_v2`.
        //
        // قبل كده القناة دي كانت بتتعمل من Flutter بس (في init بتاع
        // flutter_local_notifications)، يعني على تنصيب جديد أو بعد مسح
        // بيانات التطبيق وقبل أول فتح للواجهة، إشعار البوش كان بيقع على
        // قناة النظام الاحتياطية — وهي **صامتة** على أندرويد ٨+، وممكن
        // تترمي خالص. هنا بتتعمل بأعلى أهمية وبصوت الإشعار الافتراضي من
        // غير ما نلمس قناة موجودة (اختيار المستخدم بيتحفظ في النظام ومش
        // بنغيّره).
        val fcmChannel = NotificationChannel(
            LEGACY_CHANNEL_V2,
            "الرسايل (إشعارات النظام)",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "إشعارات الرسايل اللي بيوصلها النظام والتطبيق مقفول"
            group = GROUP_MESSAGES
            setSound(
                Settings.System.DEFAULT_NOTIFICATION_URI,
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_NOTIFICATION_COMMUNICATION_INSTANT)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build(),
            )
            enableVibration(true)
            enableLights(true)
            setShowBadge(true)
            lockscreenVisibility = android.app.Notification.VISIBILITY_PRIVATE
        }

        // نسختين من قناة النظام للوضعين اللي المستخدم بيختارهم في الإعدادات
        // (patch_215): «صامت» بيبان من غير رنة، و«باهت» بيبان في الدرج من
        // غير نافذة فوق الشاشة. قبل كده الإشعار اللي النظام بيرسمه والتطبيق
        // مقفول كان بيرن دايمًا، حتى لو المستخدم قافل الصوت أو مختار صامت.
        //
        // الأسماء هنا **لازم** تطابق `_shared/push_alert_mode.ts` (اللي
        // بيختار القناة في حمولة FCM) — عقد بيتأكد في
        // `test/notification_channel_contract_test.dart`.
        val fcmSilentChannel = NotificationChannel(
            FCM_CHANNEL_SILENT,
            "الرسايل (من غير صوت)",
            NotificationManager.IMPORTANCE_DEFAULT,
        ).apply {
            description = "إشعارات الرسايل من غير رنة — صوت الإشعار مقفول من إعدادات التطبيق"
            group = GROUP_MESSAGES
            setSound(null, null)
            enableVibration(false)
            enableLights(true)
            setShowBadge(true)
            lockscreenVisibility = android.app.Notification.VISIBILITY_PRIVATE
        }

        val fcmQuietChannel = NotificationChannel(
            FCM_CHANNEL_QUIET,
            "الرسايل (باهت)",
            NotificationManager.IMPORTANCE_LOW,
        ).apply {
            description = "إشعارات الرسايل في الدرج بس، من غير نافذة فوق الشاشة"
            group = GROUP_MESSAGES
            setSound(null, null)
            enableVibration(false)
            enableLights(false)
            setShowBadge(true)
            lockscreenVisibility = android.app.Notification.VISIBILITY_PRIVATE
        }

        val wanted = listOf(
            fcmChannel,
            fcmSilentChannel,
            fcmQuietChannel,
            NotificationChannel(
                RasayelNotificationBridge.CHANNEL_CALLS,
                "المكالمات الواردة",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = "تنبيهات المكالمات الصوتية والمرئية"
                setSound(ringtone, ringtoneAttrs)
                enableVibration(true)
                lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
            },
            NotificationChannel(
                RasayelNotificationBridge.CHANNEL_REACTIONS,
                "التفاعلات",
                NotificationManager.IMPORTANCE_LOW,
            ).apply {
                description = "تفاعلات الإيموجي على رسائلك"
                enableVibration(false)
                setSound(null, null)
                setShowBadge(false)
            },
            NotificationChannel(
                RasayelNotificationBridge.CHANNEL_ANNOUNCEMENTS,
                "تحديثات وإعلانات Kokly",
                NotificationManager.IMPORTANCE_DEFAULT,
            ).apply {
                description = "إشعارات الإدارة والصيانة والتحديثات"
                setShowBadge(false)
            },
            NotificationChannel(
                RasayelNotificationBridge.CHANNEL_UPLOAD,
                "رفع الوسائط",
                NotificationManager.IMPORTANCE_LOW,
            ).apply {
                description = "تقدم رفع الصور والفيديوهات والصوتيات"
                enableVibration(false)
                setSound(null, null)
                setShowBadge(false)
            },
        )

        for (channel in wanted) {
            if (manager.getNotificationChannel(channel.id) == null) {
                manager.createNotificationChannel(channel)
            }
        }

    }

    /// بينقل اختيار المستخدم من `messages_channel_v2` لقناة `*_v1` مناسبة.
    ///
    /// بيتمرة واحدة، وبيتحفظ في [NotificationFlagStore] عشان قرار «مكتوم على
    /// مستوى النظام» يفضل معروف بعد إعادة التشغيل.
    fun migrateFromLegacyV2IfNeeded() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = nm ?: return
        if (flags.isMigrationV2Done()) return

        ensureMessageGroup()
        val old = manager.getNotificationChannel(LEGACY_CHANNEL_V2)
        if (old == null) {
            // Do not freeze a fresh-install default before the legacy channel exists.
            return
        }

        val hasSound = old.sound != null
        val hasVibrate = old.shouldVibrate()
        val osMuted = old.importance == NotificationManager.IMPORTANCE_NONE
        val targetId = when {
            // المستخدم كتم الرسائل من إعدادات النظام: بنحترم ده، ومابنوديهوش
            // على قناة بصوت واهتزاز.
            osMuted -> RasayelNotificationBridge.CHANNEL_SILENT
            old.importance <= NotificationManager.IMPORTANCE_LOW ->
                RasayelNotificationBridge.CHANNEL_SILENT
            hasSound && hasVibrate -> RasayelNotificationBridge.CHANNEL_SOUND_VIBRATE
            hasSound && !hasVibrate -> RasayelNotificationBridge.CHANNEL_SOUND
            !hasSound && hasVibrate -> RasayelNotificationBridge.CHANNEL_VIBRATE
            else -> RasayelNotificationBridge.CHANNEL_SILENT
        }

        if (manager.getNotificationChannel(targetId) == null) {
            manager.createNotificationChannel(
                buildChannel(
                    id = targetId,
                    importance = old.importance,
                    soundUri = if (
                        targetId == RasayelNotificationBridge.CHANNEL_SOUND_VIBRATE ||
                        targetId == RasayelNotificationBridge.CHANNEL_SOUND
                    ) {
                        old.sound
                    } else {
                        null
                    },
                    vibrate = (
                        targetId == RasayelNotificationBridge.CHANNEL_SOUND_VIBRATE ||
                            targetId == RasayelNotificationBridge.CHANNEL_VIBRATE
                        ) && hasVibrate,
                    vibrationPattern = old.vibrationPattern,
                    lockscreenVisibility = old.lockscreenVisibility,
                    showLights = old.shouldShowLights(),
                    lightColor = old.lightColor,
                    bypassDnd = old.canBypassDnd(),
                ),
            )
        }

        flags.saveMigrationSnapshot(
            targetChannelId = targetId,
            maxImportance = old.importance,
            osMuted = osMuted,
            legacySoundUri = old.sound?.toString(),
            legacyVibrate = hasVibrate,
        )
    }

    /// بيختار قناة الرسائل المناسبة (أو بيعملها لو مش موجودة).
    ///
    /// بيرجّع `null` لما الرسائل مكتومة على مستوى النظام: ساعتها مفيش إشعار
    /// بيتعرض أصلًا، والصح إن المستدعي يعرف كده (بدل ما يبني إشعار ويتبلّع
    /// في القناة المكتومة من غير ما حد يعرف).
    fun resolveAndEnsureMessageChannel(
        requestedChannelId: String?,
        playSound: Boolean,
        vibrate: Boolean,
    ): String? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return requestedChannelId ?: RasayelNotificationBridge.CHANNEL_SOUND_VIBRATE
        }
        val manager = nm ?: return requestedChannelId
        migrateFromLegacyV2IfNeeded()

        val legacy = manager.getNotificationChannel(LEGACY_CHANNEL_V2)
        val maxImportance = legacy?.importance ?: flags.getMigratedMaxImportance()
        if (maxImportance == NotificationManager.IMPORTANCE_NONE ||
            (legacy == null && flags.isOsMutedFromMigration())) return null

        val chosenId = when {
            maxImportance <= NotificationManager.IMPORTANCE_LOW ->
                RasayelNotificationBridge.CHANNEL_SILENT
            requestedChannelId == null && playSound && vibrate &&
                flags.getMigratedDefaultChannel() != null -> flags.getMigratedDefaultChannel()!!
            requestedChannelId != null && requestedChannelId in MESSAGE_VARIANTS ->
                requestedChannelId
            playSound && vibrate -> RasayelNotificationBridge.CHANNEL_SOUND_VIBRATE
            playSound && !vibrate -> RasayelNotificationBridge.CHANNEL_SOUND
            !playSound && vibrate -> RasayelNotificationBridge.CHANNEL_VIBRATE
            else -> RasayelNotificationBridge.CHANNEL_SILENT
        }

        if (manager.getNotificationChannel(chosenId) == null) {
            ensureMessageGroup()
            val capped = if (chosenId == RasayelNotificationBridge.CHANNEL_QUIET) {
                minOf(maxImportance, NotificationManager.IMPORTANCE_LOW)
            } else {
                minOf(maxImportance, if (chosenId == RasayelNotificationBridge.CHANNEL_SILENT)
                    NotificationManager.IMPORTANCE_DEFAULT else NotificationManager.IMPORTANCE_HIGH)
            }
            manager.createNotificationChannel(
                buildChannel(
                    id = chosenId,
                    importance = capped,
                    soundUri = if (
                        chosenId == RasayelNotificationBridge.CHANNEL_SOUND_VIBRATE ||
                        chosenId == RasayelNotificationBridge.CHANNEL_SOUND
                    ) {
                        Settings.System.DEFAULT_NOTIFICATION_URI
                    } else {
                        null
                    },
                    vibrate = chosenId == RasayelNotificationBridge.CHANNEL_SOUND_VIBRATE ||
                        chosenId == RasayelNotificationBridge.CHANNEL_VIBRATE,
                ),
            )
        }

        val live = manager.getNotificationChannel(chosenId)
        return if (live == null || live.importance == NotificationManager.IMPORTANCE_NONE ||
            live.importance > maxImportance ||
            (maxImportance <= NotificationManager.IMPORTANCE_LOW &&
                (live.sound != null || live.shouldVibrate()))) {
            null
        } else {
            chosenId
        }
    }

    private fun ensureMessageGroup() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        nm?.createNotificationChannelGroup(NotificationChannelGroup(GROUP_MESSAGES, "الرسائل"))
    }

    private fun buildChannel(
        id: String,
        importance: Int,
        soundUri: Uri?,
        vibrate: Boolean,
        vibrationPattern: LongArray? = null,
        lockscreenVisibility: Int = android.app.Notification.VISIBILITY_PRIVATE,
        showLights: Boolean = false,
        lightColor: Int = 0,
        bypassDnd: Boolean = false,
    ): NotificationChannel {
        val label = when (id) {
            RasayelNotificationBridge.CHANNEL_SOUND_VIBRATE -> "الرسائل (صوت واهتزاز)"
            RasayelNotificationBridge.CHANNEL_SOUND -> "الرسائل (صوت فقط)"
            RasayelNotificationBridge.CHANNEL_VIBRATE -> "الرسائل (اهتزاز فقط)"
            RasayelNotificationBridge.CHANNEL_QUIET -> "الرسائل (باهت)"
            else -> "الرسائل (صامت)"
        }
        return NotificationChannel(id, label, importance).apply {
            group = GROUP_MESSAGES
            enableVibration(vibrate)
            if (vibrationPattern != null && vibrate) this.vibrationPattern = vibrationPattern
            enableLights(showLights)
            if (lightColor != 0) this.lightColor = lightColor
            this.lockscreenVisibility = lockscreenVisibility
            setBypassDnd(bypassDnd)
            if (soundUri != null) {
                val attrs = AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_NOTIFICATION_COMMUNICATION_INSTANT)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
                setSound(soundUri, attrs)
            } else {
                setSound(null, null)
            }
        }
    }

    companion object {
        const val LEGACY_CHANNEL_V2 = "messages_channel_v2"

        /// قناة النظام لما المستخدم يقفل الصوت (patch_215).
        const val FCM_CHANNEL_SILENT = "messages_channel_v2_silent"

        /// قناة النظام لشكل «باهت» (patch_215).
        const val FCM_CHANNEL_QUIET = "messages_channel_v2_quiet"
        const val GROUP_MESSAGES = "messages_group_v1"

        val MESSAGE_VARIANTS = setOf(
            RasayelNotificationBridge.CHANNEL_SOUND_VIBRATE,
            RasayelNotificationBridge.CHANNEL_SOUND,
            RasayelNotificationBridge.CHANNEL_VIBRATE,
            RasayelNotificationBridge.CHANNEL_SILENT,
            RasayelNotificationBridge.CHANNEL_QUIET,
        )
    }
}

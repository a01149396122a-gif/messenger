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

        val wanted = listOf(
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
                "تحديثات وإعلانات رسايل",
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

        // الترحيل بعد إنشاء المجموعة: بيقرا القناة القديمة مرة واحدة بس.
        migrateFromLegacyV2IfNeeded()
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
            // تثبيت جديد: قناة واحدة بس هي الافتراضية، وبتتعمل كسولة عند
            // أول رسالة (أو هنا لو مفيش قناة خالص).
            flags.saveMigrationSnapshot(
                targetChannelId = RasayelNotificationBridge.CHANNEL_SOUND_VIBRATE,
                maxImportance = NotificationManager.IMPORTANCE_HIGH,
                osMuted = false,
                legacySoundUri = Settings.System.DEFAULT_NOTIFICATION_URI.toString(),
                legacyVibrate = true,
            )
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
                RasayelNotificationBridge.CHANNEL_QUIET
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

    /// بيتنادى لما نلتزم بالمسار الأصلي خلاص (تبديل الراية لـnative).
    ///
    /// ساعتها بس بنمسح القناة القديمة والقنوات اللي مابنستخدمهاش: طول ما
    /// الرجوع للمكتبة ممكن، القناة القديمة لازم تفضل موجودة، وإلا الرجوع
    /// بيرجّع إشعارات على قناة اختفت إعداداتها.
    fun deleteLegacyAndUnusedMessageChannels() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = nm ?: return
        if (manager.getNotificationChannel(LEGACY_CHANNEL_V2) != null) {
            manager.deleteNotificationChannel(LEGACY_CHANNEL_V2)
            flags.markLegacyChannelV2Deleted()
        }
        // القنوات القديمة اللي كانت بتتعمل في كل إقلاع ومحدش بيستخدمها:
        // الرسائل بتتوجه لمصفوفة messages_*_v1.
        manager.deleteNotificationChannel(RasayelNotificationBridge.CHANNEL_DIRECT)
        manager.deleteNotificationChannel(RasayelNotificationBridge.CHANNEL_GROUPS)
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

        if (flags.isOsMutedFromMigration()) return null

        val maxImportance = flags.getMigratedMaxImportance()
        val chosenId = when {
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
                minOf(maxImportance, NotificationManager.IMPORTANCE_HIGH)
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
        return if (live == null || live.importance == NotificationManager.IMPORTANCE_NONE) {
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
        lockscreenVisibility: Int = NotificationChannel.VISIBILITY_PRIVATE,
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

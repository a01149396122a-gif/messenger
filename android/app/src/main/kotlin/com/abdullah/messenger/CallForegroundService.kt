package com.abdullah.messenger

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder

/**
 * خدمة أمامية بتشتغل طول المكالمة وبس.
 *
 * ليه؟ أندرويد بيسمح للنظام يقتل التطبيق في الخلفية أثناء مكالمة صوتية،
 * وده بيقطع الصوت. الخدمة الأمامية بتخلي النظام يعتبر التطبيق "شغّال
 * قدام المستخدم" طول ما فيه مكالمة، فمش بيقتله.
 *
 * مفيش أي إذن إضافي مطلوب من المستخدم: الخدمة دي مش محتاجة موافقة،
 * بتتظبط لوحدها.
 */
class CallForegroundService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        createChannel()
        // اسم الطرف التاني بييجي مع كل تشغيل، وكل تشغيل بيحدّث نفس الإشعار
        // (نفس الرقم)، فالاسم بيظهر أول ما يوصل من الشاشة.
        val peerName = intent?.getStringExtra(EXTRA_PEER_NAME)?.trim().orEmpty()
        val notification = buildNotification(peerName)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(
                    NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE,
                )
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
        } catch (_: Exception) {
            // لو النظام رفض النوع (مثلاً إذن المايك مش ممنوح) بنفضل شغّالين
            // من غير الخدمة الأمامية بدل ما الكلاس يرمي استثناء.
            stopSelf()
        }
        return START_NOT_STICKY
    }

    // لو المستخدم شال التطبيق من الـ Recent Apps، الخدمة بتتقفل معاه —
    // وإلا الخدمة الأمامية بتاعة المايك تفضل عالقة.
    override fun onTaskRemoved(rootIntent: Intent?) {
        stopSelf()
        super.onTaskRemoved(rootIntent)
    }

    override fun onDestroy() {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                stopForeground(STOP_FOREGROUND_REMOVE)
            } else {
                @Suppress("DEPRECATION")
                stopForeground(true)
            }
        } catch (_: Exception) {
            // مفيش حاجة نعملها لو النظام رفض
        }
        super.onDestroy()
    }

    private fun createChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(NotificationManager::class.java) ?: return
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return
        val channel = NotificationChannel(
            CHANNEL_ID,
            "المكالمات الجارية",
            NotificationManager.IMPORTANCE_LOW,
        )
        channel.setShowBadge(false)
        manager.createNotificationChannel(channel)
    }

    private fun buildNotification(peerName: String): Notification {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        // الإشعار كان بيقول «مكالمة جارية / التطبيق شغّال عشان المكالمة
        // متقطعش»، والمستخدم كان يقرا «التطبيق» كأنها اسم المتصل. دلوقتي
        // اسم الشخص هو العنوان، ومفيش أي نص فيه «التطبيق».
        val title = if (peerName.isEmpty()) "مكالمة جارية" else "مكالمة مع $peerName"
        return builder
            .setContentTitle(title)
            .setContentText("المكالمة شغّالة في الخلفية عشان متقطعش")
            .setSmallIcon(R.drawable.ic_stat_notify)
            .setOngoing(true)
            .build()
    }

    companion object {
        /// اسم الطرف التاني في المكالمة (بييجي من MainActivity).
        const val EXTRA_PEER_NAME = "peer_name"
        private const val CHANNEL_ID = "calls_foreground_channel"
        private const val NOTIFICATION_ID = 4301
    }
}

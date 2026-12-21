package com.abdullah.notification_privacy

import android.app.Notification
import android.app.NotificationManager
import android.content.Context
import android.os.Build
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * بيحط «نسخة عامة» على إشعار اتسجّل بالفعل: اللي شاشة قفل الموبايل بتعرضه.
 *
 * الطريقة الرسمية في أندرويد: إشعار بصلاحية private + نسخة عامة. النظام
 * بيوري العامة على شاشة القفل، والكاملة أول ما الجهاز يتفتح.
 */
class NotificationPrivacyPlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    private var channel: MethodChannel? = null
    private var context: Context? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, CHANNEL).also {
            it.setMethodCallHandler(this)
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel?.setMethodCallHandler(null)
        channel = null
        context = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "addPublicVersion") {
            result.notImplemented()
            return
        }
        val tag = call.argument<String>("tag")
        if (tag == null) {
            result.success(false)
            return
        }
        result.success(
            addPublicVersion(
                tag = tag,
                id = call.argument<Int>("id") ?: 0,
                title = call.argument<String>("title") ?: "",
                body = call.argument<String>("body") ?: "",
            )
        )
    }

    private fun addPublicVersion(tag: String, id: Int, title: String, body: String): Boolean {
        val ctx = context ?: return false
        // recoverBuilder موجود من API 23، وإحنا minSdk 24 — الفحص للوضوح بس.
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return false
        return try {
            val manager =
                ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val active = manager.activeNotifications.firstOrNull {
                it.tag == tag && it.id == id
            } ?: return false
            val original = active.notification
            val smallIcon = original.smallIcon ?: return false

            // على أندرويد 8+ الإشعار لازم يتنشر على نفس القناة، وقبل كده
            // مفيش قنوات أصلًا.
            val channelId = original.channelId
            val publicBuilder =
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && channelId != null) {
                    Notification.Builder(ctx, channelId)
                } else {
                    @Suppress("DEPRECATION")
                    Notification.Builder(ctx)
                }
            val publicNotification = publicBuilder
                .setSmallIcon(smallIcon)
                .setContentTitle(title)
                .setContentText(body)
                // نفس نية الدوس: من غيرها الإشعار اللي على شاشة القفل مش
                // بيتداس عليه أصلًا، فالمستخدم بيدوس ومفيش حاجة بتحصل.
                .setContentIntent(original.contentIntent)
                .setAutoCancel(true)
                .build()

            val builder = Notification.Builder.recoverBuilder(ctx, original)
            builder.setVisibility(Notification.VISIBILITY_PRIVATE)
            builder.setPublicVersion(publicNotification)
            // نفس الإشعار بيتنشر تاني: ميعملش رنّة أو اهتزاز تانيين.
            builder.setOnlyAlertOnce(true)
            manager.notify(tag, id, builder.build())
            true
        } catch (_: Exception) {
            false
        }
    }

    private companion object {
        const val CHANNEL = "messenger/notification_privacy"
    }
}

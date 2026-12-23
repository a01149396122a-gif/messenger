package com.abdullah.messenger

import android.app.Activity
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper

/// مستقبل عرض حزمة الملصقات من تطبيق تاني (`ENABLE_STICKER_PACK`).
///
/// النسخ والقراءة بيتعملوا على خيط تاني: `onReceive` بيشتغل على المين
/// ثريد، وقراءة ملف ٢٥ ميجا فيه بتجمّد الواجهة وبتعدّي مهلة الـ
/// BroadcastReceiver (١٠ ثواني) فالنظام بيقتل الرد. `goAsync` بيخلي
/// العملية عايشة لحد `finish()`.
class StickerPackReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != StickerPackOffer.ACTION) return

        val identifier = (
            intent.getStringExtra("sticker_pack_identifier")
                ?: intent.getStringExtra("sticker_pack_id")
            )?.trim()
        val pending = goAsync()
        val app = context.applicationContext
        val main = Handler(Looper.getMainLooper())

        Thread {
            val offer = try {
                StickerPackOffer.read(app, intent)
            } catch (_: Throwable) {
                null
            }
            val valid = offer != null
            // setResultCode/setResultExtras لازم يكونوا على المين ثريد قبل
            // finish — الرد بيروح للتطبيق اللي بعت البث.
            main.post {
                try {
                    pending.setResultCode(
                        if (valid) Activity.RESULT_OK else Activity.RESULT_CANCELED,
                    )
                    pending.setResultExtras(
                        StickerPackOffer.resultExtras(identifier, valid),
                    )
                } finally {
                    pending.finish()
                }
            }
            if (offer != null) {
                StickerPackOffer.putPending(offer)
                launchApp(app)
            }
        }.start()
    }

    /// بيفتح التطبيق عشان الحوار يظهر. لو النظام رفض، العرض بيفضل محفوظ
    /// وبيظهر أول ما المستخدم يفتح التطبيق بنفسه.
    private fun launchApp(context: Context) {
        try {
            val launch = Intent(context, MainActivity::class.java).apply {
                action = StickerPackOffer.ACTION
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            }
            context.startActivity(launch)
        } catch (_: Exception) {
            // مفيش صلاحية فتح أنشطة من الخلفية (أندرويد ١٠+): العرض
            // محفوظ، والمستخدم هيشوفه لما يفتح التطبيق.
        }
    }
}

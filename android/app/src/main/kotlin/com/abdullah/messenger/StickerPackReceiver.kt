package com.abdullah.messenger

import android.app.Activity
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.util.Log

/// مستقبل عرض حزمة الملصقات من تطبيق تاني (`ENABLE_STICKER_PACK`).
///
/// النسخ والقراءة بيتعملوا على خيط تاني: `onReceive` بيشتغل على المين
/// ثريد، وقراءة ملف ٢٥ ميجا فيه بتجمّد الواجهة وبتعدّي مهلة الـ
/// BroadcastReceiver (١٠ ثواني) فالنظام بيقتل الرد. `goAsync` بيخلي
/// العملية عايشة لحد `finish()`.
class StickerPackReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        // onReceive بيتنفّذ على المين ثريد: أي استثناء غير ملتقط هنا
        // بيقتل العملية ويطلّع «التطبيق توقف» من غير أي تفسير.
        try {
            handle(context, intent)
        } catch (error: Throwable) {
            Log.e(TAG, "sticker offer failed", error)
        }
    }

    private fun handle(context: Context, intent: Intent) {
        if (intent.action != StickerPackOffer.ACTION) return

        // قراءة آمنة: `getStringExtra` بيرمي ClassCastException لو
        // التطبيق التاني حط رقم أو أي نوع تاني مكان النص.
        val identifier = (
            StickerPackOffer.stringExtra(intent, "sticker_pack_identifier")
                ?: StickerPackOffer.stringExtra(intent, "sticker_pack_id")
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
            val name = offer?.get("name") as? String
            // setResultCode/setResultExtras لازم يكونوا على المين ثريد قبل
            // finish — الرد بيروح للتطبيق اللي بعت البث.
            main.post {
                try {
                    pending.setResultCode(
                        if (valid) Activity.RESULT_OK else Activity.RESULT_CANCELED,
                    )
                    pending.setResultExtras(
                        StickerPackOffer.resultExtras(identifier, valid, name),
                    )
                } catch (error: Throwable) {
                    Log.e(TAG, "broadcast result failed", error)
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

    private companion object {
        const val TAG = "StickerPackReceiver"
    }
}

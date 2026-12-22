package com.abdullah.messenger

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import java.io.File

/**
 * تسليم ملف التحديث لمثبّت أندرويد.
 *
 * التطبيق مش على متجر، فالتثبيت بيتم بـ Intent على مثبّت الحزم، ومحتاج
 * حاجتين مش موجودين في تطبيق عادي:
 *   ١) FileProvider: النظام مش بيقرا `file://` من مساحة التطبيق من
 *      أندرويد ٧، فلازم content:// بإذن قراءة مؤقت.
 *   ٢) REQUEST_INSTALL_PACKAGES + موافقة المستخدم على «تثبيت تطبيقات
 *      مجهولة» للتطبيق ده. لو مش متوفرة، بنرجّع سبب واضح بدل ما نفشل
 *      بصمت، والواجهة بتقول للمستخدم يعمل إيه بالظبط.
 */
object UpdateInstaller {
    private const val AUTHORITY_SUFFIX = ".fileprovider"

    /** هل النظام بيسمح للتطبيق يفتح مثبّت الحزم؟ */
    fun canInstall(context: Context): Boolean {
        // نفس فحص hasInstallPermission بالظبط: الاتنين كانوا بيفرقوا
        // (واحد بيقرا REQUEST_INSTALL_PACKAGES والتاني لأ)، فزرار التثبيت
        // كان بيبان وبعدين install ترفض.
        return hasInstallPermission(context)
    }

    /** شاشة «تثبيت تطبيقات مجهولة» لهذا التطبيق بس. */
    fun openInstallSettings(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        return try {
            val intent = Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:${context.packageName}"),
            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            context.startActivity(intent)
            true
        } catch (error: Exception) {
            false
        }
    }

    /** نتيجة التحضير: (outcome, detail) + الـIntent اللي لازم يتفتح على المين ثريد. */
    class Prepared(val outcome: String, val detail: String?, val intent: Intent?)

    /// بيجهّز الـIntent من غير startActivity: بناء الـFileProvider وقراءة
    /// الملف بيتعملوا على الـexecutor، والفتح على المين ثريد.
    fun prepare(context: Context, path: String?): Prepared {
        if (path.isNullOrEmpty()) return Prepared("failed", "no path", null)
        val file = File(path)
        // exists() لوحدها بتقبل مجلد بنفس الاسم وملف صفر بايت.
        if (!file.isFile || file.length() <= 0L) {
            return Prepared("failed", "file missing", null)
        }
        if (!canInstall(context)) {
            return Prepared("permission", "unknown sources not allowed", null)
        }
        return try {
            val uri = FileProvider.getUriForFile(
                context,
                context.packageName + AUTHORITY_SUFFIX,
                file,
            )
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            Prepared("started", null, intent)
        } catch (error: SecurityException) {
            // النظام رفض رغم إن الفحص قال مسموح: الإذن اتلغى والتطبيق لسه
            // شايل القيمة القديمة.
            Prepared("permission", error.message ?: "security exception", null)
        } catch (error: Exception) {
            Prepared("failed", error.message ?: error.javaClass.simpleName, null)
        }
    }

    /** بيرجّع (outcome, detail) للـDart — للتوافق مع أي مستدعي قديم. */
    fun install(context: Context, path: String?): Pair<String, String?> {
        val prepared = prepare(context, path)
        val intent = prepared.intent ?: return prepared.outcome to prepared.detail
        return try {
            context.startActivity(intent)
            "started" to null
        } catch (error: Exception) {
            "failed" to (error.message ?: error.javaClass.simpleName)
        }
    }

    /** إذن التثبيت ممنوح فعلاً؟ (بيتسأل قبل ما نعرض زرار التثبيت). */
    fun hasInstallPermission(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return true
        val permission = context.packageManager.checkPermission(
            android.Manifest.permission.REQUEST_INSTALL_PACKAGES,
            context.packageName,
        )
        // بنقرا القيمة كل مرة عند الطلب (بعد رجوع المستخدم من الإعدادات
        // مثلًا): بعض النسخ بتخزّن نتيجة canRequestPackageInstalls، والقراءة
        // المتأخرة هي اللي بتعكس اللي المستخدم عمله فعلاً.
        val appOp = context.packageManager.canRequestPackageInstalls()
        android.util.Log.i(
            "update",
            "install permission: checkPermission=$permission canRequestPackageInstalls=$appOp",
        )
        return permission == PackageManager.PERMISSION_GRANTED && appOp
    }
}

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
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return true
        return context.packageManager.canRequestPackageInstalls()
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

    /** بيرجّع (outcome, detail) للـDart. */
    fun install(context: Context, path: String?): Pair<String, String?> {
        if (path.isNullOrEmpty()) return "failed" to "no path"
        val file = File(path)
        if (!file.exists()) return "failed" to "file missing"
        if (!canInstall(context)) return "permission" to "unknown sources not allowed"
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
            context.startActivity(intent)
            "started" to null
        } catch (error: SecurityException) {
            // النظام رفض الفتح رغم إن الفحص قال مسموح. ده بيحصل لما الإذن
            // يتلغى والتطبيق لسه شايل القيمة القديمة، فبنعتبره "محتاج إذن"
            // والواجهة تعرض نفس التعليمات بدل خطأ غامض.
            "permission" to (error.message ?: "security exception")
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

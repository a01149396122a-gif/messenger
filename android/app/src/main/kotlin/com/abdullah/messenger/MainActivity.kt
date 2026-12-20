package com.abdullah.messenger

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    // قناة صغيرة للاستيراد من الموبايل: هل التخزين محتاج إذن على الجهاز
    // ده، وطلب الإذن في لحظته، وفتح إعدادات التطبيق لو المستخدم رفض.
    private val settingsChannel = "messenger/app_settings"
    private var pendingPermissionResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createNotificationChannel()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, settingsChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "needsStoragePermission" -> result.success(needsStoragePermission())
                    "hasStoragePermission" -> result.success(hasStoragePermission())
                    "requestStoragePermission" -> requestStoragePermission(result)
                    "openAppSettings" -> {
                        openAppSettings()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    // منتقي الملفات في أندرويد بيستخدم SAF، ومش محتاج إذن وقت تشغيل من
    // أندرويد 10 (API 29) وطالع. على 9 وأقدم لازم READ_EXTERNAL_STORAGE.
    private fun needsStoragePermission(): Boolean =
        Build.VERSION.SDK_INT in Build.VERSION_CODES.N..Build.VERSION_CODES.P

    private fun hasStoragePermission(): Boolean {
        if (!needsStoragePermission()) return true
        return checkSelfPermission(Manifest.permission.READ_EXTERNAL_STORAGE) ==
            PackageManager.PERMISSION_GRANTED
    }

    private fun requestStoragePermission(result: MethodChannel.Result) {
        if (!needsStoragePermission() || hasStoragePermission()) {
            result.success(true)
            return
        }
        if (pendingPermissionResult != null) {
            // طلب واحد بس في المرة: التاني بيرد بحالته الحالية.
            result.success(hasStoragePermission())
            return
        }
        pendingPermissionResult = result
        requestPermissions(
            arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE),
            STORAGE_REQUEST_CODE
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != STORAGE_REQUEST_CODE) return
        val result = pendingPermissionResult ?: return
        pendingPermissionResult = null
        result.success(
            grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
        )
    }

    private fun openAppSettings() {
        try {
            val intent = Intent(
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.parse("package:$packageName")
            )
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
        } catch (_: Exception) {
            // مفيش شاشة إعدادات نفتحها
        }
    }

    // قناة الإشعارات لازم تكون موجودة قبل أي إشعار ييجي، وإلا أندرويد
    // بيرمي الإشعار في قناة عامة من غير صوت ولا بانر.
    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                "messages_channel",
                "الرسائل",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "إشعارات الرسايل الجديدة"
            }
            getSystemService(NotificationManager::class.java)
                ?.createNotificationChannel(channel)
        }
    }

    companion object {
        private const val STORAGE_REQUEST_CODE = 4701
    }
}

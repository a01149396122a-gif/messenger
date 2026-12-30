package com.abdullah.messenger

import android.Manifest
import android.app.NotificationManager
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.util.Log
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import com.abdullah.messenger.notifications.RasayelNotificationBridge
import com.abdullah.messenger.stickers.StickerBridgeChannel
import com.abdullah.messenger.stickers.StickerSafChannel
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.RejectedExecutionException

// FlutterFragmentActivity مش FlutterActivity: بلجن البصمة (local_auth) بيبني
// BiometricPrompt جوه Fragment، والـ Prompt ده مش بيشتغل على Activity عادية.
class MainActivity : FlutterFragmentActivity() {

    /// عمليات الملفات (نسخ/مشاركة/تثبيت) بتعمل IO على القرص: على المين
    /// ثريد كانت بتجمّد الواجهة مع الملفات الكبيرة. تنفيذ واحد بالترتيب
    /// كفاية، والرد بيرجع على المين ثريد زي ما Flutter متوقع.
    private val ioExecutor: ExecutorService = Executors.newSingleThreadExecutor()
    private var pendingResult: MethodChannel.Result? = null
    private var pendingPermission: String? = null

    // مشاركة أو لينك جاي من بره التطبيق ولسه ما اتقراش من Dart.
    private var pendingIncoming: Map<String, Any?>? = null
    private var incomingChannel: MethodChannel? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    // القراءة بقت على خيط الـIO، فممكن Dart يطلب الحمولة قبل ما تخلص.
    // في الحالة دي بنمسك الطلب لحد ما القراءة تخلص بدل ما نرجّع null
    // وتضيع المشاركة. (`incomingReadPending` = في قراءة شغالة دلوقتي.)
    private var pendingTakeResult: MethodChannel.Result? = null
    private var incomingReadPending = false

    // قناة الاستيراد من الموبايل: طلب إذن التخزين على أندرويد 9 وأقدم.
    private var pendingPermissionResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // التطبيق اتفتح من «شارك مع Kokly» أو من لينك: بنحتفظ بالطلب لحد
        // ما الواجهة تجهز وتطلبه. على إعادة البناء (دوران الشاشة) مبنقراهوش
        // تاني، وإلا نفس المشاركة تتفتح مرتين.
        if (savedInstanceState == null) {
            // عرض حزمة ملصقات من تطبيق تاني بييجي من الريسيفر (مش من
            // الـIntent)، فالـIntent بيرجع null وساعتها بناخد العرض المحفوظ.
            readIncoming(intent)
        }
        // صورة التطبيق في «التطبيقات الحديثة» بتفضح المحادثات لو حد شاف
        // الشاشة. أندرويد 13+ فيه مفتاح رسمي بيخلي النظام يحتفظ بلقطة
        // محايدة؛ وقبله بنغطي الشاشة بـ FLAG_SECURE وقت ما التطبيق في
        // الخلفية بس (شوف onPause/onResume) عشان اللقطات جوه التطبيق
        // تفضل شغالة.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            setRecentsScreenshotEnabled(false)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        // التطبيق شغال بالفعل: القراءة على خيط الـIO، والتسليم للواجهة
        // أول ما تخلص بدل ما نستنى إعادة فتح.
        readIncoming(intent)
    }

    /// بيقرا الحمولة الجاية من بره (مشاركة/لينك/عرض حزمة) على خيط
    /// الـIO ويسلّمها على المين ثريد.
    ///
    /// قبل كده كانت بتتقرا على المين ثريد: نسخ ملف مشاركة كبير كان
    /// بيجمّد أول إطار. التسليم لسه مرة واحدة: `pendingIncoming` بتتفضى
    /// أول ما حد ياخدها (take من Dart أو push على القناة).
    private fun readIncoming(source: Intent?) {
        // نسخة من الـIntent: الأكتيفيتي ممكن تعيد استخدام نفس الأوبجكت.
        val intent = source?.let { Intent(it) }
        val app = applicationContext
        incomingReadPending = true
        try {
            ioExecutor.execute {
                val payload = try {
                    IncomingIntent.read(app, intent) ?: StickerPackOffer.takePending()
                } catch (error: Throwable) {
                    Log.e(TAG, "incoming intent failed", error)
                    null
                }
                mainHandler.post { deliverIncoming(payload) }
            }
        } catch (_: RejectedExecutionException) {
            incomingReadPending = false
            answerTake(null)
        }
    }

    /// تسليم الحمولة على المين ثريد: push للقناة لو الواجهة جاهزة،
    /// وإلا تفضل محفوظة لحد ما Dart تطلبها بـtake.
    private fun deliverIncoming(payload: Map<String, Any?>?) {
        incomingReadPending = false
        if (payload == null) {
            answerTake(null)
            return
        }
        pendingIncoming = payload
        val channel = incomingChannel
        if (channel != null) {
            channel.invokeMethod("incoming", payload)
            // اتسلّمت للواجهة خلاص: من غير المسح هنا كان بيفضل محفوظ،
            // وأي قراءة بعد كده بترجّع مكالمة قديمة.
            pendingIncoming = null
        }
        answerTake(pendingIncoming)
        pendingIncoming = null
    }

    private fun answerTake(payload: Map<String, Any?>?) {
        val result = pendingTakeResult ?: return
        pendingTakeResult = null
        result.success(payload)
    }

    override fun onPause() {
        super.onPause()
        // أندرويد 12 وتحت: من غير FLAG_SECURE وقت الخلفية، لقطة «الحديثة»
        // بتتصور والمحادثات باينة فيها.
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            window.addFlags(android.view.WindowManager.LayoutParams.FLAG_SECURE)
        }
    }

    override fun onResume() {
        super.onResume()
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            window.clearFlags(android.view.WindowManager.LayoutParams.FLAG_SECURE)
        }
    }

    // لو الـ Activity اتعاد بناؤه (تغيير إعدادات/ثيم) وحوار إذن النظام لسه
    // مفتوح، النتيجة بتضيع وDart بيفضل مستني. بنرجّع خطأ فورًا بدل التعليق.
    override fun onDestroy() {
        pendingResult?.error(
            "activity_destroyed",
            "the activity was recreated while a permission dialog was open",
            null,
        )
        pendingResult = null
        pendingPermission = null
        // نفس السبب لنتيجة قناة الأذونات: من غيرها Dart بيفضل مستني
        // نتيجة حوار الإذن اللي الـ Activity اتدمرت وهو مفتوح.
        pendingPermissionResult?.error(
            "activity_destroyed",
            "the activity was recreated while a permission dialog was open",
            null,
        )
        pendingPermissionResult = null
        // مشاركة لسه بتتقرا: من غير الرد ده Dart تفضل مستنية للأبد.
        answerTake(null)
        // مفيش عمليات ملفات جديدة بعد التدمير.
        ioExecutor.shutdownNow()
        // قناة جسر الإشعارات مابقتش مربوطة بالـActivity: بقت FlutterPlugin
        // (packages/rasayel_native_bridge) وبتتفك لوحدها في
        // onDetachedFromEngine مع كل محرّك، ومش ماسكة Activity أصلًا.
        super.onDestroy()
    }

    /// تبديل أيقونة التطبيق بيتنفّذ هنا بس (مش وقت الطلب).
    ///
    /// تعطيل الـactivity اللي بيستقبل الـintent والتطبيق في وش المستخدم
    /// بيقفله أو بيطلّع شاشة بيضا، فبنأجّل التنفيذ لحد ما المستخدم يسيب
    /// الشاشة.
    override fun onStop() {
        RasayelNotificationBridge.applyPendingLauncherIcon(this)
        super.onStop()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // جسر الإشعارات الأصلي (`rasayel/native_bridge`) مبقاش بيتسجّل هنا:
        // بقى FlutterPlugin في packages/rasayel_native_bridge، فبيتوصل
        // تلقائيًا بكل محرّك — بما فيهم محرّك الإشعارات في الخلفية اللي
        // بيتعمل من غير MainActivity. التسجيل اليدوي هنا كان بيخلي كل نداء
        // من الـisolate الخلفي يرمي MissingPluginException.
        // حزم الملصقات المستوردة من تطبيقات تانية: القناة دي بتقرا من
        // قاعدة البيانات المحلية اللي StickerImportActivity بيكتب فيها.
        StickerBridgeChannel.attach(
            applicationContext,
            flutterEngine.dartExecutor.binaryMessenger,
        )
        // استيراد حزم الملصقات من مجلد واتساب عبر SAF. القناة دي محتاجة
        // الـActivity نفسها (مش الـapplicationContext) لأن منتقي المجلد
        // بيتفتح بـregisterForActivityResult.
        StickerSafChannel.attach(
            this,
            flutterEngine.dartExecutor.binaryMessenger,
        )
        // قناة الاستيراد من الموبايل: فضلت موجودة زي ما هي عشان الشيت
        // بتاع الاستيراد بيستخدمها، والقناة التانية بتاعة الأذونات فوق.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "messenger/app_settings")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "mediaNetwork" -> result.success(mediaNetwork())
                    "needsStoragePermission" -> result.success(needsStoragePermission())
                    "hasStoragePermission" -> result.success(hasStoragePermission())
                    "requestStoragePermission" -> requestStoragePermissionLegacy(result)
                    "openAppSettings" -> {
                        openAppSettings()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result -> handleCall(call, result) }

        // اللي جاي من بره: مشاركة من تطبيق تاني أو لينك محادثة.
        val incoming = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, INCOMING_CHANNEL)
        incomingChannel = incoming
        incoming.setMethodCallHandler { call, result ->
            when (call.method) {
                "take" -> {
                    if (incomingReadPending) {
                        // القراءة لسه شغالة: بنمسك الطلب ونرد أول ما تخلص.
                        answerTake(null)
                        pendingTakeResult = result
                    } else {
                        val payload = pendingIncoming
                        pendingIncoming = null
                        result.success(payload)
                    }
                }
                else -> result.notImplemented()
            }
        }

        // حفظ الصورة/الفيديو في المعرض، ومشاركتها عبر شيت النظام.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, MEDIA_IO_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "saveMedia" -> {
                        val path = call.argument<String>("path")
                        val name = call.argument<String>("name")
                        val mime = call.argument<String>("mime")
                        // applicationContext مش الـActivity: نسخ كبير
                        // بيخلص بعد onDestroy كان بيمسك الـActivity.
                        runIo(result) {
                            MediaIo.save(applicationContext, path, name, mime)
                        }
                    }
                    "shareMedia" -> {
                        val path = call.argument<String>("path")
                        val name = call.argument<String>("name")
                        val mime = call.argument<String>("mime")
                        val text = call.argument<String>("text")
                        runShare(result) { context ->
                            MediaIo.shareIntent(context, path, name, mime, text)
                        }
                    }
                    "shareText" -> {
                        val text = call.argument<String>("text")
                        runShare(result) { _ -> MediaIo.shareTextIntent(text) }
                    }
                    else -> result.notImplemented()
                }
            }

        // قناة التحديث: التطبيق بينزّل الـAPK بنفسه، وهنا بنسلّمه للمثبّت.
        // الفصل ده مقصود: التنزيل والتحقق في Dart، والـIntent والـFileProvider
        // في Kotlin لأنهم محتاجين سياق أندرويد.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, UPDATE_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "canInstall" -> result.success(UpdateInstaller.hasInstallPermission(this))
                    "openInstallSettings" ->
                        result.success(UpdateInstaller.openInstallSettings(this))
                    "install" -> {
                        val path = call.argument<String>("path")
                        runInstall(result, path)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /// بينفّذ عمل ملفات على الـexecutor ويرد على المين ثريد.
    ///
    /// الاستثناء جوه execute كان بيقتل خيط الـexecutor (والعملية) — قبل
    /// كده MethodChannel كان بيلقطه على المين ثريد ويرجّع PlatformException.
    /// ولو الـActivity اتدمّرت، الـexecutor بقى مقفول وexecute بترمي
    /// RejectedExecutionException على المين ثريد.
    private fun runIo(reply: MethodChannel.Result, work: () -> Any?) {
        try {
            ioExecutor.execute {
                val value: Any?
                try {
                    value = work()
                } catch (error: Exception) {
                    replyOnMain(reply, null, error)
                    return@execute
                }
                replyOnMain(reply, value, null)
            }
        } catch (_: RejectedExecutionException) {
            reply.error("activity_destroyed", "the activity is gone", null)
        }
    }

    /// بينفّذ بناء الـIntent على الـexecutor ويفتحه على المين ثريد.
    ///
    /// شيت المشاركة مايفتحش بعد ما المستخدم يسيب الشاشة، وبناء
    /// FileProvider/قراءة الملف مش على المين ثريد.
    private fun runShare(reply: MethodChannel.Result, build: (Context) -> Intent?) {
        val context = applicationContext
        try {
            ioExecutor.execute {
                val intent = try {
                    build(context)
                } catch (_: Exception) {
                    null
                }
                runOnUiThread {
                    if (isDestroyed || isFinishing) {
                        reply.success(false)
                        return@runOnUiThread
                    }
                    val started = if (intent == null) {
                        false
                    } else {
                        try {
                            startActivity(Intent.createChooser(intent, null))
                            true
                        } catch (_: Exception) {
                            false
                        }
                    }
                    reply.success(started)
                }
            }
        } catch (_: RejectedExecutionException) {
            reply.error("activity_destroyed", "the activity is gone", null)
        }
    }

    /// تجهيز التثبيت على الـexecutor، وفتح المثبّت على المين ثريد.
    private fun runInstall(reply: MethodChannel.Result, path: String?) {
        val context = applicationContext
        try {
            ioExecutor.execute {
                val ready = UpdateInstaller.prepare(context, path)
                runOnUiThread {
                    if (isDestroyed || isFinishing) {
                        reply.success(
                            mapOf("outcome" to "failed", "detail" to "activity_destroyed"),
                        )
                        return@runOnUiThread
                    }
                    val intent = ready.intent
                    if (intent == null) {
                        reply.success(
                            mapOf("outcome" to ready.outcome, "detail" to ready.detail),
                        )
                        return@runOnUiThread
                    }
                    val outcome = try {
                        startActivity(intent)
                        "started"
                    } catch (error: Exception) {
                        if (error is SecurityException) "permission" else "failed"
                    }
                    reply.success(mapOf("outcome" to outcome, "detail" to ready.detail))
                }
            }
        } catch (_: RejectedExecutionException) {
            reply.error("activity_destroyed", "the activity is gone", null)
        }
    }

    private fun replyOnMain(
        reply: MethodChannel.Result,
        value: Any?,
        error: Exception?,
    ) {
        runOnUiThread {
            // الـActivity ممكن تكون اتقفلت والـengine اتفك: الرد وقتها
            // بيرمي أو بيروح لـDart اللي مش موجود.
            if (isDestroyed || isFinishing) return@runOnUiThread
            if (error != null) {
                reply.error("media_io_failed", error.message ?: error.toString(), null)
            } else {
                reply.success(value)
            }
        }
    }

    private fun mediaNetwork(): String? {
        val manager = getSystemService(ConnectivityManager::class.java) ?: return null
        val network = manager.activeNetwork ?: return null
        val info = manager.getNetworkCapabilities(network) ?: return null
        return when {
            info.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) -> "wifi"
            info.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                    if (info.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_ROAMING)) "mobile" else "roaming"
                } else {
                    @Suppress("DEPRECATION")
                    if (manager.activeNetworkInfo?.isRoaming == false) "mobile" else "roaming"
                }
            }
            else -> null
        }
    }

    // قناة الأذونات: الحالة، الطلب، وفتح إعدادات النظام.
    //
    // ليه native؟ لأن «مرفوض نهائيًا» في أندرويد معناها
    // shouldShowRequestPermissionRationale = false، وده مش متاح من
    // Dart من غير بلجن. وفتح إعدادات التطبيق محتاج Intent كمان.
    private fun handleCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "status" -> result.success(statusOf(call.argument<String>("permission")))
            "request" -> requestPermission(call.argument<String>("permission"), result)
            "openAppSettings" -> {
                openAppSettings()
                result.success(true)
            }
            "openNotificationSettings" -> {
                openNotificationSettings()
                result.success(true)
            }
            "openAutostart" -> result.success(openAutostart())
            // الضبط الذاتي: إعفاء البطارية بزرار واحد، وفحص الشاشة الكاملة،
            // وتشغيل الخدمة الأمامية وقت المكالمة.
            "isIgnoringBatteryOptimizations" -> result.success(isIgnoringBatteryOptimizations())
            "requestIgnoreBatteryOptimizations" -> {
                requestIgnoreBatteryOptimizations()
                result.success(true)
            }
            "canUseFullScreenIntent" -> result.success(canUseFullScreenIntent())
            "startCallForegroundService" -> result.success(
                startCallForegroundService(call.argument<String>("peerName") ?: "")
            )
            "stopCallForegroundService" -> result.success(stopCallForegroundService())
            "deviceInfo" -> result.success(deviceInfo())
            else -> result.notImplemented()
        }
    }

    // null معناها: الإذن ده مش محتاج طلب على النسخة دي من أندرويد.
    private fun requiredPermission(name: String?): String? {
        return when (name) {
            "microphone" -> Manifest.permission.RECORD_AUDIO
            // الكاميرا معلنة في المانيفست (بتیجي من بلجن المكالمات)، وأندرويد
            // بيرفض استدعاء كاميرا النظام لو الإذن مش متاخد.
            "camera" -> Manifest.permission.CAMERA
            // أندرويد 13+ بيستخدم منتقي صور النظام اللي مش محتاج إذن.
            "photos" ->
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    null
                } else {
                    Manifest.permission.READ_EXTERNAL_STORAGE
                }
            "notifications" ->
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    Manifest.permission.POST_NOTIFICATIONS
                } else {
                    null
                }
            else -> null
        }
    }

    private fun statusOf(name: String?): String {
        val permission = requiredPermission(name) ?: return GRANTED
        if (checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED) {
            return GRANTED
        }
        // لو النظام مش هيعرض حوار تاني، يبقى مقفول نهائيًا (أو لسه ما اتسألناش،
        // والجانب الـ Dart بيفرّق بين الحالتين بعدد مرات السؤال).
        return if (shouldShowRequestPermissionRationale(permission)) DENIED else PERMANENTLY_DENIED
    }

    private fun requestPermission(name: String?, result: MethodChannel.Result) {
        val permission = requiredPermission(name)
        if (permission == null) {
            result.success(GRANTED)
            return
        }
        if (checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED) {
            result.success(GRANTED)
            return
        }
        // طلب واحد في نفس الوقت: الثاني بيفشل بهدوء بدل ما يعلّق.
        if (pendingResult != null) {
            result.error("busy", "another permission request is in progress", null)
            return
        }
        pendingResult = result
        pendingPermission = name
        requestPermissions(arrayOf(permission), REQUEST_CODE)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == STORAGE_REQUEST_CODE) {
            val storageResult = pendingPermissionResult
            pendingPermissionResult = null
            storageResult?.success(
                grantResults.isNotEmpty() &&
                    grantResults[0] == PackageManager.PERMISSION_GRANTED
            )
            return
        }
        if (requestCode != REQUEST_CODE) return
        val result = pendingResult ?: return
        val name = pendingPermission
        pendingResult = null
        pendingPermission = null
        val granted =
            grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
        result.success(if (granted) GRANTED else statusOf(name))
    }

    // هل النظام مستثني التطبيق من تحسين البطارية؟
    private fun isIgnoringBatteryOptimizations(): Boolean {
        return try {
            val power = getSystemService(PowerManager::class.java) ?: return false
            power.isIgnoringBatteryOptimizations(packageName)
        } catch (_: Exception) {
            false
        }
    }

    // حوار النظام بتاع الإعفاء — بيفتح على طول، من غير أي خطوة زيادة.
    private fun requestIgnoreBatteryOptimizations() {
        try {
            val intent = Intent(
                Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                Uri.parse("package:$packageName"),
            )
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
        } catch (_: Exception) {
            // بعض الشركات (زي XOS) بتشيل الحوار ده: بنفتح إعدادات التطبيق.
            openAppSettings()
        }
    }

    // أندرويد ١٤+ بيقفل الشاشة الكاملة لإشعار المكالمة لو الإذن ده مقفول.
    // أقل من ١٤ مفيش شرط، فبترجع true.
    private fun canUseFullScreenIntent(): Boolean {
        if (Build.VERSION.SDK_INT < 34) return true
        return try {
            val manager = getSystemService(NotificationManager::class.java) ?: return true
            manager.canUseFullScreenIntent()
        } catch (_: Exception) {
            true
        }
    }

    /// [peerName] اسم الطرف التاني، بيتحط في إشعار المكالمة الجارية بدل
    /// النص العام: الإشعار كان بيقول «التطبيق شغّال…» والمستخدم يقراها
    /// كأنها اسم المتصل.
    private fun startCallForegroundService(peerName: String): Boolean {
        return try {
            val intent = Intent(this, CallForegroundService::class.java)
            intent.putExtra(CallForegroundService.EXTRA_PEER_NAME, peerName)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                startForegroundService(intent)
            } else {
                startService(intent)
            }
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun stopCallForegroundService(): Boolean {
        return try {
            stopService(Intent(this, CallForegroundService::class.java))
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun openAppSettings() {
        try {
            val intent = Intent(
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.parse("package:$packageName"),
            )
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
        } catch (_: Exception) {
            // مفيش حاجة تانية نعملها لو النظام رفض
        }
    }

    private fun openNotificationSettings() {
        try {
            val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
            } else {
                Intent(
                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.parse("package:$packageName"),
                )
            }
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
        } catch (_: Exception) {
            openAppSettings()
        }
    }

    // شاشة التشغيل التلقائي مش موحّدة في أندرويد: كل شركة ليها شاشتها.
    // بنجرّب المعروفة، ولو مفيش، بنفتح إعدادات التطبيق.
    private fun openAutostart(): Boolean {
        val candidates = listOf(
            ComponentName(
                "com.miui.securitycenter",
                "com.miui.permcenter.autostart.AutoStartManagementActivity",
            ),
            ComponentName(
                "com.huawei.systemmanager",
                "com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity",
            ),
            ComponentName(
                "com.coloros.safecenter",
                "com.coloros.safecenter.permission.startup.StartupAppListActivity",
            ),
            ComponentName(
                "com.oppo.safe",
                "com.oppo.safe.permission.startup.StartupAppListActivity",
            ),
            ComponentName(
                "com.vivo.permissionmanager",
                "com.vivo.permissionmanager.activity.BgStartUpManagerActivity",
            ),
            ComponentName(
                "com.samsung.android.lool",
                "com.samsung.android.sm.ui.battery.BatteryActivity",
            ),
        )
        for (component in candidates) {
            try {
                val intent = Intent().apply {
                    setComponent(component)
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(intent)
                return true
            } catch (_: Exception) {
                // الشاشة دي مش موجودة على الجهاز ده — بنجرّب اللي بعدها
            }
        }
        openAppSettings()
        return false
    }

    private fun deviceInfo(): Map<String, Any> {
        return mapOf(
            "manufacturer" to (Build.MANUFACTURER ?: ""),
            "brand" to (Build.BRAND ?: ""),
            "model" to (Build.MODEL ?: ""),
            "sdk" to Build.VERSION.SDK_INT,
        )
    }

    // قناة الإشعارات لازم تكون موجودة قبل أي إشعار ييجي، وإلا أندرويد
    // بيرمي الإشعار في قناة عامة من غير صوت ولا بانر.
    private fun needsStoragePermission(): Boolean =
        Build.VERSION.SDK_INT in Build.VERSION_CODES.N..Build.VERSION_CODES.P

    private fun hasStoragePermission(): Boolean {
        if (!needsStoragePermission()) return true
        return checkSelfPermission(Manifest.permission.READ_EXTERNAL_STORAGE) ==
            PackageManager.PERMISSION_GRANTED
    }

    private fun requestStoragePermissionLegacy(result: MethodChannel.Result) {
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
    companion object {
        private const val UPDATE_CHANNEL = "messenger/update"
        private const val MEDIA_IO_CHANNEL = "messenger/media_io"
        private const val INCOMING_CHANNEL = "messenger/incoming"
        private const val TAG = "MainActivity"
        private const val CHANNEL = "messenger/permissions"
        private const val REQUEST_CODE = 4310
        // قناة الاستيراد من الموبايل (أندرويد 9 وأقدم)
        private const val STORAGE_REQUEST_CODE = 4712
        private const val GRANTED = "granted"
        private const val DENIED = "denied"
        private const val PERMANENTLY_DENIED = "permanentlyDenied"
    }
}

package com.abdullah.messenger.notifications

import android.content.Context
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/// تسجيل قناة `rasayel/native_bridge` في أي محرّك Flutter.
///
/// ليه FlutterPlugin مش تسجيل يدوي في `MainActivity`:
/// لما إشعار FCM يوصل والتطبيق مقفول، firebase_messaging بيعمل FlutterEngine
/// من غير MainActivity. المحرّك ده بيشغّل `GeneratedPluginRegistrant` برضه،
/// فلو القناة مسجّلة في بلجن بتتوصل هناك كمان — ولو مسجّلة في
/// `MainActivity.configureFlutterEngine` بس، كل نداء من الـisolate الخلفي
/// بيرمي `MissingPluginException` (الإشعار بيضيع، ومنع التكرار بيبقى أعمى).
///
/// القاعدة اللي الكلاس ده بيحرسها: **مفيش Activity هنا خالص**. اللي بيتخزّن
/// `applicationContext` بس، عشان المحرّك الخلفي مالوش Activity أصلًا، وعشان
/// تسريب Activity في بلجن معناه تسريب الشاشة كلها.
class RasayelNativeBridgePlugin : FlutterPlugin {

    private var channel: MethodChannel? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel = RasayelBridgeHost.attach(
            appContext = binding.applicationContext,
            messenger = binding.binaryMessenger,
        )
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel?.setMethodCallHandler(null)
        channel = null
        RasayelBridgeHost.detach()
    }
}

/// مالك القناة الوحيدة + خيط التنفيذ اللي بيشيل شغل قاعدة البيانات.
///
/// ليه object مش instance: القناة واحدة لكل عملية (نفس الـappContext)،
/// والمحرّكين (الواجهة والخلفية) بيتشاركوا نفس الجسر ونفس القفل.
object RasayelBridgeHost {

    /// خيط واحد: كل نداء من Dart بيتنفّذ بالترتيب. ده اللي بيخلي
    /// check-and-claim في قاعدة البيانات متسلسل حتى لو الواجهة والـisolate
    /// الخلفي ندّوا في نفس اللحظة.
    private val dbExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    /// آخر قناة اتربطت. بتتنادى من طابور الأفعال عشان تبلّغ الواجهة إن فيه
    /// فعل جديد (نداء تنبيه بس، مفيش بيانات بتعدّي من هنا).
    @Volatile
    private var liveChannel: MethodChannel? = null

    fun attach(appContext: Context, messenger: BinaryMessenger): MethodChannel {
        RasayelNotificationBridge.attach(appContext)
        val channel = MethodChannel(messenger, RasayelNotificationBridge.METHOD_CHANNEL)
        channel.setMethodCallHandler { call: MethodCall, result: MethodChannel.Result ->
            // الرد على المين ثريد: MethodChannel.Result لازم يتنادى من
            // الخيط اللي المحرّك مستنيه عليه.
            val reply = MainThreadResult(result)
            dbExecutor.execute {
                try {
                    RasayelNotificationBridge.onMethodCall(call, reply)
                } catch (t: Throwable) {
                    // الجسر بيلف حاجات ممكن ترمي Error من النظام
                    // (OutOfMemory على صورة، LinkageError على أندرويد قديم).
                    reply.error("BRIDGE_FAILED", t.message ?: t.javaClass.simpleName, null)
                }
            }
        }
        liveChannel = channel
        return channel
    }

    fun detach() {
        liveChannel = null
    }

    /// بيبلّغ الواجهة (لو صاحية) إن فيه فعل جديد في الطابور.
    fun notifyPendingAction(action: Map<String, Any?>) {
        val channel = liveChannel ?: return
        mainHandler.post {
            try {
                channel.invokeMethod("onNativePendingAction", action)
            } catch (_: Exception) {
                // الواجهة مش مستنية رد: الفعل محفوظ في الطابور وهيتقرا عند
                // أول drain. مفيش حاجة نعملها هنا.
            }
        }
    }

    /// غلاف بيحوّل الرد للمين ثريد وبيمنع الرد المزدوج (المحرّك بيرمي
    /// IllegalStateException لو نفس الـresult اترد عليه مرتين).
    private class MainThreadResult(private val inner: MethodChannel.Result) :
        MethodChannel.Result {

        @Volatile
        private var replied = false

        override fun success(result: Any?) = post { inner.success(result) }

        override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) =
            post { inner.error(errorCode, errorMessage, errorDetails) }

        override fun notImplemented() = post { inner.notImplemented() }

        private fun post(block: () -> Unit) {
            mainHandler.post {
                if (replied) return@post
                replied = true
                block()
            }
        }
    }
}

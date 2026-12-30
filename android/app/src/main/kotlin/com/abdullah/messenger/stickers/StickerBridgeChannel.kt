package com.abdullah.messenger.stickers

import android.content.Context
import android.net.Uri
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/// قناة Dart ↔ الحزم المستوردة محليًا.
///
/// قناة منفصلة عن قنوات التطبيق التانية عن قصد: الحزم المستوردة بيانات
/// محلية بحتة (مفيش شبكة ولا Supabase)، ولو حصل فيها خطأ مش المفروض
/// يوقّع باقي الجسور.
object StickerBridgeChannel {
    const val CHANNEL = "rasayel/stickers"

    private val ioExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    @Volatile
    private var activeChannel: MethodChannel? = null

    @Volatile
    private var appContextRef: Context? = null

    fun attach(appContext: Context, messenger: BinaryMessenger): MethodChannel {
        val db = RasayelStickerDb.get(appContext)
        appContextRef = appContext
        val channel = MethodChannel(messenger, CHANNEL)
        activeChannel = channel

        channel.setMethodCallHandler { call: MethodCall, result: MethodChannel.Result ->
            ioExecutor.execute {
                try {
                    val reply: Any? = when (call.method) {
                        "listStickerPacks" -> db.getAllPacks().map { it.toMap(includeStickers = false) }
                        "getStickerPack" -> {
                            val key = call.argument<String>("packKey")
                                ?: throw IllegalArgumentException("packKey is required")
                            db.getPackWithStickers(key)?.toMap(includeStickers = true)
                        }
                        "deleteStickerPack" -> {
                            val key = call.argument<String>("packKey")
                                ?: throw IllegalArgumentException("packKey is required")
                            val deleted = db.deletePack(key)
                            if (deleted) notifyPacksChanged()
                            deleted
                        }
                        // حزمة جاهزة من صور WebP (تيليجرام): الشبكة بتحصل في
                        // Dart، والكتابة على الجهاز بتتم هنا في مكان واحد.
                        "importWebpPack" -> {
                            val ctx = appContextRef
                                ?: throw IllegalStateException("channel not attached")
                            val authority = call.argument<String>("authority").orEmpty()
                            val packId = call.argument<String>("packId").orEmpty()
                            val name = call.argument<String>("name").orEmpty()
                            val publisher = call.argument<String>("publisher").orEmpty()
                            val rawUris = call.argument<List<Object?>>("uris").orEmpty()
                            val uris = rawUris.filterIsInstance<String>().map { Uri.parse(it) }
                            when (
                                val imported = StickerPackImporter(ctx).importNamedWebpPack(
                                    sourceAuthority = authority,
                                    externalPackId = packId,
                                    name = name,
                                    publisher = publisher,
                                    uris = uris,
                                )
                            ) {
                                is FetchResult.Ok -> {
                                    notifyPacksChanged()
                                    imported.value.toMap(includeStickers = false)
                                }
                                is FetchResult.Err -> throw IllegalStateException(imported.error.code)
                            }
                        }
                        else -> throw NotImplementedError(call.method)
                    }
                    mainHandler.post { replySafely { result.success(reply) } }
                } catch (_: NotImplementedError) {
                    mainHandler.post { replySafely { result.notImplemented() } }
                } catch (e: Throwable) {
                    mainHandler.post {
                        replySafely {
                            result.error("STICKER_BRIDGE_ERROR", e.message ?: "error", null)
                        }
                    }
                }
            }
        }
        return channel
    }

    fun detach(channel: MethodChannel?) {
        if (channel != null && channel === activeChannel) {
            channel.setMethodCallHandler(null)
            activeChannel = null
        }
    }

    /// بيتنادى بعد إضافة أو حذف حزمة، عشان الشيت يعيد القراءة لو مفتوح.
    /// لو التطبيق مقفول (مفيش محرك شغال) النداء بيبقى لا شيء، والشيت
    /// بيقرا القايمة من جديد أول ما يفتح.
    fun notifyPacksChanged() {
        mainHandler.post {
            // المحرك ممكن يكون اتقفل في اللحظة دي (التطبيق كان مقفول
            // واتفتح بس لشاشة الإضافة)؛ invokeMethod على قناة ميتة بترمي
            // على المين ثريد وتقفل التطبيق بعد ما الحزمة اتحفظت.
            try {
                activeChannel?.invokeMethod("onStickerPacksChanged", null)
            } catch (_: Throwable) {
                // مفيش محرك يسمع: الشيت بيقرا القايمة من جديد أول ما يفتح.
            }
        }
    }

    /// الرد على Dart ممكن يرمي لو القناة اتقفلت في النص (المستخدم قفل
    /// الشيت أو المحرك اتدمر) — الرد وقتها مالوش لازمة، بس مش المفروض
    /// يقتل العملية.
    private inline fun replySafely(block: () -> Unit) {
        try {
            block()
        } catch (_: Throwable) {
            // متعمّد: القناة راحت.
        }
    }

    private fun StoredStickerPack.toMap(includeStickers: Boolean): Map<String, Any?> = mapOf(
        "packKey" to packKey,
        "sourceAuthority" to sourceAuthority,
        "externalPackId" to externalPackId,
        "name" to name,
        "publisher" to publisher,
        "trayIconPath" to trayIconPath,
        "imageDataVersion" to imageDataVersion,
        "isAnimated" to isAnimated,
        "stickerCount" to stickerCount,
        "installedAtMs" to installedAtMs,
        "stickers" to if (includeStickers) {
            stickers.map {
                mapOf(
                    "fileName" to it.fileName,
                    "absolutePath" to it.absolutePath,
                    "emojis" to it.emojis,
                    "isAnimated" to it.isAnimated,
                    "sortOrder" to it.sortOrder,
                )
            }
        } else {
            emptyList<Map<String, Any?>>()
        },
    )
}

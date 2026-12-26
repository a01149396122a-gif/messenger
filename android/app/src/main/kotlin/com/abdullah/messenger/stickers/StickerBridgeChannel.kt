package com.abdullah.messenger.stickers

import android.content.Context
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

    fun attach(appContext: Context, messenger: BinaryMessenger): MethodChannel {
        val db = RasayelStickerDb.get(appContext)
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
                        else -> throw NotImplementedError(call.method)
                    }
                    mainHandler.post { result.success(reply) }
                } catch (_: NotImplementedError) {
                    mainHandler.post { result.notImplemented() }
                } catch (e: Throwable) {
                    mainHandler.post {
                        result.error("STICKER_BRIDGE_ERROR", e.message ?: "error", null)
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
            activeChannel?.invokeMethod("onStickerPacksChanged", null)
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

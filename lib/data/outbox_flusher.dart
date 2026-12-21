import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'chat_repository.dart';
import 'crash_reporting.dart';
import 'media_service.dart';
import 'offline_error.dart';
import 'outbox.dart';
import 'send_rate_limit.dart';

/// تفريغ طابور الإرسال — نص وصور وصوت وملفات.
///
/// قبل كده كان النص بس هو اللي بيتحفظ، والصورة اللي تفشل في نص الرفع كانت
/// بتضيع. دلوقتي الملف بيتنقل لمكان دائم أول ما يدخل الطابور، والتفريغ
/// بيرفعه ويبعته.
///
/// التراجع أسي (10 ثواني، 20، 40… لحد 10 دقايق) بدل جدول ثابت: الشبكة
/// اللي رجعت بتشتغل بسرعة، والشبكة اللي واقعة مش محتاجة محاولة كل ثانية.
class OutboxFlusher {
  OutboxFlusher._();

  static bool _running = false;

  static Duration backoffFor(int attempts) {
    final seconds = 10 * pow(2, min(attempts, 6)).toInt();
    return Duration(seconds: min(seconds, 600)); // design-lint: ok
  }

  /// المصغرة اللي اتحفظت على الجهاز وقت ما الفيديو دخل الطابور (مفيش نت
  /// ساعتها) بتترفع هنا بعد الفيديو، وبتبقى مسار في الباكت زي أي مصغرة.
  ///
  /// فشلها مش بيوقف الإرسال: الفيديو بيتبعت وبيتعرض من غير مصغرة.
  static Future<String?> _uploadThumb(
    String localPath, {
    required String chatId,
    required String uid,
  }) async {
    try {
      final file = File(localPath);
      if (!await file.exists()) return null;
      final stamp = DateTime.now().millisecondsSinceEpoch;
      return await MediaService.instance.upload(
        chatId: chatId,
        uid: uid,
        media: PickedMedia(
          file: file,
          name: 'thumb_$stamp.jpg',
          mime: 'image/jpeg',
          size: await file.length(),
          isImage: true,
        ),
      );
    } catch (_) {
      return null;
    }
  }

  /// [chatId] فاضي = كل المحادثات.
  static Future<void> flush({
    required ChatRepository repository,
    required String uid,
    String? chatId,
  }) async {
    if (_running) return;
    _running = true;
    try {
      final items = chatId == null
          ? await Outbox.instance.all()
          : await Outbox.instance.forChat(chatId);
      final now = DateTime.now();
      for (final item in items) {
        // فشل دائم معروف: مش بنحاول تاني ولا بنأجّل.
        // (الملف أكبر من الحد، أو السيرفر رفضه نهائيًا، أو ملفه ضاع خلاص
        //  — الأخير كان بيتعالج كل دورة كتابة على القرص من غير فايدة.)
        if (item.tooLarge || item.failed || item.lostFile) continue;
        final next = item.nextAttemptAt;
        if (next != null && next.isAfter(now)) continue;
        try {
          if (item.kind == 'edit') {
            final id = item.messageId;
            if (id == null) {
              await Outbox.instance.remove(item.clientMsgId);
              continue;
            }
            await repository.editMessage(
              chatId: item.chatId,
              messageId: id,
              text: item.text,
            );
            await Outbox.instance.remove(item.clientMsgId);
            continue;
          }

          var metadata = item.metadata;
          final localPath = item.localPath;
          final thumbLocal = metadata?['thumb_local'] as String?;
          if (localPath != null) {
            final file = File(localPath);
            if (!await file.exists()) {
              // الملف مش موجود: بنعلّمه بدل ما نشيله. الشات هيقول للمستخدم
              // إن الملف ضاع ويشيله هو بنفسه.
              await Outbox.instance.markLostFile(item.clientMsgId);
              continue;
            }
            final name = (metadata?['name'] as String?) ?? 'ملف';
            final mime = (metadata?['mime'] as String?) ?? 'application/octet-stream';
            // فحص الحجم قبل أي رفع: العنصر اللي ملفه أكبر من الحد بيتعلّم
            // فشل دائم من أول مرة، والملف بيتشال من الجهاز لأنه مش هيتغير.
            // الحد بيتحسب من نوع الملف: الفيديو ٥٠ ميجا والباقي ١٥٠
            // (نفس حدود media-upload-url و media-verify).
            final size =
                (metadata?['size'] as num?)?.toInt() ?? await file.length();
            if (size > MediaService.limitFor(mime: mime)) {
              await Outbox.instance.markTooLarge(item.clientMsgId);
              try {
                await file.delete();
              } catch (_) {
                // اتمسح خلاص
              }
              continue;
            }
            final uploaded = await MediaService.instance.upload(
              chatId: item.chatId,
              uid: uid,
              media: PickedMedia(
                file: file,
                name: name,
                mime: mime,
                size: (metadata?['size'] as num?)?.toInt() ?? await file.length(),
                isImage: item.type == 'image',
              ),
            );
            metadata = <String, dynamic>{...?metadata, 'path': uploaded};
            if (thumbLocal != null) {
              final thumbPath = await _uploadThumb(
                thumbLocal,
                chatId: item.chatId,
                uid: uid,
              );
              metadata = <String, dynamic>{...metadata}
                ..remove('thumb_local');
              if (thumbPath != null) metadata['thumb'] = thumbPath;
            }
          }

          await repository.sendMessage(
            chatId: item.chatId,
            senderId: uid,
            text: item.text,
            clientMsgId: item.clientMsgId,
            type: item.type,
            metadata: metadata,
            replyTo: item.replyTo,
          );
          await Outbox.instance.remove(item.clientMsgId);
          if (localPath != null) {
            try {
              await File(localPath).delete();
            } catch (_) {
              // اتبعت خلاص؛ فشل المسح مش مهم
            }
          }
          if (thumbLocal != null) {
            try {
              final file = File(thumbLocal);
              if (await file.exists()) await file.delete();
            } catch (_) {
              // اتبعتت خلاص
            }
          }
        } catch (e, st) {
          // تقرير غير قاتل: الفشل مش بيقفل التطبيق بس محتاجين نشوفه
          // (رفع اترفض، دالة وقعت، صلاحية مش موجودة...).
          CrashReporting.record(e, st, reason: 'outbox:${item.type}');
          // فشل دائم (الملف كبير، أو مساحة التخزين خلصت): بيتعلّم برسالة
          // للمستخدم وبيكمّل، مش بيتأجل ومش بيوقف باقي الطابور. المشكلة في
          // الملف أو الحساب مش في الشبكة، فإعادة المحاولة بتاكل بطارية
          // وداتا من غير أي فايدة.
          if (MediaService.isPermanentUploadError(e)) {
            await Outbox.instance.markPermanent(
              item.clientMsgId,
              MediaService.permanentUploadMessage(e),
            );
            final stashed = item.localPath;
            if (stashed != null) {
              try {
                await File(stashed).delete();
              } catch (_) {
                // اتمسح خلاص
              }
            }
            continue;
          }
          // حد سرعة الإرسال: مش فشل ومش رفض — بنأجّلها للمدة اللي
          // السيرفر طلبها ونسيبها في الطابور، من غير ما نزوّد عدّاد
          // الرفض (وإلا كانت هتتقفل كفشل دائم بعد 3 محاولات).
          final rateLimit = SendRateLimit.from(e);
          if (rateLimit != null) {
            await Outbox.instance.postpone(
              item.clientMsgId,
              attempts: item.attempts,
              nextAttemptAt: DateTime.now().add(rateLimit.retryAfter),
            );
            continue;
          }
          final attempts = item.attempts + 1;
          // توكن منتهي: بيتجدد لوحده، فمش رفض — إعادة سريعة.
          if (e is PostgrestException && !isTokenError(e)) {
            // رفض من السيرفر (صلاحيات، محادثة اتشالت): الاستنيا مش هتحله.
            // بعد [Outbox.maxRejections] بيبقى failed بزر "حاول تاني" بدل
            // ما يفضل يعيد كل ساعة للأبد.
            final rejections = item.rejections + 1;
            if (rejections >= Outbox.maxRejections) {
              await Outbox.instance.fail(
                item.clientMsgId,
                rejections: rejections,
              );
            } else {
              await Outbox.instance.postpone(
                item.clientMsgId,
                attempts: attempts,
                nextAttemptAt: DateTime.now().add(const Duration(hours: 1)),
                rejections: rejections,
              );
            }
            break;
          }
          await Outbox.instance.postpone(
            item.clientMsgId,
            attempts: attempts,
            nextAttemptAt: DateTime.now().add(backoffFor(attempts)),
          );
          // وقفة عند أول فشل: لو النت قاطع، الباقي هيفشل برضه
          break;
        }
      }
    } finally {
      _running = false;
    }
  }
}

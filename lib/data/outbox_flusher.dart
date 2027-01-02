import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'chat_repository.dart';
import 'crash_reporting.dart';
import 'media_service.dart';
import 'media_storage.dart';
import 'message_send_rejection.dart';
import 'offline_error.dart';
import 'outbox.dart';
import 'send_rate_limit.dart';
import 'wall_clock.dart';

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

  /// رقم آخر محاولة تفريغ بدأت.
  static int _runId = 0;

  /// عدّاد زمني (monotonic) لمحاولة التفريغ الشغالة.
  ///
  /// ليه: لو طلب علّق (سوكت نص مفتوح)، `_running` كان بيفضل true للأبد
  /// وكل تفريغ بعده بيرجع على طول — يعني الرسائل مش بتتبعت خالص لحد ما
  /// التطبيق يتقفل ويتفتح. العدّاد بيخلّينا نفكّ القفل بعد مهلة معقولة.
  static final Stopwatch _runningFor = Stopwatch();

  /// العناصر اللي بيتشغل عليها دلوقتي: clientMsgId → حجز المحاولة.
  ///
  /// قفل `_running` لوحده مش كفاية: بيتفكّ بعد [maxFlushAge] لمحاولة
  /// عالقة، ومحاولة تانية بتقرا نفس عناصر الطابور وتبعت نفس الرسالة تاني.
  /// القفل هنا لكل عنصر عشان التشغيل المتوازي ما يبعتش حاجة مرتين.
  ///
  /// الحجز فيه رمز ووقت بداية: الرمز بيمنع محاولة قديمة علّقت إنها تشيل
  /// حجز المحاولة اللي أخدت العنصر بعدها، والوقت هو اللي بيسقّط الحجز
  /// الميت (شوف [maxItemAge]).
  static final Map<String, ({int token, DateTime since})> _inFlight =
      <String, ({int token, DateTime since})>{};

  static int _claimSeq = 0;

  /// أقصى مدة يفضل فيها العنصر محجوز لمحاولة واحدة.
  ///
  /// قبل كده الحجز ما كانش بيسقط خالص: طلب علّق (سوكت نص مفتوح، رفع على
  /// شبكة ميتة) بيسيب العنصر في [_inFlight] للأبد، وكل تفريغ بعده بيتخطاه
  /// من غير ما يبصّ على الطابور — يعني الرسالة مش بتتبعت غير لما التطبيق
  /// يتقفل ويتفتح. ٣٠ دقيقة أطول من أي رفع/إرسال مسموح في المشروع، وأقصر
  /// بكتير من «للأبد».
  static Duration maxItemAge =
      const Duration(minutes: 30); // design-lint: ok (مهلة، مش حركة)

  /// أقصى مدة نقبلها من غير تقدم قبل ما نعتبر المحاولة عالقة.
  /// ٣ دقايق مش ربع ساعة: رفع واحد عالق على شبكة متقطعة كان بيجمّد
  /// الطابور كله ١٥ دقيقة، وكل رسالة بعده بتستنى على الفاضي.
  static const Duration maxFlushAge = Duration(minutes: 3); // design-lint: ok (مهلة، مش حركة)

  /// أقصى عمر لعنصر في الطابور قبل ما نعلنه فاشل.
  ///
  /// العنصر اللي السيرفر بيرفضه صريح بيتعلّم فاشل على طول (`maxRejections`)،
  /// لكن الفشل العابر (نت متقطع، مهلة، أو كتابة الطابور نفسها بتفشل) عمره
  /// ما بيوقف المحاولة: `attempts` بيزيد و`nextAttemptAt` بيتبعد للأبد.
  /// النتيجة كانت فقاعة «بتتبعت» بساعة كدّابة لساعات، من غير أي أثر
  /// للمستخدم. ٣٠ دقيقة هي النقطة اللي بعدها «مش هتوصل خلاص» أصدق من
  /// «لسه بتحاول» — وبعدها الفقاعة بتتحوّل لعلامة خطأ بزر «حاول تاني».
  static const Duration maxQueuedAge = Duration(minutes: 30); // design-lint: ok (مهلة، مش حركة)

  /// عدد المحاولات اللي بعدها بنستسلم للعنصر اللي عدّى [maxQueuedAge].
  static const int giveUpAfterAttempts = 3;

  /// مهلة الطلب الواحد (إرسال/تعديل).
  ///
  /// `Duration` مش `const` عشان الاختبارات تقدر تقصّرها من غير ما تستنى
  /// ٣٠ ثانية حقيقية.
  static Duration sendTimeout = const Duration(seconds: 30); // design-lint: ok (مهلة شبكة، مش حركة)

  /// الساعة اللي تأجيل المحاولة بيتحسب عليها (حد السرعة والتراجع الأسي).
  ///
  /// الاختبار بيستبدلها بساعة بتتحرك بأمره، فالـ`nextAttemptAt` يتغطّى بمدة
  /// قصيرة بدل ما يستنى ١٠ ثواني أو ساعة حقيقية.
  @visibleForTesting
  static Clock clock = const SystemClock();

  /// مهلة رفع المصغّرة.
  ///
  /// الرفع مش بياخد مهلة افتراضية: سوكت نص ميت كان بيسيب الرفع معلّق بلا
  /// نهاية، والحجز على العنصر يقعد لحد [maxItemAge].
  static Duration uploadTimeout = const Duration(minutes: 2); // design-lint: ok (مهلة شبكة)

  /// أقصى مدة يقعدها رفع الملف من غير أي تقدّم قبل ما نعتبره عالق.
  ///
  /// قبل كده كان سقف كلي دقيقتين على الرفع: ملف ١٥٠ ميجا على 4Mbps
  /// (٥ دقايق تقريبًا) كان بيتقطع دايمًا ويتحوّل «فشل» بعد ٣ محاولات،
  /// رغم إن الرفع شغال تمام. القطع بقى على السكون مش على المدة: الرفع
  /// اللي بيحرز تقدّم بيكمّل لحد ما يخلص، واللي بيقف بيتقطع.
  ///
  /// ٦٠ ثانية أطول من مهلة السكون اللي جوه طبقة التخزين (٤٥ ثانية)،
  /// فالسوكت الميت بيتقطع من هناك الأول بالسبب الحقيقي، وده بيمسك أي
  /// تعليق برّه ستريم البايتات.
  static Duration uploadStallTimeout =
      const Duration(seconds: 60); // design-lint: ok (مهلة شبكة)

  /// ترتيب المحاولة: النص والتعديل الأول، والميديا بعديهم.
  ///
  /// ليه: رفع فيديو ١٥٠ ميجا على شبكة بطيئة بياخد دقايق، ولو كان في أول
  /// الطابور الرسالة النصية اللي بعده بتستنى معاه بلا أي سبب.
  @visibleForTesting
  static List<OutboxItem> orderForFlush(List<OutboxItem> items) {
    final quick = <OutboxItem>[];
    final media = <OutboxItem>[];
    for (final item in items) {
      (item.localPath == null ? quick : media).add(item);
    }
    return <OutboxItem>[...quick, ...media];
  }

  /// تصريف دوري **مستقل عن أي شاشة**.
  ///
  /// كان التصريف الدوري مؤقّت جوه `_ChatScreenState`: يقفل المستخدم الشات
  /// (أو يتنقّل) والمؤقّت بيتشال مع الشاشة، والطابور يقف لحد ما يفتح شات
  /// تاني. في اختبار الضغط ده كان ١٢ رسالة من ٦٠ بتفضل في الطابور من غير
  /// ما حد يحاول يبعتها.
  static Timer? _sweep;
  static ChatRepository? _sweepRepository;
  static String? _sweepUid;

  /// كل قد إيه بنحاول نصرف الطابور من غير أي شاشة مفتوحة.
  static Duration sweepInterval = const Duration(seconds: 10); // design-lint: ok (مؤقّت، مش حركة)

  /// قد إيه بنستنى عنصر مستحق من غير ولا محاولة قبل ما نعلنه فاشل.
  static Duration stalePendingAge = const Duration(seconds: 60); // design-lint: ok (مهلة، مش حركة)

  /// أول مرة شاف فيها التصريف عنصر مستحق من غير ولا محاولة.
  ///
  /// العدّ من اللحظة دي مش من `createdAt`: تطبيق في الخلفية ١٠ دقايق
  /// (المؤقّت مش بيشتغل والتطبيق موقوف) مش معناه إن الرسالة فشلت —
  /// معناه إن محدش كان بيحاول أصلًا. العدّ هنا بيقيس «التصريف شغال
  /// وباين العنصر ومش بيحاول»، وده اللي يستاهل إعلان فشل.
  static final Map<String, DateTime> _firstSeenDue = <String, DateTime>{};

  /// بيشغّل التصريف الدوري للتطبيق كله. آمن لو اتنادى أكتر من مرة.
  static void startSweeper({
    required ChatRepository repository,
    required String uid,
    Duration? interval,
  }) {
    _sweepRepository = repository;
    _sweepUid = uid;
    _sweep ??= Timer.periodic(
      interval ?? sweepInterval,
      (_) {
        final repo = _sweepRepository;
        final id = _sweepUid;
        if (repo == null || id == null) return;
        unawaited(flush(repository: repo, uid: id));
      },
    );
  }

  /// تفريغ فورًا لو التصريف الدوري متظبّط (رجوع التطبيق للمقدمة).
  ///
  /// المؤقّتات مش بتشتغل والتطبيق في الخلفية، فبعد رجوعه أول دورة كانت
  /// بتستنى لحد ١٠ ثواني زيادة. النداء ده بيلغي الانتظار.
  static void resumeNow() {
    final repo = _sweepRepository;
    final id = _sweepUid;
    if (repo == null || id == null) return;
    unawaited(flush(repository: repo, uid: id));
  }

  /// بيوقفه مع الخروج من الحساب.
  static void stopSweeper() {
    _sweep?.cancel();
    _sweep = null;
    _sweepRepository = null;
    _sweepUid = null;
    _firstSeenDue.clear();
  }

  /// للاختبارات: هل التصريف الدوري شغال؟
  @visibleForTesting
  static bool get sweeperRunning => _sweep != null;

  static Duration backoffFor(int attempts) {
    final seconds = 10 * pow(2, min(attempts, 6)).toInt();
    return Duration(seconds: min(seconds, 600)); // design-lint: ok
  }

  /// بينفّذ [action] بمهلة «مفيش تقدّم» بدل سقف زمني كلي.
  ///
  /// [action] بياخد دالة بيبلّغ بيها عن تقدّم؛ كل نداء بيصفّر المؤقّت.
  /// لو عدّت [stall] من غير أي نداء، الـfuture بيكمّل بخطأ مهلة — زي
  /// `.timeout` بالظبط، الرفع نفسه مش بيتلغى، فالطابور بيعيد المحاولة
  /// (والسيرفر عنده unique على client_msg_id فمفيش تكرار).
  static Future<T> _withStallTimeout<T>(
    Future<T> Function(void Function() onProgress) action,
    Duration stall,
  ) {
    final done = Completer<T>();
    Timer? watchdog;
    void arm() {
      watchdog?.cancel();
      watchdog = Timer(stall, () {
        if (done.isCompleted) return;
        done.completeError(
          TimeoutException('no upload progress for ${stall.inSeconds}s', stall),
        );
      });
    }

    arm();
    unawaited(() async {
      try {
        final value = await action(arm);
        if (!done.isCompleted) done.complete(value);
      } catch (error, stack) {
        if (!done.isCompleted) done.completeError(error, stack);
      } finally {
        watchdog?.cancel();
        watchdog = null;
      }
    }());
    return done.future;
  }

  /// بتحجز العنصر للمحاولة الحالية وبترجّع رمز الحجز، أو null لو فيه محاولة
  /// حيّة شغالة عليه.
  ///
  /// الحجز اللي عدّى [maxItemAge] من غير ما يتشال = محاولة ما رجعتش. بناخده
  /// بالرمز الجديد، والمحاولة القديمة لو رجعت بعد كده بتفكّ حجزها هي بس
  /// (شوف [_release]) — فمفيش حجز بيتشال بالغلط من تحت محاولة شغالة.
  ///
  /// إعادة المحاولة آمنة: السيرفر عنده unique على (sender_id, client_msg_id)
  /// وبيرجّع الصف الموجود بدل ما يكرر الرسالة.
  static int? _claim(String clientMsgId) {
    final existing = _inFlight[clientMsgId];
    if (existing != null) {
      if (DateTime.now().difference(existing.since) < maxItemAge) return null;
      CrashReporting.record(
        StateError('outbox item claim stuck for '
            '${DateTime.now().difference(existing.since)}'),
        StackTrace.current,
        reason: 'outbox:item-stuck',
      );
    }
    final token = ++_claimSeq;
    _inFlight[clientMsgId] = (token: token, since: DateTime.now());
    return token;
  }

  /// بتفكّ الحجز — بس لو لسه بتاع المحاولة دي.
  static void _release(String clientMsgId, int token) {
    if (_inFlight[clientMsgId]?.token == token) _inFlight.remove(clientMsgId);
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
      // المصغرة مش دايمًا JPEG: صيغة مخرج أداة الفيديو بتتغيّر، والاسم
      // المحلي `thumb_*.jpg` مش دليل على حاجة. بنشتق النوع والامتداد من
      // البايتات نفسها — نوع غلط بيرجع 415 من media-upload-url.
      final ({String ext, String mime}) type = await _sniffImageType(file);
      final stamp = DateTime.now().millisecondsSinceEpoch;
      return await MediaService.instance.upload(
        chatId: chatId,
        uid: uid,
        media: PickedMedia(
          file: file,
          name: 'thumb_$stamp.${type.ext}',
          mime: type.mime,
          size: await file.length(),
          isImage: true,
        ),
      );
    } catch (_) {
      return null;
    }
  }

  /// النوع الحقيقي للمصغرة من أول بايتاتها (JPEG/PNG/WebP).
  ///
  /// لو مقدرناش نعرف، بنرجع JPEG — نفس السلوك اللي كان قبل كده، عشان
  /// مصغرة مش قادرين نقراها تفضل تمشي زي ما كانت بدل ما ترفض.
  static Future<({String ext, String mime})> _sniffImageType(
    File file,
  ) async {
    List<int> head;
    try {
      head = await file.openRead(0, 12).first;
    } catch (_) {
      head = const <int>[];
    }
    bool at(int i, int value) => i < head.length && head[i] == value;
    if (at(0, 0xFF) && at(1, 0xD8) && at(2, 0xFF)) {
      return (ext: 'jpg', mime: 'image/jpeg');
    }
    if (at(0, 0x89) && at(1, 0x50) && at(2, 0x4E) && at(3, 0x47)) {
      return (ext: 'png', mime: 'image/png');
    }
    if (at(0, 0x52) &&
        at(1, 0x49) &&
        at(2, 0x46) &&
        at(3, 0x46) &&
        at(8, 0x57) &&
        at(9, 0x45) &&
        at(10, 0x42) &&
        at(11, 0x50)) {
      return (ext: 'webp', mime: 'image/webp');
    }
    return (ext: 'jpg', mime: 'image/jpeg');
  }

  /// بيمسح نسخة محلية من الجهاز — لو موجودة.
  /// بيمسح الملف اللي اترفع على التخزين (B2) — للرسالة اللي اتشالت من
  /// الطابور بعد ما رفعها، أو اللي التطبيق قفل وهو بيرفعها.
  ///
  /// قبل كده الملف كان بيفضل على التخزين للأبد: مفيش صف في الداتابيز
  /// بيشاور عليه، ومفيش حد بيمسحه.
  static Future<void> _deleteUploaded(String? path) async {
    if (path == null || path.isEmpty) return;
    try {
      await activeMediaStorage.delete(path);
    } catch (_) {
      // الشبكة أو الصلاحيات: أحسن من إننا نفشّل الطابور كله.
    }
  }

  static Future<void> _deleteLocal(String? path) async {
    if (path == null || path.isEmpty) return;
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // اتمسح خلاص، أو مقفول: مفيش حاجة تتعمل
    }
  }

  /// [chatId] فاضي = كل المحادثات.
  /// عناصر مستحقة من غير ولا محاولة بقالها [stalePendingAge]: بنعلنها
  /// فاشلة بزر «حاول تاني» بدل ما الفقاعة تفضل «بتتبعت» كدبة.
  ///
  /// ليه دورة منفصلة قبل قفل التشغيل: عنصر واحد بيعلّق (سوكت مفتوح أو
  /// رفع كبير) بيقفل باقي الطابور، ولو الفحص كان جوه الحلقة مكانش هشتغل
  /// خالص — وهو ده بالظبط الوقت اللي محتاجينه فيه.
  static Future<void> _flagStalePending({String? chatId}) async {
    final raw = chatId == null
        ? await Outbox.instance.all()
        : await Outbox.instance.forChat(chatId);
    final now = DateTime.now();
    final live = <String>{};
    for (final item in raw) {
      if (item.failed || item.tooLarge || item.lostFile) continue;
      if (item.attempts > 0) continue;
      if (_inFlight.containsKey(item.clientMsgId)) continue;
      if (!item.isDue(now)) continue;
      live.add(item.clientMsgId);
      final seen = _firstSeenDue.putIfAbsent(item.clientMsgId, () => now);
      if (now.difference(seen) <= stalePendingAge) continue;
      _firstSeenDue.remove(item.clientMsgId);
      await Outbox.instance.fail(
        item.clientMsgId,
        rejections: Outbox.maxRejections,
      );
    }
    // الذاكرة ما تتضخّمش: اللي مش بقى مستحق أو مش في الطابور بيتشال.
    _firstSeenDue.removeWhere((String id, DateTime _) => !live.contains(id));
  }

  static Future<void> flush({
    required ChatRepository repository,
    required String uid,
    String? chatId,
  }) async {
    await _flagStalePending(chatId: chatId);
    if (_running) {
      if (_runningFor.elapsed < maxFlushAge) return;
      // محاولة سابقة عالقة: بنفكّها بدل ما الطابور يفضل مقفول للأبد.
      CrashReporting.record(
        StateError('outbox flush stuck for ${_runningFor.elapsed}'),
        StackTrace.current,
        reason: 'outbox:stuck',
      );
    }
    // رقم المحاولة: محاولة قديمة لسه بتخلص ما تفكّش قفل محاولة أحدث.
    final int run = ++_runId;
    _running = true;
    _runningFor
      ..reset()
      ..start();
    try {
      // بصمة الجلسة: المحاولة دي اتبدأت لحساب معيّن. لو المستخدم اتغير
      // (أو الطابور اتصفّر) في نص الحلقة، أي كتابة بعد كده بتبقى على حساب
      // تاني — فبنقف بدل ما نكتب.
      final epoch = Outbox.instance.userEpoch;
      // الطابور غير مربوط بمستخدم (لسه ما اتناداش useUser) مش سبب نوقف:
      // الحارس هنا على تغيّر الحساب، مش على الربط نفسه.
      bool stillCurrent() {
        if (epoch != Outbox.instance.userEpoch) return false;
        final bound = Outbox.instance.uid;
        return bound == null || bound == uid;
      }
      final rawItems = chatId == null
          ? await Outbox.instance.all()
          : await Outbox.instance.forChat(chatId);
      // النص الأول والميديا بعده — رفع كبير مش بيحبس رسالة نصية وراه.
      final items = orderForFlush(rawItems);
      final now = clock.now();
      // حد السرعة بيتحسب لكل مستخدم مش لكل محادثة، فأول ما عنصر ياخده
      // باقي العناصر في نفس الدورة هتاخده برضه. بنأجّلها كلها من غير ما
      // نكلم السيرفر: طابور أوفلاين فيه 45 رسالة كان بيبعت 15 طلب زيادة
      // كلهم مرفوضين.
      DateTime? rateLimitedUntil;
      for (final item in items) {
        // فشل دائم معروف: مش بنحاول تاني ولا بنأجّل.
        // (الملف أكبر من الحد، أو السيرفر رفضه نهائيًا، أو الملف المحلي ضاع).
        // العنصر اللي ملفه ضاع مش محتاج `exists()` كل دورة: حد شافه خلاص
        // وعلّمه، والشات هو اللي بيشيله.
        if (!stillCurrent()) return;
        if (item.tooLarge || item.failed || item.lostFile) continue;

        // عنصر قعد في الطابور أكتر من [maxQueuedAge] ومعاه محاولات كفاية:
        // بنعلنه فاشل بدل ما الفقاعة تفضل «بتتبعت» للأبد. `fail` بيعمل
        // `failed: true`، والشات بيحوّلها لعلامة خطأ بزر «حاول تاني».
        if (now.difference(item.createdAt) > maxQueuedAge &&
            item.attempts >= giveUpAfterAttempts) {
          await Outbox.instance.fail(
            item.clientMsgId,
            rejections: Outbox.maxRejections,
          );
          continue;
        }
        if (!item.isDue(now)) continue;
        // عنصر شغال في تفريغ تاني: منأجّلهوش، هو بيعرف يخلص لوحده.
        if (_inFlight.containsKey(item.clientMsgId)) continue;
        // حد سرعة اتضرب في الدورة دي: باقي العناصر بتتأجل من غير طلب.
        // (بيتأجل قبل أي رفع، فصورة أو فيديو مستني في الطابور ما بيروحش
        // B2 ويتقابل بالرفض بعد ما يرفع.)
        if (rateLimitedUntil != null) {
          await Outbox.instance.postpone(
            item.clientMsgId,
            attempts: item.attempts,
            nextAttemptAt: rateLimitedUntil,
          );
          continue;
        }
        // حجز العنصر بالرمز: من هنا لحد الـfinally هو ملك المحاولة دي.
        final claim = _claim(item.clientMsgId);
        if (claim == null) continue;
        // نبضة تقدم: القفل بيتفكّ على «مفيش تقدم»، مش على مدة المحاولة —
        // رفع ١٥٠ ميجا شغال مش محاولة عالقة.
        _runningFor
          ..reset()
          ..start();
        try {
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
            ).timeout(sendTimeout);
            await Outbox.instance.remove(item.clientMsgId);
            continue;
          }

          var metadata = item.metadata;
          final localPath = item.localPath;
          final thumbLocal = metadata?['thumb_local'] as String?;
          if (localPath != null) {
            // نسخة شغل غير قابلة للـnull: كل تعديل بيتم عليها وبعدين
            // بترجع لـmetadata اللي بيتبعت مع الرسالة.
            final work = <String, dynamic>{...?metadata};
            final file = File(localPath);
            // المسار المرفوع بيتحفظ في الطابور بعد الرفع على طول. لو
            // الإرسال وقع بعد رفع ١٥٠ ميجا، المحاولة الجاية بتلاقيه هنا
            // ومش بترفع الملف من الصفر تاني.
            final alreadyUploaded = (work['path'] as String?)?.trim();
            if (alreadyUploaded == null || alreadyUploaded.isEmpty) {
              if (!await file.exists()) {
                if (!stillCurrent()) return;
                // الملف مش موجود: بنعلّمه بدل ما نشيله. الشات هيقول
                // للمستخدم إن الملف ضاع ويشيله هو بنفسه.
                await Outbox.instance.markLostFile(item.clientMsgId);
                continue;
              }
              final name = (work['name'] as String?) ?? 'ملف';
              final mime =
                  (work['mime'] as String?) ?? 'application/octet-stream';
              // فحص الحجم قبل أي رفع: العنصر اللي ملفه أكبر من الحد بيتعلّم
              // فشل دائم من أول مرة، والملف بيتشال من الجهاز لأنه مش هيتغير.
              // الحد بيتحسب من نوع الملف: فيديو ١٥٠ ميجا، صورة ١٥، وباقي
              // الملفات ٥٠ (أو ٥ للنص).
              final size = (work['size'] as num?)?.toInt() ?? await file.length();
              if (size > MediaService.limitFor(mime: mime)) {
                if (!stillCurrent()) return;
                await Outbox.instance.markTooLarge(item.clientMsgId);
                await _deleteLocal(localPath);
                await _deleteLocal(thumbLocal);
                continue;
              }
              // مهلة «مفيش تقدّم» مش سقف كلي: ملف ١٥٠ ميجا على شبكة
              // بطيئة شغل حقيقي، والسقف الكلي كان بيقطعه في النص.
              final uploaded = await _withStallTimeout<String>(
                (void Function() bump) async => MediaService.instance.upload(
                  chatId: item.chatId,
                  uid: uid,
                  media: PickedMedia(
                    file: file,
                    name: name,
                    mime: mime,
                    size: (work['size'] as num?)?.toInt() ??
                        await file.length(),
                    isImage: item.type == 'image',
                  ),
                  onProgress: (double _) {
                    // البايتات بتتحرك: القفل مش عالق، فتفريغ تاني ما
                    // ياخدوش.
                    _runningFor
                      ..reset()
                      ..start();
                    bump();
                  },
                ),
                uploadStallTimeout,
              );
              if (!stillCurrent()) {
                // التطبيق قفل أو الطابور اتمسح والرفع خلص: الملف على
                // التخزين ومحدش هيعرف عنه حاجة.
                await _deleteUploaded(uploaded);
                return;
              }
              work['path'] = uploaded;
              await Outbox.instance.updateMetadata(item.clientMsgId, work);
            }
            if (thumbLocal != null && (work['thumb'] as String?) == null) {
              final thumbPath = await _uploadThumb(
                thumbLocal,
                chatId: item.chatId,
                uid: uid,
              ).timeout(uploadTimeout);
              if (!stillCurrent()) return;
              // `thumb_local` بيتشال بس لما المصغّرة تطلع فعلًا: لو الرفع
              // فشل (شبكة)، مسحها كان بيسيب الرسالة من غير مصغّرة للأبد
              // رغم إن الملف لسه على الجهاز.
              if (thumbPath != null) {
                work.remove('thumb_local');
                work['thumb'] = thumbPath;
              }
              await Outbox.instance.updateMetadata(item.clientMsgId, work);
            }
            metadata = work;
          }

          if (!stillCurrent()) return;
          // المستخدم ممكن يكون شال الرسالة من الطابور وهو الرفع شغال.
          if (!await Outbox.instance.contains(item.clientMsgId)) {
            // الرسالة اتشالت والملف اترفع خلاص: بيتشال من التخزين هنا،
            // وإلا يفضل يتيم.
            await _deleteUploaded(metadata?['path'] as String?);
            return;
          }
          await repository.sendMessage(
            chatId: item.chatId,
            senderId: uid,
            text: item.text,
            clientMsgId: item.clientMsgId,
            type: item.type,
            metadata: metadata,
            replyTo: item.replyTo,
          ).timeout(sendTimeout);
          if (!stillCurrent()) return;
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
          // الحساب اتغير في نص المحاولة: مفيش داعي نسجّل ولا نكتب حاجة.
          if (!stillCurrent()) return;
          // حد سرعة الإرسال: مش فشل ومش رفض — بنأجّلها للمدة اللي
          // السيرفر طلبها ونسيبها في الطابور، من غير ما نزوّد عدّاد
          // الرفض (وإلا كانت هتتقفل كفشل دائم بعد 3 محاولات).
          // وبنفحصه قبل CrashReporting: ضربة حد سرعة مش عطل، ووجودها في
          // تقارير الكراش بيدفن الأعطال الحقيقية.
          final rateLimit = SendRateLimit.from(e);
          if (rateLimit != null) {
            rateLimitedUntil = clock.now().add(rateLimit.retryAfter);
            await Outbox.instance.postpone(
              item.clientMsgId,
              attempts: item.attempts,
              nextAttemptAt: rateLimitedUntil,
            );
            continue;
          }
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
            // النسخة المحلية بتتمسح بس لو السبب في الملف نفسه (حجم أو
            // نوع): نفس الملف هيفشل بنفس الشكل مهما حاولنا. امتلاء
            // التخزين أو صلاحية مؤقتة مش سبب نمسح فيه النسخة الوحيدة
            // اللي المستخدم عنده — بعد ما المساحة تتفضّى نفس الملف هينفع.
            if (MediaService.isFileFatalError(e)) {
              await _deleteLocal(item.localPath);
              await _deleteLocal(item.metadata?['thumb_local'] as String?);
            }
            continue;
          }
          final attempts = item.attempts + 1;
          // توكن منتهي: بيتجدد لوحده، فمش رفض — إعادة سريعة.
          // `!isOfflineError`: انقطاع اتصال أو deadlock أو statement timeout
          // بيوصل كـPostgrestException برضه. قبل كده كان بيتعامل كرفض من
          // السيرفر: تأجيل ساعة + عدّاد رفض، وبعد ٣ مرات الرسالة تتعلّم
          // فاشلة نهائيًا — بسبب الشبكة بس.
          final bool serverRejection = e is PostgrestException &&
              !isTokenError(e) &&
              !isOfflineError(e);
          if (serverRejection) {
            // رفض نهائي (42501/403: مش عضو، محظور، حساب مش مفعّل):
            // إعادة المحاولة مستحيلة النجاح، فبنعلّمها رفض دائم بسبب مفهوم
            // من أول مرة. قبل كده كانت بتعدّ ٣ محاولات وتعلّمها فاشلة بزر
            // «حاول تاني»، والمستخدم بيدوس على حاجة مالهاش حل.
            final permanent = PermanentSendRejection.from(e);
            if (permanent != null) {
              await Outbox.instance.markPermanent(
                item.clientMsgId,
                permanent.reason,
              );
              continue;
            }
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
                nextAttemptAt: clock.now().add(const Duration(hours: 1)), // design-lint: ok (مؤقت أو مهلة، مش حركة)
                rejections: rejections,
              );
            }
            // مش بنوقف الطابور هنا: الرفض على محادثة واحدة (صلاحية،
            // محادثة اتشالت) مش سبب يمنع رسالة محادثة تانية تتبعت.
            continue;
          }
          await Outbox.instance.postpone(
            item.clientMsgId,
            attempts: attempts,
            nextAttemptAt: clock.now().add(backoffFor(attempts)),
          );
          // وقفة عند أول فشل شبكة: لو النت قاطع، الباقي هيفشل برضه.
          break;
        }
        } finally {
          _release(item.clientMsgId, claim);
        }
      }
    } finally {
      // مفيش clear هنا: ده كان بيلغي حماية التكرار. تفريغ B بياخد القفل
      // وهو شايف عنصر لسه في _inFlight (تفريغ A بيرفع فيديو كبير)، ولما
      // يخلص بيفضّي المجموعة كلها — فتفريغ C يبعته تاني. الشيل بيحصل
      // لكل عنصر في الـfinally الداخلي.
      if (run == _runId) {
        _running = false;
        _runningFor
          ..stop()
          ..reset();
      }
    }
  }
}

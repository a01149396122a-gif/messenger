import 'dart:collection';
import 'dart:io';

import 'package:flutter/widgets.dart';

import '../../data/auth_service.dart';
import '../../data/chat_repository.dart' show newClientMessageId;
import '../../data/crash_reporting.dart';
import '../../data/media_cache.dart';
import '../../data/media_service.dart';
import '../../data/offline_error.dart';
import '../../data/voice_service.dart';
import '../../domain/models/message.dart';
import 'chat_screen.dart';
import 'chat_voice_bubble.dart' show formatVoiceDuration;
import 'voice_progress.dart';

/// تحكم الصوت في شاشة الشات: التشغيل/الإيقاف، وإرسال التسجيل.
///
/// **نقل ميكانيكي بحت.** الأجساد جاية حرفيًا من `_ChatScreenState` في
/// `chat_screen.dart` (`_toggleVoice` ١١٢٦٨–١١٤٠٧، `_sendVoice` ١١١٦١–١١٢٦٦،
/// `_durationLabel` ١١٤٠٩)، ومفيش أي تغيير في المنطق. التغيير الوحيد:
/// أسماء الحقول بقت عامة عشان الميكسِن يبقى مصدر الحقيقة الوحيد (الحقل
/// الخاص مش بيتشاف من مكتبة تانية في Dart)، والمساعدة اللي لسه في الشات
/// بقت أعضاء مجرّدة تحت.
///
/// **التركيب عند الـLead:** `_ChatScreenState` ياخد
/// `with ChatVoiceControls`، وتتشال منه الدوال التلاتة والحقول اللي هنا،
/// والحقول اللي فضلت في الشات تتنادى من غير `_` (خريطة الأسماء في
/// التقرير). مشترك مع [ChatScreen] فالملفين بيستوردوا بعض — ده عادي في
/// Dart (import دائري).
mixin ChatVoiceControls on State<ChatScreen> {
  // ── الحالة اللي الميكسِن بيملكها (كانت في `_ChatScreenState`) ──

  /// كان `_playingVoiceUrl`.
  String? playingVoiceUrl;

  /// مسار الرسالة اللي بتتشغّل دلوقتي (مش اللينك).
  ///
  /// على الويب بنشغّل لينك موقّع جديد كل مرة، واللينك بيتغيّر مع كل طلب،
  /// فالمقارنة باللينك كانت بتخلي الضغطة التانية على رسالة شغالة تفتكرها
  /// رسالة جديدة وتعيد التشغيل من الأول بدل ما توقف.
  ///
  /// كان `_playingVoicePath`.
  String? playingVoicePath;

  /// موضع تشغيل الرسالة الصوتية.
  ///
  /// ValueNotifier واحدة بتتحدّث من نبضة كل ٢٠٠ مللي في الشات (من
  /// [VoiceProgressClock])، وفقاعة الصوت الشغالة هي اللي بتسمعها. قبل كده
  /// كل نبضة كانت بتمشي في setState على الشاشة كلها.
  /// المسار اللي بيتنزّل دلوقتي: مؤشر صغير جوه زر التشغيل بدل ما الدوس
  /// يبان كأنه ما عملش حاجة.
  ///
  /// كان `_voiceLoadingPath`.
  String? voiceLoadingPath;

  /// كان `_voicePosition`.
  final ValueNotifier<Duration> voicePosition =
      ValueNotifier<Duration>(Duration.zero);

  /// مؤقت نبض الشريط: بيقرا الموضع الحقيقي كل ٢٠٠ مللي.
  ///
  /// الستريم لوحده مش كفاية على الويب (شوف [VoiceProgressClock])، ومؤقت
  /// ثابت في الشات هو اللي بيملأ الفراغ.
  ///
  /// كان `_voiceClock` (المؤقّت نفسه `_voiceTick` فضل في الشات مع
  /// [startVoiceTick] و[stopVoiceTick]).
  final VoiceProgressClock voiceClock = VoiceProgressClock();

  /// طول الرسالة الصوتية اللي بتتشغّل دلوقتي.
  ///
  /// الساعة بتزوّد الزمن لوحدها لما المشغل يفضل `buffering`، فمن غير السقف
  /// ده الشريط بيعدّي آخر الرسالة ويفضل ماشي لو `completed` ما وصلش.
  ///
  /// كان `_voiceTotal`.
  Duration voiceTotal = Duration.zero;

  /// التشغيل واقف مؤقتًا (مش خلص): الشريط والموضع بيفضلوا زي ما هم.
  ///
  /// كان `_voicePaused`.
  bool voicePaused = false;

  /// كان `_sendingVoice`.
  bool sendingVoice = false;

  // ── سطح الشات اللي الميكسِن بيستخدمه (بيفضل في `chat_screen.dart`) ──
  //
  // دي مش نسخ: ولا واحدة منها بتخزّن حاجة، كلها أعضاء مجرّدة الشات
  // بينفّذها بالحقول والدوال اللي عنده أصلًا.

  /// كان `_toast`.
  void toast(String message, {String? actionLabel, VoidCallback? onAction});

  /// كان `_startVoiceTick`.
  void startVoiceTick();

  /// كان `_stopVoiceTick`.
  void stopVoiceTick();

  /// كان `_replyingTo` (حقل: لازم getter وsetter).
  ChatMessage? get replyingTo;
  set replyingTo(ChatMessage? value);

  /// كان `_bySeq`.
  SplayTreeMap<int, ChatMessage> get bySeq;

  /// كان `_beginUpload`.
  void beginUpload(String label, Future<void> Function() retry);

  /// كان `_endUpload`.
  void endUpload();

  /// كان `_dismissUpload`.
  void dismissUpload();

  /// كان `_failUpload`.
  void failUpload(String message);

  /// كان `_onUploadProgress`.
  void onUploadProgress(double value);

  /// كان `_queueMedia`.
  Future<void> queueMedia({
    required File file,
    required String name,
    required String mime,
    required int size,
    required bool isImage,
    required String text,
    required String type,
    String? replyTo,
    Map<String, dynamic>? extra,
    String? clientMsgId,
  });

  /// كان `_discardTempAfterSend`.
  Future<void> discardTempAfterSend(File? file);

  /// كان `_schedulePostSendHousekeeping`.
  void schedulePostSendHousekeeping({
    bool includeRead = true,
    bool includeReactions = true,
  });

  // ── الدوال المتنقلة ──

  Future<void> sendVoice(RecordedVoice clip, {String? clientMsgId}) async {
    // الماكينة بتنده من `onReadyToSend`، وممكن تبلّغ بعد ما الشات يتقفل.
    if (!mounted || sendingVoice) return;
    setState(() => sendingVoice = true);
    // الـid بيتعمل مرة واحدة ويتقفل عليه في إعادة المحاولة: السيرفر بيمنع
    // التكرار على العمود ده، فلو المحاولة الأولى وصلت والرد ضاع، الإعادة
    // بترجّع نفس الصف بدل ما تطلع رسالة صوتية تانية.
    final String clientId = clientMsgId ?? newClientMessageId();
    beginUpload(
      'الرسالة الصوتية',
      () => sendVoice(clip, clientMsgId: clientId),
    );
    // على الويب التسجيل بيبقى بايتس في الذاكرة (مفيش ملف)، وعلى الموبايل
    // ملف في الكاش. الاتنين بيروحوا لنفس مسار الرفع.
    final bytes = clip.bytes;
    final file = clip.file;
    final media = bytes != null
        ? PickedMedia.fromBytes(
            bytes: bytes,
            name: clip.name,
            mime: clip.mime,
          )
        : PickedMedia(
            file: file!,
            name: clip.name,
            mime: clip.mime,
            size: clip.size,
          );
    try {
      final path = await MediaService.instance.upload(
        chatId: widget.chat.id,
        uid: widget.me.id,
        media: media,
        onProgress: onUploadProgress,
      );
      final sent = await widget.repository.sendMessage(
        chatId: widget.chat.id,
        senderId: widget.me.id,
        text: '',
        clientMsgId: clientId,
        type: 'voice',
        metadata: {
          ...media.toMetadata(path),
          // المدة بكسر عشري + بالملي: الثواني الصحيحة كانت بتقص 0.78 ث من
          // مقطع 5.78، والعداد كان بيوقف عندها.
          'duration': clip.duration.inMilliseconds / 1000,
          'duration_ms': clip.duration.inMilliseconds,
          if (clip.waveform != null) 'waveform': clip.waveform,
        },
        replyTo: replyingTo?.id,
      );
      if (!mounted) return;
      endUpload();
      setState(() {
        if (sent != null) bySeq[sent.seq] = sent;
        // شريط الرد بيقفل مع أي إرسال خلص، حتى لو السيرفر رجّع null:
        // قبل كده كان بيفضل مفتوح والرسالة اللي بعده تطلع باقتباس مش مقصود.
        replyingTo = null;
      });
      if (sent != null) {
        schedulePostSendHousekeeping(
          includeRead: false,
          includeReactions: false,
        );
        await discardTempAfterSend(file);
      }
    } catch (e) {
      if (!mounted) return;
      if (MediaService.isPermanentUploadError(e)) {
        dismissUpload();
        toast(MediaService.permanentUploadMessage(e));
        return;
      }
      if (isOfflineError(e) && file != null) {
        dismissUpload();
        await queueMedia(
          file: file,
          name: clip.name,
          mime: clip.mime,
          size: clip.size,
          isImage: false,
          text: '',
          type: 'voice',
          replyTo: replyingTo?.id,
          extra: <String, dynamic>{
            'duration': clip.duration.inSeconds,
            if (clip.waveform != null) 'waveform': clip.waveform,
          },
        );
      } else {
        // على الويب مفيش ملف يتحفظ في الطابور، فبنعرض إعادة المحاولة.
        failUpload('فشل رفع الرسالة الصوتية — ${AuthService.arabicError(e)}');
      }
    } finally {
      // الرد ما يفضلش معلّق بعد إرسال الصوت: كان بيسبق إنه يفضل متسجّل
      // فالرسالة الجديدة تطلع وفيها اقتباس مش مقصود.
      if (mounted) {
        setState(() {
          sendingVoice = false;
          replyingTo = null;
        });
      } else {
        replyingTo = null;
      }
    }
  }

  Future<void> toggleVoice(ChatMessage message) async {
    final path = message.attachmentPath;
    if (path == null) return;
    // الفويس بيتشغّل من الملف المحلي: أول مرة بيتنزّل، وبعدها فوري بدون نت.
    if (mounted) setState(() => voiceLoadingPath = path);
    File? file;
    // على الويب مفيش ملفات على القرص أصلًا، فالبحث في الكاش بيفشل بعد ما
    // ياخد دورة كاملة لطلب لينك موقّع، وبعدها بنطلب لينك تاني — كل ده قبل
    // ما الصوت يبدأ. ده كان سبب التأخير بعد الدوس، فبنروح على اللينك
    // الموقّع مرة واحدة.
    if (!kIsWeb) {
      try {
        file = await MediaCache.instance.get(path);
      } catch (error, stack) {
        // شبكة أمان: MediaCache.get بتبلع أخطاء التنزيل وترجّع null، فالمسار
        // ده نادر — الفشل الحقيقي بيتغطى في الفرع اللي تحت.
        // قبل كده الخطأ كان بيتاكل في
        // unawaited، فالمستخدم بيدوس على التشغيل ومفيش أي رد خالص — لا صوت
        // ولا رسالة. دلوقتي بيقول له إيه اللي حصل، والسبب بيتسجل.
        CrashReporting.recordUnexpected(
          error,
          stack,
          reason: 'voice_download',
          stage: 'voice_download',
        );
        if (!mounted) return;
        setState(() => voiceLoadingPath = null);
        toast('الملف الصوتي مش راضي ينزل — جرّب تاني');
        return;
      }
    }
    if (mounted) setState(() => voiceLoadingPath = null);
    String? url = file?.path;
    if (url == null && kIsWeb) {
      // على الويب مفيش ملفات على القرص (dart:io مش موجود)، فبنشغّل اللينك
      // الموقّع مباشرة. قبل كده الفويس على الويب كان بيقول «مش موجود على
      // السيرفر» والملف موجود فعلًا.
      final signed = await MediaService.instance.signedUrl(path);
      if (signed != null && signed.isNotEmpty) url = signed;
    }
    if (url == null) {
      // فشل صامت = المستخدم بيدوس ومفيش أي رد. لازم يعرف إن الملف مش
      // موجود على التخزين مش إن الزرار بايظ — والسبب المسجّل بيفرّق بين
      // «مش موجود» و«فشل تنزيل».
      final reason = MediaCache.instance.lastFailureFor(path);
      if (kDebugMode) {
        debugPrint('voice download failed: $path -> ${reason ?? 'unknown'}');
      }
      if (mounted) {
        // 404 من مسار التنزيل معناه «مش موجود» زي not_found بالظبط.
        final bool missing =
            reason == null || reason == 'not_found' || reason == 'http_404';
        toast(missing
            ? 'الملف الصوتي مش موجود على السيرفر'
            : 'الملف الصوتي مش راضي ينزل — جرّب تاني');
      }
      return;
    }
    if (!mounted) return;
    final direct = kIsWeb && file == null;
    final VoiceTapAction action = voiceTapAction(
      sameMessage: playingVoicePath == path && playingVoiceUrl != null,
      playing: VoiceService.instance.isPlaying,
      paused: voicePaused,
    );
    if (action == VoiceTapAction.pause) {
      // نفس الرسالة:
      // - شغالة: وقف مؤقت. الموضع بيفضل، ومفيش reset — الضغطة اللي بعدها
      //   بتكمّل من نفس النقطة (كان بينادي stopPlayback فبيرجع للأول).
      // - واقفة: كمّل من المكان اللي وقف عنده.
      await VoiceService.instance.pausePlayback();
      stopVoiceTick();
      if (mounted) setState(() => voicePaused = true);
      return;
    }
    if (action == VoiceTapAction.resume) {
      voicePaused = false;
      startVoiceTick();
      if (mounted) setState(() {});
      final resumed = direct
          ? await VoiceService.instance.play(playingVoiceUrl!)
          : await VoiceService.instance.playFile(url);
      if (!resumed && mounted) {
        setState(() {
          voicePaused = false;
          playingVoiceUrl = null;
          playingVoicePath = null;
        });
      }
      return;
    }
    // تشغيل جديد: الشريط بيرجع للصفر قبل أي رقم قديم، وإلا الفقاعة الجديدة
    // بتظهر على نسبة الرسالة اللي قبلها لحد ما أول نبضة توصل (كانت بتقف
    // عند ٤٥٪ وهي لسه ما بدأتش).
    voiceClock.start();
    voicePaused = false;
    // المدة المخزّنة أساس بس: العداد بياخد طول الملف الحقيقي من المشغل
    // أول ما يبقى معروف (شوف [_tickVoice]).
    voiceTotal = message.voiceDuration;
    voicePosition.value = Duration.zero;
    startVoiceTick();
    setState(() {
      playingVoiceUrl = url;
      playingVoicePath = path;
    });
    final started = direct
        ? await VoiceService.instance.play(url)
        : await VoiceService.instance.playFile(url);
    if (!started) {
      // الملف المحلي ممكن يكون تالف، أو الصيغة مش مدعومة على الجهاز.
      // بنجرب اللينك الموقّع مباشرة قبل ما نقول للمستخدم إنها مش شغالة،
      // وقبل كده كان الفشل بيتاكل ومفيش أي رد على الدوس.
      final signed = await MediaService.instance.signedUrl(path);
      final played = (signed != null && signed.isNotEmpty)
          ? await VoiceService.instance.play(signed)
          : false;
      if (!played) {
        stopVoiceTick();
        voiceClock.reset();
        if (mounted) {
          setState(() {
            playingVoiceUrl = null;
            playingVoicePath = null;
          });
          final why = VoiceService.instance.lastPlaybackError;
          toast(why == null || why.isEmpty
              ? 'الرسالة الصوتية مش بتشتغل على الجهاز ده'
              : 'مش بتشتغل: ${why.length > 90 ? why.substring(0, 90) : why}');
        }
        return;
      }
      // الاحتياطي شغّل اللينك الموقّع: الساعة تبدأ من الأول للرابط ده.
      voiceClock.start();
      voicePosition.value = Duration.zero;
    }
    // نهاية التشغيل بقت من حالة المشغل نفسها ([_onVoiceState])، مش من
    // فحص بعد ٨٠٠ مللي: just_audio بيسيب `playing = true` بعد نهاية المقطع
    // (الحالة بتبقى `completed`)، فالفحص القديم ما كانش بيلقط النهاية أبدًا،
    // والزرار والمؤشر بيفضلوا «شغّال» على آخر رقم للأبد.
  }

  String durationLabel(int seconds) => formatVoiceDuration(seconds);
}

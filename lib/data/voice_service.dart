import 'dart:async';
import '../core/design_tokens/voice_tokens.dart';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart'
    show debugPrint, kIsWeb, kReleaseMode, visibleForTesting;
import 'package:audio_session/audio_session.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'crash_reporting.dart';
import 'permission_service.dart';
import 'voice_playback_support.dart';
import 'voice_recorder_web_stub.dart'
    if (dart.library.js_interop) 'voice_recorder_web.dart';

/// رسالة صوتية جاهزة للإرسال.
///
/// على الموبايل بتبقى ملف ([file])، وعلى الويب بتبقى بايتس ([bytes]):
/// المتصفح بيسجل في الذاكرة ومفيش ملف على القرص أصلًا.
class RecordedVoice {
  RecordedVoice({
    required File file,
    required this.duration,
    required this.size,
    this.mime = 'audio/mp4',
    this.waveform,
  })  : file = file,
        bytes = null,
        name = file.uri.pathSegments.last;

  RecordedVoice.bytes({
    required Uint8List this.bytes,
    required this.name,
    required this.duration,
    required this.size,
    required this.mime,
    this.waveform,
  }) : file = null;

  final File? file;
  final Uint8List? bytes;

  /// اسم الملف اللي بيتحفظ بيه في الباكيت.
  final String name;

  final Duration duration;
  final int size;

  /// الموجة المضغوطة: ٤٨ رقم من ٠ لـ١٠٠ بتمشي مع الرسالة في الميتاداتا.
  ///
  /// المستقبِل بيرسم شكل الرسالة الصوتية من الأرقام دي قبل ما ينزّل الملف،
  /// فما بيبقاش عنده مستطيل فاضي لحد ما التنزيل يخلص.
  final List<int>? waveform;

  /// نوع الملف اللي الإنكودر طلعه فعلًا — بيتبعت للباكت زي ما هو.
  /// (Opus بيطلع audio/ogg، وAAC بيطلع audio/mp4، والويب بيطلع mp4/ogg.)
  final String mime;
}

/// تسجيل الصوت وتشغيله.
///
/// التسجيل بيتحفظ في مجلد الكاش المؤقت (مش في ذاكرة التطبيق الدائمة)،
/// وبيترفع على نفس الباكت ونفس المسار اللي الصور بترفع عليه.
/// نتيجة محاولة بدء التسجيل. سبب الفشل مهم: «مفيش ميك» و«الإذن مرفوض»
/// و«الميك مشغول» بيعالجوا بطرق مختلفة، والمستخدم لازم يعرف أي واحد.
enum VoiceStartResult { ok, denied, noDevice, busy, unsupported, failed }

class VoiceService {
  VoiceService._();

  static final VoiceService instance = VoiceService._();

  AudioRecorder _recorder = AudioRecorder();

  AudioPlayer? _playerCache;

  /// المشغّل — واحد بس لكل التطبيق، وده اللي بيضمن إن صوت واحد بيشتغل.
  /// بيتبني أول مرة يُستخدم (مش وقت إنشاء الـsingleton) عشان الاختبار
  /// يقدر يحقن بديل قبل أول تشغيل.
  AudioPlayer get _player => _playerCache ??= _buildPlayer();

  /// استبدال للاختبارات بس. مقفول في نسخة الإصدار: `kReleaseMode` ثابت
  /// وقت الترجمة، فالفرع بيتشال بالكامل من الـrelease.
  @visibleForTesting
  static AudioPlayer Function()? debugPlayerFactory;

  static AudioPlayer _buildPlayer() =>
      (!kReleaseMode && debugPlayerFactory != null)
          ? debugPlayerFactory!()
          : AudioPlayer();

  /// مسجّل الويب (MediaRecorder) — شغال بس على المتصفح.
  final VoiceRecorderWeb _web = VoiceRecorderWeb();

  DateTime? _startedAt;
  String? _currentPath;
  String _currentMime = 'audio/mp4';

  /// الرابط الشغال دلوقتي — بنحتفظ بيه بنفسنا لأن AudioPlayer ملهاش
  /// getter بيرجّع الـ url اللي اتحمّل.
  String? _playingUrl;

  bool _audioSessionReady = false;

  /// جلسة صوت واحدة للتطبيق كله.
  ///
  /// `speech()` هي الفئة الصح لرسالة صوتية: من غيرها أي مكالمة أو فيديو
  /// في تطبيق تاني بيوقف المشغّل من غير ما الواجهة تعرف — والزرار بيفضل
  /// «شغّال» والصوت ساكت، وده بيقرأ عند المستخدم كـ«الزرار بيعلّق».
  ///
  /// الإعداد بيتم مرة واحدة، وأي فشل بيتبلع: في التستات مفيش plugin أصلاً،
  /// والإعداد مش شرط لتشغيل الصوت.
  Future<void> _ensureAudioSession() async {
    if (_audioSessionReady) return;
    _audioSessionReady = true;
    try {
      final AudioSession session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.speech());
      // مفيش مرجع محفوظ للاشتراك عن قصد: المشغّل singleton بيعيش عمر
      // التطبيق، والاشتراك ماسكه الـstream نفسه. حقل مش مقروء كان
      // بيضيف warning وبيكسر بوابة المحلّل.
      session.becomingNoisyEventStream.listen((_) {
        // سحب السماعة بيوقف التشغيل زي واتساب، بدل ما الصوت يفضل طالع
        // من سماعة الموبايل والناس حوالين المستخدم تسمعه.
        if (_player.playing) unawaited(_player.pause());
      });
    } catch (error) {
      debugPrint('audio session setup skipped: $error');
    }
  }
  bool _recording = false;

  bool get isRecording => _recording;

  /// المسار اللي بنسجل فيه دلوقتي (لو بيسجل).
  String? get currentPath => _currentPath;

  Stream<PlayerState> get playerState => _player.playerStateStream;

  /// موضع التشغيل الحالي — لشريط التقدم على الفقاعة.
  Stream<Duration> get positionStream => _player.positionStream;

  Duration get position => _player.position;
  Duration? get duration => _player.duration;

  /// أقصى مدة تسجيل واحدة — من `VoiceTokens` مش رقم تاني هنا.
  ///
  /// كان `Duration(minutes: 10)` مكتوب هنا، والتوكن بيقول ١٥: رقمين
  /// لمصدر حقيقة واحد، والماكينة بتوقف عند ١٥ والشاشة عند ١٠، فاللي
  /// بيسري فعليًا ١٠ من غير ما حد يعرف ليه.
  ///
  /// 15 دقيقة × 64kbps ≈ 7.2 ميجا — لسه تحت حد الرفع (150 ميجا) بمساحة
  /// كبيرة، والتسجيل بيتوقف لوحده عند السقف.
  static const Duration maxRecording =
      Duration(milliseconds: VoiceTokens.maxRecordingMs);

  /// سرعات التشغيل المتاحة. الترتيب مقصود: كل دوسة تزود، وبعد 2x ترجع 1x.
  static const List<double> speeds = <double>[1.0, 1.5, 2.0];

  double get speed => _player.speed;

  /// مفتاح السرعة المحفوظة لكل مستخدم على الجهاز.
  ///
  /// السرعة تفضيل شخصي: حساب تاني على نفس الجهاز لازم يبدأ من 1x،
  /// والمستخدم لازم يلاقي اختياره زي ما هو بعد قفل التطبيق.
  static const String _speedPrefsPrefix = 'voice_speed_v1_';

  String _speedScope = 'anon';
  bool _speedLoaded = false;

  /// بتربط السرعة بالمستخدم الحالي وتحمّل آخر اختيار ليه.
  Future<void> bindUser(String uid) async {
    final scope = uid.isEmpty ? 'anon' : uid;
    if (_speedLoaded && _speedScope == scope) return;
    _speedScope = scope;
    _speedLoaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getDouble('$_speedPrefsPrefix$scope');
      if (stored != null && speeds.contains(stored)) {
        await setSpeed(stored, persist: false);
      } else {
        // مفيش تفضيل محفوظ للحساب ده: لازم نرجّع 1x. من غير كده المشغل
        // بيفضل على سرعة الحساب اللي قبله (2x مثلًا) والحساب الجديد
        // بيلاقي الرسايل الصوتية طالعة بسرعة من غير ما يطلب.
        await setSpeed(1.0, persist: false);
      }
    } catch (error) {
      debugPrint('[voice] $error');
      // مفيش تفضيل محفوظ — 1x
    }
  }

  Future<void> setSpeed(double value, {bool persist = true}) async {
    try {
      await _player.setSpeed(value);
    } catch (error) {
      debugPrint('[voice] $error');
      // مش حرج
    }
    if (!persist) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('$_speedPrefsPrefix$_speedScope', value);
    } catch (error) {
      debugPrint('[voice] $error');
      // السرعة شغالة في الجلسة دي بس
    }
  }

  Future<void> seekTo(Duration position) async {
    try {
      await _player.seek(position);
    } catch (error) {
      debugPrint('[voice] $error');
      // مش حرج
    }
  }

  /// بيسأل على إذن الميكروفون ولو اتوافق عليه بيبدأ التسجيل.
  /// بيرجع false لو المستخدم رفض أو التسجيل مش متاح.
  ///
  /// الإنكودر: Opus 32 kbps أحادي على أندرويد، وAAC-LC 64 kbps على أي
  /// منصة تانية. السبب إن Opus بيدي نفس وضوح الكلام تقريبًا بثلث الحجم
  /// (فويس 12 ثانية: 145 ك.ب → 49 ك.ب، أي توفير ~66% في الرفع والتنزيل)،
  /// لكن مش كل المشغلات بتشغله بره أندرويد، فمش بنخاطر بمنصة تانية.
  /// ولو إنكودر Opus مش متاح على الجهاز (أندرويد قديم) بنرجع لـAAC في نفس
  /// الضغطة — التسجيل ما بيفشلش أبدًا.
  Future<bool> start() async => await startDetailed() == VoiceStartResult.ok;

  /// زي [start] بس بترجّع سبب الفشل بدل true/false.
  ///
  /// على الويب `getUserMedia` بيرمي `NotFoundError` لما الجهاز مالوش ميك،
  /// و`NotAllowedError` لما الإذن مرفوض، و`NotReadableError` لما الميك
  /// مشغول. قبل كده كلهم كانوا بيرجعوا false ورسالة واحدة («محتاج إذن
  /// الميكروفون») — أو ولا حاجة خالص.
  Future<VoiceStartResult> startDetailed() async {
    final forced = debugStartResult;
    if (forced != null) {
      _recording = forced == VoiceStartResult.ok;
      _startedAt = _recording ? DateTime.now() : null;
      return forced;
    }
    if (_recording) return VoiceStartResult.ok;
    if (kIsWeb) return _startWeb();
    try {
      // إذن الميكروفون من مكان واحد زي باقي الأذونات: نفس الرسالة ونفس
      // معالجة «مرفوض نهائي» على أندرويد، مش سؤال مباشر للبلجن.
      final permission =
          await PermissionService.instance.ensure(AppPermission.microphone);
      if (permission == PermissionOutcome.denied ||
          permission == PermissionOutcome.blocked) {
        return VoiceStartResult.denied;
      }
      final dir = await getTemporaryDirectory();
      final stamp = DateTime.now().millisecondsSinceEpoch;

      // سابقًا كنا بنسجل Opus 32k على أندرويد لتوفير الحجم، وطلع إن
      // مش كل الأجهزة بتشغّله عند التشغيل (الملف بيتسجل ويتشاف في
      // السيرفر، وبعدين الزرار بيدوس ومفيش صوت). الرسالة اللي مش
      // بتتسمع أغلى بكتير من ٢٠ كيلوبايت زيادة، فبنستخدم AAC-LC دايمًا:
      // مدعوم في كل نسخ أندرويد ومن غير أي مشغل إضافي.
      // AAC احتياطي: مونو ٤٨ ك.ب/ث. الاستيريو ٦٤ كان بيضاعف الحجم مقابل
      // فرق مش مسموع في فويس واحد.
      final path = '${dir.path}/voice_$stamp.m4a';
      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 48000,
          numChannels: 1,
          sampleRate: 44100,
        ),
        path: path,
      );
      _currentPath = path;
      _currentMime = 'audio/mp4';
      _startedAt = DateTime.now();
      _recording = true;
      return VoiceStartResult.ok;
    } catch (e, stack) {
      _recording = false;
      _currentPath = null;
      await _releaseRecorder();
      final result = _classify(e);
      _reportRecordFailure(
        e,
        stack,
        result,
        stage: 'record_start',
        mime: 'audio/mp4',
      );
      return result;
    }
  }

  /// فشل التسجيل بسبب معروف (إذن مرفوض، مفيش جهاز، الميك مشغول) بيتقال
  /// للمستخدم ومش عطل في التطبيق. اللي مفيش له تصنيف
  /// ([VoiceStartResult.failed]) هو اللي بيتبعت لـ Crashlytics — ده اللي
  /// بيفاجئنا ومحتاج سبب.
  static void _reportRecordFailure(
    Object error,
    StackTrace stack,
    VoiceStartResult result, {
    required String stage,
    required String mime,
  }) {
    if (result != VoiceStartResult.failed) return;
    CrashReporting.recordUnexpected(
      error,
      stack,
      reason: 'voice_$stage',
      stage: stage,
      mime: mime,
    );
  }

  /// تصنيف خطأ المنصة إلى سبب يفهمه المستخدم — نفس التصنيف اللي
  /// [startDetailed] بيرجّعه، ومتاح للمسارات التانية اللي بتتعامل مع
  /// استثناءات المتصفح مباشرة (ماكينة التسجيل في الشات).
  static VoiceStartResult classifyStartError(Object error) => _classify(error);

  /// للاختبارات: نفس التصنيف المستخدم في [startDetailed].
  static VoiceStartResult classifyForTest(Object error) => _classify(error);

  /// التسجيل على الويب: مفيش ملف ومفيش مجلد مؤقت — `MediaRecorder` بيرجّع
  /// بايتس في الذاكرة، والصيغة بتتختار من اللي المتصفح بيدعمه والمسموح
  /// في الباكيت (mp4 أو ogg).
  Future<VoiceStartResult> _startWeb() async {
    try {
      if (!VoiceRecorderWeb.supported) return VoiceStartResult.unsupported;
      await _web.start();
      _currentPath = null;
      _currentMime = _web.mime;
      _startedAt = DateTime.now();
      _recording = true;
      return VoiceStartResult.ok;
    } catch (e, stack) {
      _recording = false;
      _currentPath = null;
      final result = _classify(e);
      _reportRecordFailure(
        e,
        stack,
        result,
        stage: 'record_start_web',
        mime: _web.mime,
      );
      await _web.cancel();
      return result;
    }
  }

  /// تصنيف خطأ المنصة إلى سبب يفهمه المستخدم.
  static VoiceStartResult _classify(Object error) {
    final text = error.toString().toLowerCase();
    bool has(List<String> keys) => keys.any(text.contains);
    if (has(<String>[
      'notfounderror',
      'device not found',
      'no audio input',
      'requested device not found'
    ])) {
      return VoiceStartResult.noDevice;
    }
    if (has(<String>[
      'notallowederror',
      'permission denied',
      'permission_denied',
      'not allowed',
      // صفحة مش https أو iframe مش سامح بالميك: المتصفح بيرمي
      // SecurityError. مش فشل عابر — إعادة المحاولة مش هتنجح.
      'securityerror',
      // المستخدم قفل نافذة الإذن من غير ما يختار.
      'permissiondismissed',
      'permission dismissed',
    ])) {
      return VoiceStartResult.denied;
    }
    if (has(
        <String>['notreadableerror', 'trackstart', 'device in use', 'busy'])) {
      return VoiceStartResult.busy;
    }
    if (has(<String>[
      'unsupported',
      'not supported',
      // المتصفح بيقولها كده: «no supported audio type» — من غير «not»،
      // فكانت بتقع في «فشل عابر» والرسالة تقول «جرّب تاني» على حاجة مش
      // هتتغير بإعادة المحاولة.
      'no supported',
      'notsupported',
      'not implemented',
      // متصفح قديم مفيهوش MediaRecorder أصلاً.
      'mediarecorder is not defined',
      'mediarecorder is undefined'
    ])) {
      return VoiceStartResult.unsupported;
    }
    return VoiceStartResult.failed;
  }

  /// خطاف للاختبارات: لو موجود، [stop] بيرجّعه بدل ما يسأل الميك الحقيقي.
  ///
  /// من غيره مفيش طريقة تعمل fake recorder: الحزمة `record` بتفتح قناة
  /// منصة، والتستات بتبقى إما بتتخطى التسجيل أو بتفترض إنه نجح — وده
  /// السبب اللي خلّى «رسالة صوت فاضية» تعدي لكل التستات وتوصل للمستخدم.
  @visibleForTesting
  static Future<RecordedVoice?> Function()? debugStopOverride;

  /// خطاف للاختبارات: لو موجود، [startDetailed] بيرجّعه ويعلّم إن التسجيل
  /// شغال من غير ما يفتح الميك الحقيقي. محتاجينه عشان نختبر مسار
  /// «سجّل → وقف → إرسال» كامل من الشاشة، مش من الخدمة لوحدها.
  @visibleForTesting
  static VoiceStartResult? debugStartResult;

  /// بيوقف التسجيل ويرجع الملف. بيرجع null لو مفيش تسجيل أو حصل خطأ.
  Future<RecordedVoice?> stop() async {
    final override = debugStopOverride;
    if (override != null) {
      _recording = false;
      _startedAt = null;
      return override();
    }
    if (!_recording) return null;
    if (kIsWeb) return _stopWeb();
    final started = _startedAt;
    _recording = false;
    _startedAt = null;
    try {
      final path = await _recorder.stop();
      final target = path ?? _currentPath;
      _currentPath = null;
      if (target == null) return null;
      final file = File(target);
      if (!await file.exists()) return null;
      final size = await file.length();
      final duration =
          started == null ? Duration.zero : DateTime.now().difference(started);
      // أقل من ثانية = ضغطة بالغلط، مش رسالة
      if (size < VoiceTokens.minVoiceFileBytes ||
        duration.inMilliseconds < VoiceTokens.minRecordingMs) {
        try {
          await file.delete();
        } catch (error) {
      debugPrint('[voice] $error');
    }
        return null;
      }
      return RecordedVoice(
        file: file,
        duration: duration,
        size: size,
        mime: _currentMime,
      );
    } catch (error, stack) {
      debugPrint('[voice] $error');
      _currentPath = null;
      // التسجيل وقف والملف مش موجود: الرسالة الصوتية بتضيع من غير أثر.
      CrashReporting.recordUnexpected(
        error,
        stack,
        reason: 'voice_record_stop',
        stage: 'record_stop',
        mime: _currentMime,
      );
      return null;
    } finally {
      await _releaseRecorder();
    }
  }

  /// وقف تسجيل الويب: البايتس بترجع من المتصفح مباشرة.
  Future<RecordedVoice?> _stopWeb() async {
    final started = _startedAt;
    final mime = _currentMime;
    _recording = false;
    _startedAt = null;
    _currentPath = null;
    Uint8List? bytes;
    try {
      bytes = await _web.stop();
    } catch (error, stack) {
      debugPrint('[voice] $error');
      bytes = null;
      CrashReporting.recordUnexpected(
        error,
        stack,
        reason: 'voice_record_stop_web',
        stage: 'record_stop_web',
        mime: mime,
      );
    } finally {
      try {
        await _web.cancel();
      } catch (error) {
        debugPrint('voice web recorder cleanup failed: $error');
      }
    }
    if (bytes == null || bytes.lengthInBytes < VoiceTokens.minVoiceFileBytes) {
      return null;
    }
    final duration =
        started == null ? Duration.zero : DateTime.now().difference(started);
    // أقل من ثانية = ضغطة بالغلط، مش رسالة.
    if (duration.inMilliseconds < VoiceTokens.minRecordingMs) return null;
    final stamp = DateTime.now().millisecondsSinceEpoch;
    return RecordedVoice.bytes(
      bytes: bytes,
      // الامتداد من النوع نفسه: ملف MP3 كان بيتسمى `.m4a` لأن الشرط كان
      // «ogg ولا m4a»، وده بيلخبط كل حاجة بتعتمد على الامتداد (المشاركة،
      // الحفظ على الجهاز، والمتصفح).
      name: 'صوت_$stamp.${audioExtensionForMime(mime)}',
      duration: duration,
      size: bytes.lengthInBytes,
      mime: mime,
    );
  }

  /// بيلغي التسجيل ويمسح الملف.
  Future<void> cancel() async {
    final path = _currentPath;
    _recording = false;
    _startedAt = null;
    _currentPath = null;
    if (kIsWeb) {
      try {
        await _web.cancel();
      } catch (error) {
      debugPrint('[voice] $error');
    }
      return;
    }
    try {
      // cancel() مش stop(): stop بيحفظ الملف ويسيب المسجل في وضع مش مضمون،
      // ولو رمى استثناء المايك بيفضل محجوز ومحدش عارف.
      await _recorder.cancel();
    } catch (error, stack) {
      debugPrint('voice cancel failed: $error');
      CrashReporting.recordUnexpected(
        error,
        stack,
        reason: 'voice_record_cancel',
        stage: 'record_cancel',
        mime: _currentMime,
      );
    } finally {
      await _releaseRecorder();
    }
    if (path != null) {
      try {
        final f = File(path);
        if (await f.exists()) await f.delete();
      } catch (error) {
      debugPrint('[voice] $error');
    }
    }
  }

  /// بيشغّل رابط صوت. لو نفس الرابط شغال دلوقتي بيوقف.
  /// تشغيل ملف من الكاش المحلي (مفيش نت ولا لينك موقّع).
  Future<bool> playFile(String path) async {
    // الخطأ بيتكتب من المحاولة الجديدة بس. من غير التصفير ده، أول فشل
    // بيفضل معلّق على الخدمة، والشات بيعتمد على إنه `null` عشان يرجّع
    // الزرار من «شغّال» لـ«شغّل» — فكان بيفضل شغّال للأبد بعد أول فشل.
    _lastPlaybackError = null;
    await _ensureAudioSession();
    try {
      if (_player.playing && _playingUrl == path) {
        await _player.pause();
        return true;
      }
      if (_playingUrl != path) {
        await _player.setFilePath(path);
      }
      _playingUrl = path;
      // مش unawaited: أي خطأ جوه play() (ملف تالف، فك ترميز، AudioFocus
      // مرفوض) كان بيطلع بره الـtry والزرار يقول «بيشغّل» ومفيش صوت خالص.
      await _player.play();
      return true;
    } catch (e, stack) {
      // قبل كده كان الخطأ بيتاكل هنا: الزرار بيتدوس ومفيش صوت ومفيش
      // رسالة، فالمستخدم مش عارف إذا الملف تالف ولا التطبيق بايظ.
      _lastPlaybackError = e.toString();
      _playingUrl = null;
      // ملف محلي مش بيتشغّل: الملف تالف أو فك الترميز فشل — عطل حقيقي.
      CrashReporting.recordUnexpected(
        e,
        stack,
        reason: 'voice_play_file',
        stage: 'play_file',
      );
      return false;
    }
  }

  /// آخر سبب فشل لتشغيل صوت — الشاشة بتعرضه للمستخدم.
  String? _lastPlaybackError;
  String? get lastPlaybackError => _lastPlaybackError;

  Future<bool> play(String url) async {
    // نفس السبب: الخطأ مالوش لازمة بعد ما محاولة جديدة تبدأ.
    _lastPlaybackError = null;
    await _ensureAudioSession();
    try {
      if (_player.playing && _playingUrl == url) {
        await _player.pause();
        return true;
      }
      if (_playingUrl != url) {
        await _player.setUrl(url);
        _playingUrl = url;
      }
      await _player.play();
      return true;
    } catch (e) {
      _lastPlaybackError = e.toString();
      _playingUrl = null;
      return false;
    }
  }

  /// إيقاف مؤقت: الموضع بيفضل زي ما هو، والاستكمال بيكمّل من نفس النقطة.
  ///
  /// `stop()` بترجّع للموضع صفر وتخلّي `_playingUrl` فاضي، فالشات ما كانش
  /// بيفرّق بين «وقف مؤقت» و«خلص» — والضغطة اللي بعدها كانت بتبدأ من الأول.
  Future<void> pausePlayback() async {
    try {
      await _player.pause();
    } catch (error) {
      debugPrint('[voice] $error');
    }
  }

  Future<void> stopPlayback() async {
    try {
      await _player.stop();
    } catch (error) {
      debugPrint('[voice] $error');
    }
    _playingUrl = null;
  }

  /// الرابط الشغال دلوقتي (لعرض زر الإيقاف على الرسالة الصح).
  String? get playingUrl => _playingUrl;

  bool get isPlaying => _player.playing;

  Future<void> _releaseRecorder({bool replace = true}) async {
    final AudioRecorder recorder = _recorder;
    try {
      await recorder.dispose();
    } catch (error) {
      debugPrint('[voice] recorder dispose failed: $error');
    } finally {
      if (replace && identical(_recorder, recorder)) {
        _recorder = AudioRecorder();
      }
    }
  }

  Future<void> dispose() async {
    _recording = false;
    _startedAt = null;
    _currentPath = null;
    await _releaseRecorder(replace: false);
    try {
      await _player.dispose();
    } catch (error) {
      debugPrint('[voice] $error');
    }
  }
}

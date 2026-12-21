import 'dart:async';
import 'dart:io';

import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// رسالة صوتية جاهزة للإرسال.
class RecordedVoice {
  const RecordedVoice({
    required this.file,
    required this.duration,
    required this.size,
    this.mime = 'audio/mp4',
  });

  final File file;
  final Duration duration;
  final int size;

  /// نوع الملف اللي الإنكودر طلعه فعلًا — بيتبعت للباكت زي ما هو.
  /// (Opus بيطلع audio/ogg، وAAC بيطلع audio/mp4.)
  final String mime;

  String get name => file.uri.pathSegments.last;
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

  final AudioRecorder _recorder = AudioRecorder();
  final AudioPlayer _player = AudioPlayer();

  DateTime? _startedAt;
  String? _currentPath;
  String _currentMime = 'audio/mp4';

  /// الرابط الشغال دلوقتي — بنحتفظ بيه بنفسنا لأن AudioPlayer ملهاش
  /// getter بيرجّع الـ url اللي اتحمّل.
  String? _playingUrl;
  bool _recording = false;

  bool get isRecording => _recording;

  /// المسار اللي بنسجل فيه دلوقتي (لو بيسجل).
  String? get currentPath => _currentPath;

  Stream<PlayerState> get playerState => _player.playerStateStream;

  /// موضع التشغيل الحالي — لشريط التقدم على الفقاعة.
  Stream<Duration> get positionStream => _player.positionStream;

  Duration get position => _player.position;
  Duration? get duration => _player.duration;

  /// أقصى مدة تسجيل واحدة. 32kbps (Opus) × 10 دقايق ≈ 2.4 ميجا، وAAC
  /// 64kbps × 10 دقايق ≈ 4.8 ميجا — الاتنين تحت حد الباكت (10 ميجا) بمساحة،
  /// والتسجيل بيتوقف لوحده عند السقف.
  static const Duration maxRecording = Duration(minutes: 10);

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
      }
    } catch (_) {
      // مفيش تفضيل محفوظ — 1x
    }
  }

  Future<void> setSpeed(double value, {bool persist = true}) async {
    try {
      await _player.setSpeed(value);
    } catch (_) {
      // مش حرج
    }
    if (!persist) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('$_speedPrefsPrefix$_speedScope', value);
    } catch (_) {
      // السرعة شغالة في الجلسة دي بس
    }
  }

  Future<void> seekTo(Duration position) async {
    try {
      await _player.seek(position);
    } catch (_) {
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
    if (_recording) return VoiceStartResult.ok;
    try {
      if (!await _recorder.hasPermission()) return VoiceStartResult.denied;
      final dir = await getTemporaryDirectory();
      final stamp = DateTime.now().millisecondsSinceEpoch;

      if (Platform.isAndroid) {
        final opusPath = '${dir.path}/voice_$stamp.ogg';
        try {
          await _recorder.start(
            const RecordConfig(
              encoder: AudioEncoder.opus,
              bitRate: 32000,
              numChannels: 1,
              sampleRate: 48000,
            ),
            path: opusPath,
          );
          _currentPath = opusPath;
          _currentMime = 'audio/ogg';
          _startedAt = DateTime.now();
          _recording = true;
          return VoiceStartResult.ok;
        } catch (_) {
          // إنكودر Opus مش موجود: نكمل بـAAC تحت.
          try {
            final leftover = File(opusPath);
            if (await leftover.exists()) await leftover.delete();
          } catch (_) {}
        }
      }

      final path = '${dir.path}/voice_$stamp.m4a';
      await _recorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000),
        path: path,
      );
      _currentPath = path;
      _currentMime = 'audio/mp4';
      _startedAt = DateTime.now();
      _recording = true;
      return VoiceStartResult.ok;
    } catch (e) {
      _recording = false;
      _currentPath = null;
      return _classify(e);
    }
  }

  /// للاختبارات: نفس التصنيف المستخدم في [startDetailed].
  static VoiceStartResult classifyForTest(Object error) => _classify(error);

  /// تصنيف خطأ المنصة إلى سبب يفهمه المستخدم.
  static VoiceStartResult _classify(Object error) {
    final text = error.toString().toLowerCase();
    bool has(List<String> keys) => keys.any(text.contains);
    if (has(<String>['notfounderror', 'device not found', 'no audio input', 'requested device not found'])) {
      return VoiceStartResult.noDevice;
    }
    if (has(<String>['notallowederror', 'permission denied', 'permission_denied', 'not allowed'])) {
      return VoiceStartResult.denied;
    }
    if (has(<String>['notreadableerror', 'trackstart', 'device in use', 'busy'])) {
      return VoiceStartResult.busy;
    }
    if (has(<String>['unsupported', 'not supported', 'notsupported', 'not implemented'])) {
      return VoiceStartResult.unsupported;
    }
    return VoiceStartResult.failed;
  }

  /// بيوقف التسجيل ويرجع الملف. بيرجع null لو مفيش تسجيل أو حصل خطأ.
  Future<RecordedVoice?> stop() async {
    if (!_recording) return null;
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
      final duration = started == null
          ? Duration.zero
          : DateTime.now().difference(started);
      // أقل من ثانية = ضغطة بالغلط، مش رسالة
      if (size < 1024 || duration.inMilliseconds < 700) {
        try {
          await file.delete();
        } catch (_) {}
        return null;
      }
      return RecordedVoice(
        file: file,
        duration: duration,
        size: size,
        mime: _currentMime,
      );
    } catch (_) {
      _currentPath = null;
      return null;
    }
  }

  /// بيلغي التسجيل ويمسح الملف.
  Future<void> cancel() async {
    final path = _currentPath;
    _recording = false;
    _startedAt = null;
    _currentPath = null;
    try {
      await _recorder.stop();
    } catch (_) {}
    if (path != null) {
      try {
        final f = File(path);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
  }

  /// بيشغّل رابط صوت. لو نفس الرابط شغال دلوقتي بيوقف.
  /// تشغيل ملف من الكاش المحلي (مفيش نت ولا لينك موقّع).
  Future<void> playFile(String path) async {
    try {
      if (_player.playing && _playingUrl == path) {
        await _player.pause();
        return;
      }
      if (_playingUrl != path) {
        await _player.setFilePath(path);
      }
      _playingUrl = path;
      unawaited(_player.play());
    } catch (_) {
      // الملف مش موجود أو تلف — الشاشة بتعرض الحالة الافتراضية
    }
  }

  Future<void> play(String url) async {
    try {
      if (_player.playing && _playingUrl == url) {
        await _player.pause();
        return;
      }
      if (_playingUrl != url) {
        await _player.setUrl(url);
        _playingUrl = url;
      }
      unawaited(_player.play());
    } catch (_) {
      // رابط موقّع انتهى أو نت وقع
    }
  }

  Future<void> stopPlayback() async {
    try {
      await _player.stop();
    } catch (_) {}
    _playingUrl = null;
  }

  /// الرابط الشغال دلوقتي (لعرض زر الإيقاف على الرسالة الصح).
  String? get playingUrl => _playingUrl;

  bool get isPlaying => _player.playing;

  Future<void> dispose() async {
    try {
      await _recorder.dispose();
    } catch (_) {}
    try {
      await _player.dispose();
    } catch (_) {}
  }
}

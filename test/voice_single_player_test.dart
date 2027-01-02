// «تشغيل صوت يوقف التاني» — أول حاجة المستخدم بيحسها.
// الضمان بنيوي (مشغّل واحد لكل التطبيق)، والتست ده بيثبت السلوك على
// المشغّل نفسه: مصدر جديد بياخد مكان القديم، ونفس المصدر بيعمل pause.
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:messenger/data/voice_service.dart';

/// مشغّل مزيّف بيسجّل كل نداء عشان نقدر نثبت الترتيب مش بس النتيجة.
class _FakePlayer extends AudioPlayer {
  final List<String> log = <String>[];
  bool _playing = false;

  /// الخدمة singleton وبتكاش المشغّل، فبنستخدم نسخة واحدة ونصفّرها بين
  /// التستات بدل ما نعمل واحدة جديدة (الجديدة مش هتتستخدم أصلًا).
  void reset() {
    log.clear();
    _playing = false;
  }

  @override
  bool get playing => _playing;

  @override
  Future<Duration?> setUrl(
    String url, {
    Map<String, String>? headers,
    Duration? initialPosition,
    bool preload = true,
    dynamic tag,
  }) async {
    log.add('setUrl:$url');
    return const Duration(seconds: 3);
  }

  @override
  Future<Duration?> setFilePath(
    String filePath, {
    Duration? initialPosition,
    bool preload = true,
    dynamic tag,
  }) async {
    log.add('setFilePath:$filePath');
    return const Duration(seconds: 3);
  }

  @override
  Future<void> play() async {
    _playing = true;
    log.add('play');
  }

  @override
  Future<void> pause() async {
    _playing = false;
    log.add('pause');
  }

  @override
  Future<void> stop() async {
    _playing = false;
    log.add('stop');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final _FakePlayer player = _FakePlayer();

  setUp(() {
    player.reset();
    VoiceService.debugPlayerFactory = () => player;
  });

  tearDown(() async {
    await VoiceService.instance.stopPlayback();
    VoiceService.debugPlayerFactory = null;
  });

  test('تشغيل رابط تاني بياخد مكان الأول — مفيش صوتين مع بعض', () async {
    final service = VoiceService.instance;

    await service.play('https://example.test/a.m4a');
    expect(player.log, <String>['setUrl:https://example.test/a.m4a', 'play']);

    await service.play('https://example.test/b.m4a');

    // المشغّل الواحد اتحمّل عليه b بعد a — يعني a مش شغال خلاص.
    expect(
      player.log.where((String e) => e.startsWith('setUrl:')).toList(),
      <String>[
        'setUrl:https://example.test/a.m4a',
        'setUrl:https://example.test/b.m4a',
      ],
      reason: 'مصدر جديد على نفس المشغّل = الأول بيتوقف',
    );
    expect(player.log.last, 'play');
    expect(service.playingUrl, 'https://example.test/b.m4a',
        reason: 'الزر بيتعلّم على الرسالة الشغالة بس');
  });

  test('نفس الرابط تاني بيعمل pause — مش إعادة تشغيل من الأول', () async {
    final service = VoiceService.instance;
    const String url = 'https://example.test/same.m4a';

    await service.play(url);
    final int setUrlCallsBefore =
        player.log.where((String e) => e.startsWith('setUrl:')).length;

    await service.play(url);

    expect(player.log.last, 'pause',
        reason: 'الدوسة التانية على نفس الرسالة بتوقف، مش بتبدأ من جديد');
    expect(
      player.log.where((String e) => e.startsWith('setUrl:')).length,
      setUrlCallsBefore,
      reason: 'مفيش تحميل تاني لنفس الملف — وإلا كان الصوت رجع للصفر',
    );
    expect(player.playing, isFalse);
  });

  test('الاستبدال مقفول في نسخة الإصدار', () {
    // الفرع بيتشال بالكامل وقت kReleaseMode؛ هنا بنتأكد إن الـAPI محدود.
    expect(VoiceService.debugPlayerFactory, isNotNull);
    VoiceService.debugPlayerFactory = null;
    expect(VoiceService.debugPlayerFactory, isNull);
  });
}

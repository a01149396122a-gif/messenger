import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart' show ProcessingState;
import 'package:messenger/features/chat/voice_progress.dart';

/// الشريط اللي بيقف في النص: الحالة `ready` والموضع متجمّد.
///
/// ملف `voice_progress.dart` نفسه بيقول في تعليقه إن `AudioPlayer.position`
/// بيتجمّد لما الحالة تخرج من `ready`، وإن على الويب `timeupdate` مش دوري.
/// **بس فرع `ready` في `tick` كان بيثق في `real` وخلاص** — فلو الموضع اتجمّد
/// والحالة لسه `ready` (وده اللي بيحصل على الويب بين `canplaythrough` واحد
/// والتالي)، الشريط بيقف على آخر رقم للأبد. التعليق بيسمّي ده بالحرف:
/// «الشريط بيقف في النص».
void main() {
  late DateTime now;
  late VoiceProgressClock clock;

  setUp(() {
    now = DateTime(2026, 12, 30, 10);
    clock = VoiceProgressClock(now: () => now)..start();
  });

  Duration beat(Duration real,
          {bool playing = true,
          ProcessingState state = ProcessingState.ready,
          Duration total = const Duration(seconds: 10)}) =>
      clock.tick(real: real, playing: playing, state: state, speed: 1, total: total);

  test('حالة ready وموضع متجمّد: الشريط يمشي بالساعة مش يقف', () {
    beat(Duration.zero);
    // الموضع فضل صفر ثانية كاملة (timeupdate مش دوري على الويب).
    now = now.add(const Duration(seconds: 1));
    final shown = beat(Duration.zero);
    expect(shown.inMilliseconds, greaterThanOrEqualTo(900),
        reason: 'الشريط وقف على صفر والموضع متجمّد — «بيقف في النص»');
  });

  test('الموضع الحقيقي لما يتقدّم هو اللي بيغلب', () {
    beat(Duration.zero);
    now = now.add(const Duration(milliseconds: 200));
    // الموضع اتقدّم أكتر من الساعة (قراءة حقيقية أحدث).
    final shown = beat(const Duration(seconds: 3));
    expect(shown, const Duration(seconds: 3));
  });

  test('الشريط ما يعدّيش طول الرسالة', () {
    beat(Duration.zero);
    now = now.add(const Duration(seconds: 30));
    final shown = beat(Duration.zero, total: const Duration(seconds: 10));
    expect(shown, const Duration(seconds: 10));
    expect(clock.reachedEnd, isTrue);
  });

  test('واقف (playing=false): الشريط يثبت على الموضع الحقيقي', () {
    beat(Duration.zero);
    now = now.add(const Duration(seconds: 2));
    final shown = beat(const Duration(seconds: 4), playing: false);
    expect(shown, const Duration(seconds: 4));
    // والساعة ما بتزودش وهو واقف.
    now = now.add(const Duration(seconds: 5));
    expect(beat(const Duration(seconds: 4), playing: false), const Duration(seconds: 4));
  });
}

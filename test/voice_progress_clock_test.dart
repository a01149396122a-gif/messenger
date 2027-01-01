import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart' show ProcessingState;
import 'package:messenger/features/chat/voice_progress.dart';

/// قياس المؤشر قبل وبعد: الرقم الحقيقي من المشغل مقابل اللي بيتعرض.
///
/// السيناريو اللي المستخدم شافه على الويب: الصوت شغال، والمشغل مابيبعتش
/// أرقام موضع دورية (`timeupdate` مابيعملش broadcast)، و`position` بيرجع
/// آخر رقم ثابت لما الحالة تخرج من `ready`.
void main() {
  test('القاعدة القديمة (position بس) بتجمّد الشريط على رقم ثابت', () {
    // نفس قاعدة just_audio: بيحسب من آخر حدث بس لو الحالة ready.
    Duration oldRule({
      required Duration real,
      required bool playing,
      required ProcessingState state,
      required Duration lastEvent,
    }) =>
        playing && state == ProcessingState.ready ? real : lastEvent;

    Duration shown = Duration.zero;
    for (var i = 0; i < 10; i++) {
      // المشغل بيقول buffering و`position` واقف على صفر (زي الويب بعد
      // waiting/stalled: مفيش طريق راجع لـready غير canplaythrough).
      shown = oldRule(
        real: Duration.zero,
        playing: true,
        state: ProcessingState.buffering,
        lastEvent: shown,
      );
    }
    expect(shown, Duration.zero,
        reason: 'ده اللي المستخدم شافه: المؤشر واقف في النص');
  });

  test('بعد الإصلاح: المؤشر بيمشي مع الصوت والستريم ساكت', () {
    DateTime now = DateTime(2026, 12, 26, 8, 0, 0);
    final clock = VoiceProgressClock(now: () => now)..start();

    // أول ما المشغل يبقى ready: نتبنّى الرقم الحقيقي (صفر في البداية).
    clock.tick(
      real: Duration.zero,
      playing: true,
      state: ProcessingState.ready,
      speed: 1,
    );

    // عشر نبضات (٢ ثانية) والمشغل بيقول buffering من غير أي رقم جديد.
    for (var i = 0; i < 10; i++) {
      now = now.add(const Duration(milliseconds: 200));
      clock.tick(
        real: Duration.zero,
        playing: true,
        state: ProcessingState.buffering,
        speed: 1,
      );
    }
    expect(clock.shown.inMilliseconds, closeTo(2000, 1),
        reason: 'المؤشر المفروض يمشي مع الزمن الفعلي للصوت');
  });

  test('الرقم الحقيقي بيتبنّى لما الحالة تبقى ready', () {
    DateTime now = DateTime(2026, 12, 26, 8, 0, 0);
    final clock = VoiceProgressClock(now: () => now)..start();
    clock.tick(
      real: Duration.zero,
      playing: true,
      state: ProcessingState.buffering,
      speed: 1,
    );
    now = now.add(const Duration(milliseconds: 200));
    final shown = clock.tick(
      real: const Duration(milliseconds: 1200),
      playing: true,
      state: ProcessingState.ready,
      speed: 1,
    );
    expect(shown, const Duration(milliseconds: 1200));
  });

  test('المؤشر ما بيرجعش لورا لما الستريم يبعت رقم قديم', () {
    DateTime now = DateTime(2026, 12, 26, 8, 0, 0);
    final clock = VoiceProgressClock(now: () => now)..start();
    clock.tick(
      real: Duration.zero,
      playing: true,
      state: ProcessingState.ready,
      speed: 1,
    );
    for (var i = 0; i < 5; i++) {
      now = now.add(const Duration(milliseconds: 200));
      clock.tick(
        real: Duration.zero,
        playing: true,
        state: ProcessingState.buffering,
        speed: 1,
      );
    }
    // ثانية كاملة معروضة، والرقم الحقيقي لسه ٢٠٠ مللي (قديم).
    final shown = clock.tick(
      real: const Duration(milliseconds: 200),
      playing: true,
      state: ProcessingState.buffering,
      speed: 1,
    );
    expect(shown.inMilliseconds, closeTo(1000, 1));
  });

  test('الوقوف بيثبّت المؤشر، والسرعة بتتطبّق', () {
    DateTime now = DateTime(2026, 12, 26, 8, 0, 0);
    final clock = VoiceProgressClock(now: () => now)..start();
    clock.tick(
      real: Duration.zero,
      playing: true,
      state: ProcessingState.ready,
      speed: 2,
    );
    for (var i = 0; i < 5; i++) {
      now = now.add(const Duration(milliseconds: 200));
      clock.tick(
        real: Duration.zero,
        playing: true,
        state: ProcessingState.buffering,
        speed: 2,
      );
    }
    expect(clock.shown.inMilliseconds, closeTo(2000, 1),
        reason: 'على ٢x ثانية من الزمن = ثانيتين من الصوت');
    final frozen = clock.shown;
    now = now.add(const Duration(seconds: 3));
    final after = clock.tick(
      real: frozen,
      playing: false,
      state: ProcessingState.ready,
      speed: 2,
    );
    expect(after, frozen, reason: 'واقف = مفيش تقدّم');
  });

  test('قبل ready المؤشر واقف على الأول (لسه بيحمّل)', () {
    DateTime now = DateTime(2026, 12, 26, 8, 0, 0);
    final clock = VoiceProgressClock(now: () => now)..start();
    for (var i = 0; i < 10; i++) {
      now = now.add(const Duration(milliseconds: 200));
      clock.tick(
        real: Duration.zero,
        playing: true,
        state: ProcessingState.loading,
        speed: 1,
      );
    }
    expect(clock.shown, Duration.zero,
        reason: 'مفيش صوت لسه، فالمؤشر ما يسبقوش');
  });

  test('النهاية والبداية من جديد بيرجّعوا المؤشر للصفر', () {
    DateTime now = DateTime(2026, 12, 26, 8, 0, 0);
    final clock = VoiceProgressClock(now: () => now)..start();
    clock.tick(
      real: const Duration(milliseconds: 900),
      playing: true,
      state: ProcessingState.ready,
      speed: 1,
    );
    expect(clock.shown, const Duration(milliseconds: 900));
    clock.reset();
    expect(clock.shown, Duration.zero);
    // بعد reset المشغل لسه بيبعت أحداث قديمة: الشريط ما يمشيش لوحده.
    now = now.add(const Duration(seconds: 2));
    expect(
      clock.tick(
        real: const Duration(milliseconds: 900),
        playing: false,
        state: ProcessingState.completed,
        speed: 1,
      ),
      Duration.zero,
    );
  });
}

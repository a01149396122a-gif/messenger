import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/voice_service.dart';
import 'package:messenger/features/chat/voice_waveform.dart';

/// الموجة: التنقل بالدوس والسحب، وترتيب السرعات اللي الفقاعة بتلف بيه.
void main() {
  const List<int> wave = <int>[20, 40, 60, 80, 50, 30, 70, 90];

  Widget waveWidget({
    required ValueChanged<Duration> onSeek,
    bool scrubbable = true,
    Duration position = Duration.zero,
    double width = 200,
  }) =>
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: width,
              height: 26,
              child: VoiceWaveform(
                path: '',
                stored: wave,
                position: position,
                total: const Duration(seconds: 20),
                onSeek: onSeek,
                width: width,
                height: 26,
                scrubbable: scrubbable,
              ),
            ),
          ),
        ),
      );

  testWidgets('الدوس على الموجة بينقل للموضع اللي تحت الصباع',
      (tester) async {
    final seeks = <Duration>[];
    await tester.pumpWidget(waveWidget(onSeek: seeks.add));
    await tester.pump();

    final rect = tester.getRect(find.byType(VoiceWaveform));
    await tester.tapAt(Offset(rect.left + rect.width * 0.25, rect.center.dy));
    await tester.pump();

    expect(seeks, isNotEmpty);
    expect(seeks.last.inSeconds, 5, reason: '٢٥٪ من ٢٠ ثانية');
  });

  testWidgets('السحب وقت التشغيل بيتنقل ويزيد مع الحركة', (tester) async {
    final seeks = <Duration>[];
    await tester.pumpWidget(waveWidget(onSeek: seeks.add));
    await tester.pump();

    final rect = tester.getRect(find.byType(VoiceWaveform));
    final gesture = await tester.startGesture(
      Offset(rect.left + rect.width * 0.1, rect.center.dy),
    );
    await tester.pump();
    await gesture.moveBy(const Offset(40, 0));
    await tester.pump(const Duration(milliseconds: 200));
    await gesture.moveBy(const Offset(60, 0));
    await tester.pump(const Duration(milliseconds: 200));
    await gesture.up();
    await tester.pump();

    expect(seeks.length, greaterThanOrEqualTo(2),
        reason: 'السحب مش بيبعت تنقّل');
    expect(seeks.last, greaterThan(seeks.first),
        reason: 'التنقّل مش بيزيد مع اتجاه السحب');
    expect(seeks.last.inSeconds, greaterThan(5));
  });

  testWidgets('السحب وقت السكون مابيتنقلش (بيسيب الرد للسحب)', (tester) async {
    final seeks = <Duration>[];
    await tester.pumpWidget(waveWidget(onSeek: seeks.add, scrubbable: false));
    await tester.pump();

    final rect = tester.getRect(find.byType(VoiceWaveform));
    final gesture = await tester.startGesture(
      Offset(rect.left + rect.width * 0.1, rect.center.dy),
    );
    await tester.pump();
    await gesture.moveBy(const Offset(80, 0));
    await tester.pump(const Duration(milliseconds: 200));
    await gesture.up();
    await tester.pump();

    expect(seeks.length, 1,
        reason: 'وقت السكون مفيش تنقّل بالسحب؛ النداء الوحيد هو دوسة البدء '
            '(اللي بتشغّل الرسالة)، وبعدها السحب مابيبعتش حاجة');
  });

  test('ترتيب السرعات اللي الفقاعة بتلف بيه', () {
    expect(VoiceService.speeds, <double>[1.0, 1.5, 2.0]);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/fx/fx_level.dart';

void main() {
  setUp(Fx.reset);

  test('قياس بطيء واحد مابينزّلش المستوى', () async {
    await Fx.applyPerf(frameOverride: 50);
    expect(Fx.level.value, FxLevel.balanced,
        reason: 'إطار واحد بطيء مش دليل — ممكن يكون إشعار أو جدولة نظام');
  });

  test('تلات قياسات ورا بعض بينزّلوا لـoff', () async {
    for (var i = 0; i < 3; i++) {
      await Fx.applyPerf(frameOverride: 50);
    }
    expect(Fx.level.value, FxLevel.off);
  });

  test('قياس سريع في النص بيصفّر العدّاد', () async {
    await Fx.applyPerf(frameOverride: 50);
    await Fx.applyPerf(frameOverride: 50);
    await Fx.applyPerf(frameOverride: 12); // سريع
    await Fx.applyPerf(frameOverride: 50);
    expect(Fx.level.value, FxLevel.balanced,
        reason: 'العدّاد لازم يبدأ من الأول بعد قياس سريع');
  });

  test('الرجوع من off بيرجع لـbalanced مش لـfull', () async {
    for (var i = 0; i < 3; i++) {
      await Fx.applyPerf(frameOverride: 50);
    }
    expect(Fx.level.value, FxLevel.off);
    await Fx.applyPerf(frameOverride: 12);
    expect(Fx.level.value, FxLevel.balanced);
  });

  test('الصمّام بيقفل الحركة فعلًا', () async {
    expect(Fx.enabled, isTrue);
    Fx.set(FxLevel.off);
    expect(Fx.enabled, isFalse);
    expect(Fx.continuous, isFalse);
  });
}

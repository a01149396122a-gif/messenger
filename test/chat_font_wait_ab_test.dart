// قياس قبل/بعد: تكلفة انتظار خط المحادثة في وش فتح الشات.
//
// السيناريو على الجهاز: الخط بيتحمّل وقت التشغيل. قبل الإصلاح التحميل كان
// بيبدأ من شاشة القايمة، فاللي بيفتح محادثة بسرعة كان مسار الفتح بيستناه
// (سقف ١٢٠٠ms) — تكلفة **ثابتة** مش بتتغيّر مع عدد الرسايل. بعد الإصلاح
// التحميل بيبدأ من الإقلاع، فبيبقى جاهز قبل أول فتح.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/chat_font_loader.dart';
import 'package:messenger/data/perf_log.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<int?> _waitMs() => PerfLog.average('chat_font_wait');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    ChatFontLoader.debugReset();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  tearDown(ChatFontLoader.debugReset);

  test('قبل: الفتح بيستنى الخط (٣٠٠ms في التست)', () async {
    // تحميل بطيء، ومن غير kick في الإقلاع: أول حاجة تلمسه هي الفتح.
    ChatFontLoader.debugLoad = () =>
        Future<void>.delayed(const Duration(milliseconds: 300));

    final Stopwatch watch = Stopwatch()..start();
    await ChatFontLoader.readyForChat();
    watch.stop();

    expect(watch.elapsedMilliseconds, greaterThanOrEqualTo(250),
        reason: 'الفتح المفروض يستنى الخط هنا');
    // الكتابة على القرص غير متزامنة.
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(await _waitMs(), isNotNull,
        reason: 'الانتظار لازم يتسجل في اللوج باسم chat_font_wait');
  });

  testWidgets('بعد: الخط بيبدأ من الإقلاع فالفتح ما بيستناش',
      (WidgetTester tester) async {
    ChatFontLoader.debugLoad = () =>
        Future<void>.delayed(const Duration(milliseconds: 300));

    // الإقلاع بيكمّل شغله (٣٥٠ms) والخط بيخلص في نص الطريق.
    // `kickAtBoot` بيستنى أول فريم، فبنرسم فريم زي ما التطبيق بيعمل.
    ChatFontLoader.kickAtBoot();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    final Stopwatch watch = Stopwatch()..start();
    await ChatFontLoader.readyForChat();
    watch.stop();

    expect(watch.elapsedMilliseconds, lessThan(50),
        reason: 'الخط كان جاهز، والفتح لسه بيستنى');
    await tester.pump(const Duration(milliseconds: 60));
    expect(await _waitMs(), isNull,
        reason: 'مفيش انتظار يتسجل — الخط كان جاهز');
  });
}

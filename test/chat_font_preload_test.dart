// خط المحادثة (١٥٩ ك.ب) بيتحمّل وقت التشغيل بـFontLoader، مش عيلة في
// pubspec (عشان ما يدخلش المسار الحرج للإقلاع).
//
// **اللي التستات دي بتثبته**: التوصيل والسلوك — إن التحميل بيبدأ بعد أول
// فريم، مرة واحدة، وإن الفتح ما بيعلّقش لو التحميل فشل. **مش** بتثبت إن
// التحميل بقى أسرع: التحميل الحقيقي (`rootBundle` + `FontLoader`) مش
// بيشتغل في بيئة التست (حارس `runningUnderFlutterTest`)، ودليل التحسين
// على الجهاز هو ماركرات `chat_font_ready` و`chat_font_wait` في PerfLog.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/chat_font_loader.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(ChatFontLoader.debugReset);
  tearDown(ChatFontLoader.debugReset);

  testWidgets('kickAtBoot بيبدأ التحميل بعد أول فريم، ومرة واحدة بس',
      (WidgetTester tester) async {
    int loads = 0;
    ChatFontLoader.debugLoad = () async {
      loads++;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    };

    ChatFontLoader.kickAtBoot();
    // قبل أول فريم: مفيش تحميل لسه — عشان ما نسابقش رسم أول إطار.
    expect(loads, 0, reason: 'التحميل بدأ قبل أول فريم');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(loads, 1);

    // نداءات تانية (القايمة، الفتح) مش بتعمل تحميل جديد.
    ChatFontLoader.kickAtBoot();
    await tester.pump();
    unawaited(ChatFontLoader.ensureLoaded());
    await tester.pump(const Duration(milliseconds: 40));
    expect(loads, 1, reason: 'الخط بيتحمّل مرة واحدة مهما اتنادى');
  });

  test('readyForChat ما بيعلّقش الفتح لو التحميل واقف', () async {
    final Completer<void> stuck = Completer<void>();
    ChatFontLoader.debugLoad = () => stuck.future;

    final Stopwatch watch = Stopwatch()..start();
    await ChatFontLoader.readyForChat(limit: const Duration(milliseconds: 60));
    watch.stop();

    expect(watch.elapsedMilliseconds, lessThan(400),
        reason: 'الفتح استنى الخط من غير سقف');
    expect(ChatFontLoader.isLoaded, isFalse);
  });

  test('بعد فشلين: الفتح ما بيحاولش تاني وما بيستناش', () async {
    int attempts = 0;
    ChatFontLoader.debugLoad = () async {
      attempts++;
      throw StateError('asset تالف');
    };

    // أول محاولتين بيفشلوا (وهما اللي بيحصلوا في الإقلاع/القايمة).
    await ChatFontLoader.ensureLoaded().catchError((Object _) {});
    await Future<void>.delayed(Duration.zero);
    await ChatFontLoader.ensureLoaded().catchError((Object _) {});
    await Future<void>.delayed(Duration.zero);
    await ChatFontLoader.ensureLoaded().catchError((Object _) {});
    await Future<void>.delayed(Duration.zero);

    expect(attempts, ChatFontLoader.maxAttempts,
        reason: 'بيعيد المحاولة أكتر من السقف');
    expect(ChatFontLoader.gaveUp, isTrue);

    // الفتح بعد كده: فوري، مفيش انتظار سقف ١٢٠٠ms.
    final Stopwatch watch = Stopwatch()..start();
    await ChatFontLoader.readyForChat();
    watch.stop();
    expect(watch.elapsedMilliseconds, lessThan(50),
        reason: 'الفتح لسه بيستنى خط فشل تحميله — خنق دايم');
  });

  test('تعليق مرتين: gaveUp بيتفعّل والفتح التالت فوري', () async {
    ChatFontLoader.debugLoadTimeout = const Duration(milliseconds: 60);
    int attempts = 0;
    ChatFontLoader.debugLoad = () {
      attempts++;
      // ما بترجعش أبدًا: تعليق مش فشل صريح.
      return Completer<void>().future;
    };

    await ChatFontLoader.ensureLoaded().catchError((Object _) {});
    await ChatFontLoader.ensureLoaded().catchError((Object _) {});

    expect(attempts, ChatFontLoader.maxAttempts,
        reason: 'التعليق ما اتحسبش محاولة فاشلة');
    expect(ChatFontLoader.gaveUp, isTrue,
        reason: 'بعد تعليقين لازم نبطل نحاول');

    final Stopwatch watch = Stopwatch()..start();
    await ChatFontLoader.readyForChat();
    watch.stop();
    expect(watch.elapsedMilliseconds, lessThan(50),
        reason: 'الفتح لسه بيستنى تحميل معلّق — ١٢٠٠ms في كل فتح للأبد');
  });
}

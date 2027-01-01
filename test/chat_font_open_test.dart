// فتح الشات وخط المحادثة.
//
// بيتشغل بـ: flutter test test/chat_font_open_test.dart
//
// اللي بيتأكد هنا: مسار الفتح بيستنى الخط (نفس الـfuture المشترك، مش تحميل
// تاني)، ومابيستناش للأبد، ومابيفشلش لو التحميل فشل.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/chat_font_loader.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(ChatFontLoader.debugReset);

  test('الخط جاهز: بيرجع فورًا', () async {
    var calls = 0;
    ChatFontLoader.debugLoad = () async => calls++;

    final watch = Stopwatch()..start();
    await ChatFontLoader.readyForChat(limit: const Duration(seconds: 5));
    watch.stop();

    expect(calls, 1);
    expect(watch.elapsed, lessThan(const Duration(milliseconds: 500)));
  });

  test('الخط لسه بيتحمّل: بيستنى نفس الـfuture ومابيحمّلش مرتين', () async {
    final gate = Completer<void>();
    var calls = 0;
    ChatFontLoader.debugLoad = () {
      calls++;
      return gate.future;
    };

    final first = ChatFontLoader.readyForChat(limit: const Duration(seconds: 5));
    final second = ChatFontLoader.readyForChat(limit: const Duration(seconds: 5));
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(calls, 1, reason: 'تحميل واحد مش اتنين');

    gate.complete();
    await first;
    await second;
    expect(calls, 1);
  });

  test('التحميل طال: الفتح بيكمّل بعد السقف بدل ما يعلّق', () async {
    final never = Completer<void>();
    ChatFontLoader.debugLoad = () => never.future;

    final watch = Stopwatch()..start();
    await ChatFontLoader.readyForChat(limit: const Duration(milliseconds: 60));
    watch.stop();

    expect(watch.elapsed, lessThan(const Duration(seconds: 3)),
        reason: 'مش بيستنى التحميل للأبد');
    expect(never.isCompleted, isFalse, reason: 'السقف مش بيلغي التحميل نفسه');
  });

  test('التحميل فشل: مفيش استثناء — الشات بيفتح من غير الخط', () async {
    ChatFontLoader.debugLoad = () async => throw StateError('font missing');

    await expectLater(
      ChatFontLoader.readyForChat(limit: const Duration(seconds: 5)),
      completes,
    );
  });
}

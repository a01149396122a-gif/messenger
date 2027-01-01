import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/main.dart';

void main() {
  group('سقف الإقلاع', () {
    test('إذن إشعارات ما رجعش: الإقلاع بيكمّل بعد السقف', () async {
      // نفس حالة المتصفح: `requestPermission()` بيرجّع وعد ما بيتردّش عليه
      // خالص (تاب في الخلفية، أو إذن مرفوض بصمت). قبل السقف ده الإقلاع كان
      // بيستنى للأبد و`runApp` عمره ما بيتنفذ.
      final never = Completer<void>();
      final watch = Stopwatch()..start();
      final result = await runBootWithDeadline(() async {
        await never.future;
        return true;
      }, limit: const Duration(milliseconds: 50));
      watch.stop();
      expect(result, isNull, reason: 'السقف عدّى');
      expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
      expect(never.isCompleted, isFalse, reason: 'الوعد نفسه ما اتحلّش');
    });

    test('خطوة خلصت قبل السقف: بترجّع نتيجتها', () async {
      expect(
        await runBootWithDeadline(
          () async => true,
          limit: const Duration(seconds: 5),
        ),
        isTrue,
      );
      expect(
        await runBootWithDeadline(
          () async => false,
          limit: const Duration(seconds: 5),
        ),
        isFalse,
      );
    });

    test('خطوة رمت: بترجع null بدل ما تعلّق الإقلاع', () async {
      final result = await runBootWithDeadline<bool>(
        () async => throw StateError('boom'),
        limit: const Duration(seconds: 5),
      );
      expect(result, isNull);
    });

    test('السقف ما بيلغيش الشغل: بيكمّل بعد ما الإقلاع يعدّي', () async {
      var finished = false;
      final slow = Future<void>.delayed(
        const Duration(milliseconds: 80),
        () => finished = true,
      );
      final result = await runBootWithDeadline(() async {
        await slow;
        return true;
      }, limit: const Duration(milliseconds: 20));
      expect(result, isNull);
      expect(finished, isFalse, reason: 'لسه ما خلصش وقت السقف');
      await slow;
      expect(finished, isTrue, reason: 'الشغل كمّل بعد ما الإقلاع عدّى');
    });
  });

  group('شاشة فشل الإقلاع', () {
    testWidgets('فيها زرار «جرّب تاني» وبينادي onRetry', (
      WidgetTester tester,
    ) async {
      var calls = 0;
      await tester.pumpWidget(
        BootFailedApp(
          detail: 'خطأ تجريبي',
          onRetry: () async {
            calls++;
          },
        ),
      );
      expect(find.text('جرّب تاني'), findsOneWidget);
      await tester.tap(find.text('جرّب تاني'));
      await tester.pump();
      expect(calls, 1);
    });

    testWidgets('من غير onRetry مفيش زرار', (WidgetTester tester) async {
      await tester.pumpWidget(const BootFailedApp(detail: 'خطأ تجريبي'));
      expect(find.text('جرّب تاني'), findsNothing);
    });
  });
}

// عطل ٢٥٣: شاشة «بنجهّز التطبيق…» كانت بتفضل ثابتة للأبد لو طلب الإقلاع
// علّق — مفيش مهلة ولا زرار إعادة محاولة، والمستخدم بيتحبس فيها.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:messenger/app.dart' show BootLoadingScreen;
import 'package:messenger/data/boot_reload.dart';
import 'package:messenger/theme/app_theme.dart';

Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    );

void main() {
  test('بره الويب مفيش إعادة تحميل كاملة — قراءة البروفايل كفاية', () async {
    expect(await cleanBootReload(), isFalse);
  });

  testWidgets('مفيش زرار في الحالة الطبيعية — الشكل زي ما هو',
      (tester) async {
    await tester.pumpWidget(_app(BootLoadingScreen(onRetry: () async {})));
    expect(find.text('بنجهّز التطبيق…'), findsOneWidget);
    expect(find.text('جرّب تاني'), findsNothing);

    // ٩ ثواني: لسه طبيعي.
    await tester.pump(const Duration(seconds: 9));
    expect(find.text('جرّب تاني'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('بعد المهلة بيظهر مخرج «جرّب تاني» وبينفّذ إعادة المحاولة',
      (tester) async {
    var retries = 0;
    await tester.pumpWidget(
        _app(BootLoadingScreen(onRetry: () async => retries++)));

    await tester.pump(const Duration(seconds: 11));
    expect(
      find.text('بنجهّز التطبيق… التحميل بياخد وقت أطول من المعتاد.'),
      findsOneWidget,
    );
    expect(find.text('جرّب تاني'), findsNothing);

    await tester.pump(BootLoadingScreen.retryAfter);
    expect(find.text('جرّب تاني'), findsOneWidget);

    await tester.tap(find.text('جرّب تاني'));
    await tester.pump();

    expect(retries, 1);
    // رجعت للحالة الطبيعية: الزرار والنص التحذيري اختفوا.
    expect(find.text('جرّب تاني'), findsNothing);
    expect(find.text('بنجهّز التطبيق…'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 30));
  });
}

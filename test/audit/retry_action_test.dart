// سبب الملف: زرار إعادة المحاولة كان بيوعد بمحاولة ومابيعملهاش ظاهريًا.
// الفحص داس «الخصوصية محمّلتش. جرّب تاني» مرتين وحسبه ميت: مفيش مؤشر،
// مفيش قفل، ومفيش أي علامة إن فيه محاولة شغالة. الزرار كان بينادي فعلًا،
// بس المستخدم مايشوفش حاجة — فيدوس تاني وتالت.
//
// القاعدة اللي الملف ده بيقيسها: أي زرار إعادة محاولة (أ) بينادي فعلًا،
// (ب) بيتقفل وبيبان «بيجرّب…» طول ما النداء شغال، (ج) بيرجع لحالته بعدها.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/widgets/app_empty_state.dart';
import 'package:messenger/theme/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Widget wrap(Widget child) => MaterialApp(
        theme: AppTheme.dark(),
        builder: (BuildContext context, Widget? inner) => Directionality(
          textDirection: TextDirection.rtl,
          child: inner ?? const SizedBox.shrink(),
        ),
        home: Scaffold(body: child),
      );

  testWidgets('زرار إعادة المحاولة بيقفل ويبان «بيجرّب…» لحد ما النداء يخلص',
      (WidgetTester tester) async {
    int calls = 0;
    final Completer<void> pending = Completer<void>();

    await tester.pumpWidget(wrap(AppEmptyState(
      icon: Icons.error_outline_rounded,
      title: 'الخصوصية محمّلتش',
      description: 'حصل خطأ في تحميل الإعدادات',
      actionLabel: 'جرّب تاني',
      isError: true,
      // `async` مش `return`: الـonAction نوعه `VoidCallback`، فالدالة اللي
      // بترجّع Future لازم تكون async (الـreturn type `void` بيقبل
      // `Future<void>`، لكن `return Future` جوه closure متزامن مش مسموح).
      onAction: () async {
        calls++;
        await pending.future;
      },
    )));

    await tester.tap(find.text('جرّب تاني'));
    await tester.pump();

    // (أ) النداء حصل فعلًا.
    expect(calls, 1);
    // (ب) النص اتغيّر والزرار اتقفل.
    expect(find.text('بيجرّب…'), findsOneWidget);
    expect(find.text('جرّب تاني'), findsNothing);
    final FilledButton button =
        tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNull);

    // ضغطة تانية وهي شغال: مفيش نداء زيادة.
    await tester.tap(find.text('بيجرّب…'), warnIfMissed: false);
    await tester.pump();
    expect(calls, 1);

    // (ج) بعد ما يخلص بيرجع لحالته.
    pending.complete();
    await tester.pumpAndSettle();
    expect(find.text('جرّب تاني'), findsOneWidget);
    expect(find.text('بيجرّب…'), findsNothing);
  });

  testWidgets('نداء بيرمي استثناء بيفكّ القفل ويرجّع الزرار شغال',
      (WidgetTester tester) async {
    await tester.pumpWidget(wrap(AppEmptyState(
      icon: Icons.error_outline_rounded,
      title: 'حصل خطأ',
      description: 'حصل خطأ في تحميل الإعدادات',
      actionLabel: 'جرّب تاني',
      isError: true,
      onAction: () async {
        throw StateError('فشل');
      },
    )));

    await tester.tap(find.text('جرّب تاني'));
    await tester.pumpAndSettle();

    // الزرار مايفضلش مقفول للأبد لو النداء رمى.
    expect(find.text('جرّب تاني'), findsOneWidget);
    final FilledButton button =
        tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNotNull);
  });
}

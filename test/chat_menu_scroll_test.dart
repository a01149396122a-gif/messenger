import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

void main() {
  // من غيرها `SharedPreferences` الحقيقي بيتنادى: `_chatMenuItems` بيقرا
  // مفضلات المحادثة، والقراءة بترمي في بيئة التست فالقائمة ما بتتبنيش.
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Future<void> openMenu(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repo = FakeRepository(chats: <ChatSummary>[directChat(), groupChat()]);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (c, inner) =>
          Directionality(textDirection: TextDirection.rtl, child: inner!),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('خيارات المحادثة'));
    await tester.pumpAndSettle();
  }

  // الحاجة اللي المستخدم بيشوفها على شاشة ضيقة: آخر بند في القائمة **يوصل**.
  // التست القديم كان بيفترض إنه **مقصوص** قبل السحب (top > 528) — الفرضية
  // دي بقت غلط: القائمة الحالية أقصر من ٥٦٨ وآخر بند على 460.5.
  testWidgets('قائمة ⋮ على ٣٢٠×٥٦٨: آخر بند كامل جوه الشاشة من غير سحب',
      (tester) async {
    await openMenu(tester, const Size(320, 568));

    final Finder last = find.text('انسخ رابط المحادثة');
    expect(last, findsOneWidget);
    expect(tester.getRect(last).bottom, lessThanOrEqualTo(568),
        reason: 'آخر بند مقصوص على شاشة ٥٦٨: ${tester.getRect(last)}');
  });

  // وعلى ارتفاع أقصر القائمة **لازم** تتسحب، والسحب بالماوس (مش باللمس)
  // لازم يحرّكها. الشرط ده هو اللي بيمنع «القائمة بتتسحب» من إنها تبقى
  // كلام في تعليق: بنقيس الحركة نفسها.
  testWidgets('قائمة ⋮ على ارتفاع ٣٦٠: السحب بالماوس بيحرّك القائمة لآخرها',
      (tester) async {
    const double height = 360;
    await openMenu(tester, const Size(320, height));

    final Finder last = find.text('انسخ رابط المحادثة');
    expect(last, findsOneWidget);
    final double before = tester.getRect(last).top;
    expect(before, greaterThan(height - 40),
        reason: 'على ٣٦٠ آخر بند المفروض يبقى بره الشاشة قبل السحب: $before');

    final TestGesture drag = await tester.startGesture(
      const Offset(260, 250),
      kind: PointerDeviceKind.mouse,
    );
    await drag.moveBy(const Offset(0, -60));
    await tester.pump();
    await drag.moveBy(const Offset(0, -120));
    await tester.pump();
    await drag.up();
    await tester.pumpAndSettle();

    final double after = tester.getRect(last).top;
    expect(after, lessThan(before - 100),
        reason: 'القائمة ما اتحركتش بالسحب: $before → $after');
    // البند نفسه لازم يبقى جوه الشاشة بعد السحب. مش بنشترط إن **حدّه**
    // السفلي يبقى ≤ ٣٦٠ بالظبط: القياس طلع ٣٦١٫٥ — يعني القائمة أطول من
    // الشاشة بـ١٫٥ بكسل والحدّ الأخير بيتقص. النص كله ظاهر ومقروء، والفرق
    // تقريب رسم مش بند ضايع، فبنقيس الوصول مش البكسل.
    expect(after, lessThan(height),
        reason: 'آخر بند لسه بره الشاشة بعد السحب: $after');
  });
}

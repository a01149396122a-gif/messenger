// أزرار الهيدر لازم تتنفّذ من قارئ الشاشة، مش بس تتقرا.
//
// العيب اللي كان: `_HeaderButton` بيلفّ الزرار بـ`Semantics(button: true,
// excludeSemantics: true)` من غير `onTap`. الـ`excludeSemantics` بيشيل
// شجرة الوصول بتاعة الـInkWell، فالعقدة كانت بتوصل للقارئ كـ«button» من
// غير أي أكشن ضغط: بيسمع «بحث في الإعدادات، زرار» وما يقدرش يدوسه.
// الاسم كان صح، والزرار كان ميت.
//
// بيتشغل بـ: flutter test test/header_action_tappable_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/widgets/app_header.dart';
import 'package:messenger/theme/app_theme.dart';

Widget _host(List<AppHeaderAction> actions) => MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: Scaffold(body: AppHeader(title: 'إعدادات', actions: actions)),
    );

void main() {
  testWidgets('الزرار الشغّال عنده أكشن ضغط وبيتنفّذ', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    var taps = 0;
    await tester.pumpWidget(_host(<AppHeaderAction>[
      AppHeaderAction(
        icon: Icons.search_rounded,
        tooltip: 'بحث في الإعدادات',
        onPressed: () => taps++,
      ),
    ]));
    await tester.pumpAndSettle();

    final SemanticsNode node = tester.getSemantics(find.byIcon(Icons.search_rounded));
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue,
        reason: 'العقدة من غير أكشن ضغط = زرار ميت لقارئ الشاشة');

    // نفس اللي بيحصل لما المستخدم يفعّل الزرار من قارئ الشاشة.
    tester.binding.pipelineOwner.semanticsOwner!
        .performAction(node.id, SemanticsAction.tap);
    await tester.pump();
    expect(taps, 1, reason: 'الأكشن موجود بس مش بينفّذ onPressed');

    // واللمس العادي لسه شغّال، ومرة واحدة (مش مرتين).
    await tester.tap(find.byIcon(Icons.search_rounded));
    expect(taps, 2);
    handle.dispose();
  });

  testWidgets('الزرار المعطّل مالهوش أكشن ضغط', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    var taps = 0;
    await tester.pumpWidget(_host(<AppHeaderAction>[
      AppHeaderAction(
        icon: Icons.delete_outline,
        tooltip: 'حذف',
        enabled: false,
        onPressed: () => taps++,
      ),
    ]));
    await tester.pumpAndSettle();

    final SemanticsNode node = tester.getSemantics(find.byIcon(Icons.delete_outline));
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isFalse,
        reason: 'زرار معطّل ما ينفعش يعلن أكشن ضغط');
    expect(node.getSemanticsData().hasFlag(SemanticsFlag.isEnabled), isFalse);

    tester.binding.pipelineOwner.semanticsOwner!
        .performAction(node.id, SemanticsAction.tap);
    await tester.pump();
    expect(taps, 0);
    handle.dispose();
  });
}

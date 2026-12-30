import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_screen.dart';
import 'package:messenger/theme/app_theme.dart';

/// شريط «المايك مقفول» في شاشة المكالمة على ٣٦٠dp في RTL.
///
/// اللي كان بيحصل: الشريط `Row` واحد — النص `Expanded` والإجراء بعرضه
/// الطبيعي. النص بيلفّ سطرين، وزرار «افتح الإعدادات» بيتقصّ عند حرف
/// الشاشة («افتح الإعدادا») والشريط بيرتفع لآخر الشاشة فبيبان بره الكارت.
///
/// التست بيسأل: مفيش overflow، والإجراء والنص جوّه حدود الشريط.
void main() {
  Widget harness(Widget child) => MaterialApp(
        theme: AppTheme.dark(),
        builder: (BuildContext context, Widget? inner) => Directionality(
          textDirection: TextDirection.rtl,
          child: inner ?? const SizedBox.shrink(),
        ),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(width: 360, child: child),
          ),
        ),
      );

  testWidgets('شريط التحذير على ٣٦٠dp: مفيش قص ومفيش overflow',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(harness(
      CallWarningBar(
        message: 'المايك مقفول — المكالمة هتكون سماع بس',
        actionLabel: 'افتح الإعدادات',
        onAction: () {},
      ),
    ));
    await tester.pumpAndSettle();

    expect(
      tester.takeException(),
      isNull,
      reason: 'فيه overflow في الشريط على ٣٦٠dp',
    );

    final Rect bar = tester.getRect(find.byType(CallWarningBar));
    for (final Finder f in <Finder>[
      find.text('المايك مقفول — المكالمة هتكون سماع بس'),
      find.text('افتح الإعدادات'),
    ]) {
      final Rect r = tester.getRect(f);
      expect(
        r.right,
        lessThanOrEqualTo(bar.right + 0.5),
        reason: 'عنصر طالع بره الشريط يمين: ${r.right} > ${bar.right}',
      );
      expect(
        r.left,
        greaterThanOrEqualTo(bar.left - 0.5),
        reason: 'عنصر مقطوع عند حرف الشاشة: ${r.left} < ${bar.left}',
      );
    }
  });

  testWidgets('شريط التحذير من غير إجراء بيفضل سطر واحد منطقي', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(harness(
      const CallWarningBar(message: 'المكالمة ممكن تفشل على شبكات مقفولة'),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

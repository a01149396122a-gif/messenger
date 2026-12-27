// أزرار الهيدر: اسم واحد في شجرة الوصول + تلميح بصري شغال.
//
// الشكل الصح (وموجود فعلًا في `_HeaderButton`): `Semantics(label:)` هو
// الاسم، والـ`Tooltip` بـ`excludeFromSemantics: true` — فالتلميح بيفضل
// بصري ومن غير ما يضيف عقدة/`aria-describedby` تانية على الويب.
//
// بيتشغل بـ: flutter test test/header_action_single_label_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/widgets/app_header.dart';
import 'package:messenger/theme/app_theme.dart';

void main() {
  testWidgets('اسم زرار الهيدر مرة واحدة والتلميح لسه موجود',
      (tester) async {
    final handle = tester.ensureSemantics();
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: Scaffold(
        body: AppHeader(
          title: 'إعدادات',
          actions: <AppHeaderAction>[
            AppHeaderAction(
              icon: Icons.search_rounded,
              tooltip: 'بحث في الإعدادات',
              onPressed: () => taps++,
            ),
          ],
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final SemanticsNode node =
        tester.getSemantics(find.byIcon(Icons.search_rounded));
    // مرة واحدة بالظبط.
    expect(node.label, 'بحث في الإعدادات');
    expect(RegExp('بحث في الإعدادات').allMatches(node.label).length, 1);
    // التلميح مش داخل شجرة الوصول (بس لسه موجود بصريًا).
    expect(node.tooltip, '');

    final Tooltip tip = tester.widget<Tooltip>(find.byType(Tooltip).first);
    expect(tip.message, 'بحث في الإعدادات',
        reason: 'التلميح البصري لازم يفضل');
    expect(tip.excludeFromSemantics, isTrue,
        reason: 'التلميح ما يدخلش شجرة الوصول تاني');

    await tester.tap(find.byIcon(Icons.search_rounded));
    expect(taps, 1);
    handle.dispose();
  });
}

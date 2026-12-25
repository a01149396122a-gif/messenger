import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/design_tokens.dart';
import 'package:messenger/design/widgets/design_library.dart';

import 'design_harness.dart';

void main() {
  testWidgets('بيعرض العنوان والشرح والوقت بأرقام عربية-هندية', (tester) async {
    await pumpDesign(
      tester,
      AppNoticeCard(
        title: 'أحمد',
        body: 'رسالة جديدة',
        time: DateTime(2026, 12, 21, 9, 45),
      ),
    );

    expect(find.text('أحمد'), findsOneWidget);
    expect(find.text('رسالة جديدة'), findsOneWidget);
    expect(find.text('٠٩:٤٥'), findsOneWidget);
  });

  testWidgets('الشريط الجانبي بياخد لون الحالة في الأربعة', (tester) async {
    // نفس اللي الثيم بيسجّله: `build` بيعيد تعريف الأدوار من الباليت
    // (primary بقى accent الباليت #00A884)، فـemeraldLight مش المصدر.
    final AppColors tokens = AppTheme.light().extension<AppColors>()!;
    final Map<AppNoticeTone, Color> expected = <AppNoticeTone, Color>{
      AppNoticeTone.primary: tokens.primary,
      AppNoticeTone.success: tokens.success,
      AppNoticeTone.danger: tokens.danger,
      AppNoticeTone.warning: tokens.warning,
    };

    for (final MapEntry<AppNoticeTone, Color> entry in expected.entries) {
      await pumpDesign(
        tester,
        AppNoticeCard(title: 'تنبيه', tone: entry.key),
      );

      final bool found = tester
          .widgetList<Container>(find.byType(Container))
          .any((Container c) {
        final Decoration? d = c.decoration;
        return d is BoxDecoration && d.color == entry.value;
      });
      expect(found, isTrue, reason: 'مفيش شريط بلون ${entry.key}');
    }
  });

  testWidgets('الضغط بينده onTap والكارت هدفه ≥ 48', (tester) async {
    var tapped = 0;
    await pumpDesign(
      tester,
      AppNoticeCard(title: 'مكالمة فائتة', onTap: () => tapped++),
    );

    final ConstrainedBox box = tester.widget<ConstrainedBox>(
      find
          .descendant(
            of: find.byType(AppNoticeCard),
            matching: find.byType(ConstrainedBox),
          )
          .first,
    );
    expect(box.constraints.minHeight, Sizes.touchTargetMin);

    await tester.tap(find.text('مكالمة فائتة'));
    await tester.pump();
    expect(tapped, 1);
  });

  testWidgets('من غير onTap مفيش حد أدنى للمس ومفيش تفاعل', (tester) async {
    await pumpDesign(tester, const AppNoticeCard(title: 'شريط أوفلاين'));

    final Iterable<InkWell> wells = tester.widgetList<InkWell>(
      find.descendant(
        of: find.byType(AppNoticeCard),
        matching: find.byType(InkWell),
      ),
    );
    expect(wells.isEmpty, isTrue);
  });
}

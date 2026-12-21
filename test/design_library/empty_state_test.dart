import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/theme/design_tokens.dart';
import 'package:messenger/widgets/design/design_library.dart';

import 'design_harness.dart';

void main() {
  testWidgets('أيقونة كبيرة وسطرين وزرار', (tester) async {
    var taps = 0;
    await pumpDesign(
      tester,
      EmptyState(
        icon: Icons.inbox_outlined,
        title: 'مفيش رسايل',
        description: 'لما حد يبعتلك رسالة هتلاقيها هنا.',
        actionLabel: 'ابدأ محادثة',
        onAction: () => taps++,
      ),
    );

    final icon = tester.widget<Icon>(find.byIcon(Icons.inbox_outlined));
    expect(icon.size, Sizes.iconXxl);
    expect(find.text('مفيش رسايل'), findsOneWidget);
    expect(find.text('لما حد يبعتلك رسالة هتلاقيها هنا.'), findsOneWidget);

    await tester.tap(find.text('ابدأ محادثة'));
    expect(taps, 1);
  });

  testWidgets('من غير زرار لو مفيش إجراء', (tester) async {
    await pumpDesign(
      tester,
      const EmptyState(
        icon: Icons.search_off,
        title: 'مفيش نتايج',
        description: 'جرّب كلمة تانية.',
      ),
    );

    expect(find.byType(AppButton), findsNothing);
  });

  testWidgets('نسخة الخطأ بتاخد لون الخطر', (tester) async {
    await pumpDesign(
      tester,
      Builder(
        builder: (context) => EmptyState(
          icon: Icons.error_outline,
          title: 'حصلت مشكلة',
          description: 'جرّب تاني.',
          isError: true,
          actionLabel: 'إعادة المحاولة',
          onAction: () {},
        ),
      ),
    );

    final context = tester.element(find.byType(EmptyState));
    final icon = tester.widget<Icon>(find.byIcon(Icons.error_outline));
    expect(icon.color, context.colors.danger);
  });

  testWidgets('الغامق والتكبير', (tester) async {
    await pumpDesign(
      tester,
      const EmptyState(
        icon: Icons.inbox_outlined,
        title: 'مفيش رسايل',
        description: 'لما حد يبعتلك رسالة هتلاقيها هنا.',
        actionLabel: 'ابدأ محادثة',
      ),
      dark: true,
      textScale: 1.5,
    );
    expect(tester.takeException(), isNull);
  });
}

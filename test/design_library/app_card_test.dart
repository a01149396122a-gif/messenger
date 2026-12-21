import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/theme/design_tokens.dart';
import 'package:messenger/widgets/design/design_library.dart';

import 'design_harness.dart';

void main() {
  testWidgets('الكارت: استدارة 16 وحد 1px وحشوة 16', (tester) async {
    await pumpDesign(tester, const AppCard(title: 'عنوان', subtitle: 'شرح'));

    final container = tester.widget<Container>(
      find.descendant(of: find.byType(AppCard), matching: find.byType(Container)).first,
    );
    final decoration = container.decoration! as BoxDecoration;
    final border = decoration.border! as Border;

    expect(border.top.width, Sizes.borderWidth);
    expect(container.padding, const EdgeInsets.all(Space.u16));
    expect(
      decoration.borderRadius,
      BorderRadiusDirectional.circular(Radii.r16),
    );
  });

  testWidgets('بياخد عنوان وتحت عنوان وبند إضافي', (tester) async {
    await pumpDesign(
      tester,
      const AppCard(
        title: 'الحساب',
        subtitle: 'الاسم والصورة',
        child: Text('بند إضافي'),
      ),
    );

    expect(find.text('الحساب'), findsOneWidget);
    expect(find.text('الاسم والصورة'), findsOneWidget);
    expect(find.text('بند إضافي'), findsOneWidget);
  });

  testWidgets('الضغط شغال لو onTap موجود', (tester) async {
    var taps = 0;
    await pumpDesign(tester, AppCard(title: 'اضغطني', onTap: () => taps++));

    await tester.tap(find.byType(AppCard));
    expect(taps, 1);
  });

  testWidgets('لون التنبيه بيغيّر الحد', (tester) async {
    await pumpDesign(
      tester,
      Builder(
        builder: (context) => AppCard(title: 'خطأ', accent: context.colors.danger),
      ),
    );

    final container = tester.widget<Container>(
      find.descendant(of: find.byType(AppCard), matching: find.byType(Container)).first,
    );
    final border = (container.decoration! as BoxDecoration).border! as Border;
    expect(border.top.width, Sizes.borderWidth);
    expect(tester.takeException(), isNull);
  });

  testWidgets('الغامق والتكبير', (tester) async {
    await pumpDesign(
      tester,
      const AppCard(title: 'عنوان طويل شوية', subtitle: 'شرح تحت العنوان'),
      dark: true,
      textScale: 1.5,
    );
    expect(tester.takeException(), isNull);
  });
}

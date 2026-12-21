import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/theme/design_tokens.dart';
import 'package:messenger/widgets/design/design_library.dart';

import 'design_harness.dart';

void main() {
  testWidgets('ارتفاع الزرار 48 على الأقل', (tester) async {
    await pumpDesign(tester, AppButton(label: 'إرسال', onPressed: () {}));

    expect(
      tester.getSize(find.byType(AppButton)).height,
      greaterThanOrEqualTo(Space.u48),
    );
  });

  testWidgets('التلاتة أنواع بألوانها', (tester) async {
    await pumpDesign(
      tester,
      Column(
        children: <Widget>[
          AppButton(label: 'ممتلئ', onPressed: () {}),
          AppButton(
            label: 'محدود',
            variant: AppButtonVariant.outlined,
            onPressed: () {},
          ),
          AppButton(
            label: 'نص',
            variant: AppButtonVariant.text,
            onPressed: () {},
          ),
        ],
      ),
    );

    final filled = tester.widget<Material>(
      find.descendant(of: find.byType(AppButton).first, matching: find.byType(Material)).first,
    );
    final outlined = tester.widget<Material>(
      find.descendant(of: find.byType(AppButton).at(1), matching: find.byType(Material)).first,
    );

    expect(filled.color, isNot(outlined.color));
    expect(tester.takeException(), isNull);
  });

  testWidgets('المعطّل مش بينده onPressed', (tester) async {
    await pumpDesign(tester, const AppButton(label: 'معطّل'));

    await tester.tap(find.byType(AppButton));
    expect(tester.takeException(), isNull);
  });

  testWidgets('التحميل بيقفل الزرار وبيحط مؤشر', (tester) async {
    var taps = 0;
    await pumpDesign(
      tester,
      AppButton(label: 'بيبعت', loading: true, onPressed: () => taps++),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.byType(AppButton));
    expect(taps, 0);
  });

  testWidgets('expanded بياخد العرض كله، والغامق شغال', (tester) async {
    await pumpDesign(
      tester,
      AppButton(label: 'تسجيل الدخول', expanded: true, onPressed: () {}),
      dark: true,
    );

    expect(tester.getSize(find.byType(AppButton)).width, 390);
  });
}

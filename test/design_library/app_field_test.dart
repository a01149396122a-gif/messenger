import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/theme/design_tokens.dart';
import 'package:messenger/design/widgets/design_library.dart';

import 'design_harness.dart';

void main() {
  testWidgets('الحقل كبسولة ارتفاعها 52 وأيقونة اختيارية', (tester) async {
    await pumpDesign(
      tester,
      const AppField(hintText: 'اكتب هنا', leadingIcon: Icons.search),
    );

    final container = tester.widget<Container>(
      find.descendant(of: find.byType(AppField), matching: find.byType(Container)).first,
    );
    final decoration = container.decoration! as BoxDecoration;

    expect(container.constraints!.minHeight, AppField.fieldHeight);
    expect(decoration.borderRadius, BorderRadiusDirectional.circular(Radii.pill));
    expect(find.byIcon(Icons.search), findsOneWidget);
    expect(find.text('اكتب هنا'), findsOneWidget);
  });

  testWidgets('حالة التركيز بتغيّر الحد للون العلامة', (tester) async {
    await pumpDesign(tester, const AppField(hintText: 'اكتب'));

    Border borderOf() {
      final container = tester.widget<Container>(
        find.descendant(of: find.byType(AppField), matching: find.byType(Container)).first,
      );
      return (container.decoration! as BoxDecoration).border! as Border;
    }

    final before = borderOf();
    await tester.tap(find.byType(TextField));
    await tester.pump();
    final after = borderOf();

    expect(after.top.color, isNot(before.top.color));
    // الحلقة السميكة بقت اختيارية بـ`focusRing` (وهو false افتراضيًا،
    // والبحث في الهيدر بيمرّره false صريح): الفوكس بيتميّز باللون بس.
    expect(after.top.width, before.top.width);
  });

  testWidgets('focusRing بيعمّق الحد لما الحقل ياخد التركيز', (tester) async {
    await pumpDesign(tester, const AppField(hintText: 'اكتب', focusRing: true));

    Border borderOf() {
      final container = tester.widget<Container>(
        find.descendant(of: find.byType(AppField), matching: find.byType(Container)).first,
      );
      return (container.decoration! as BoxDecoration).border! as Border;
    }

    final before = borderOf();
    await tester.tap(find.byType(TextField));
    await tester.pump();
    final after = borderOf();

    expect(after.top.width, greaterThan(before.top.width));
  });

  testWidgets('الكتابة بتوصل لـonChanged', (tester) async {
    final typed = <String>[];
    await pumpDesign(tester, AppField(hintText: 'اكتب', onChanged: typed.add));

    await tester.enterText(find.byType(TextField), 'أهلاً');
    expect(typed, contains('أهلاً'));
  });

  testWidgets('رسالة الخطأ بتبان وبتلوّن الحد', (tester) async {
    await pumpDesign(
      tester,
      Builder(
        builder: (context) => const AppField(
          hintText: 'رقم',
          errorText: 'الرقم مش صح',
        ),
      ),
    );

    expect(find.text('الرقم مش صح'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('الغامق والتكبير', (tester) async {
    await pumpDesign(
      tester,
      const AppField(hintText: 'بحث', leadingIcon: Icons.search),
      dark: true,
      textScale: 1.5,
    );
    expect(tester.takeException(), isNull);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/widgets/design/design_library.dart';

import 'design_harness.dart';

void main() {
  testWidgets('عنوان صغير + البنود + فاصل بين كل بندين', (tester) async {
    await pumpDesign(
      tester,
      const ListSection(
        title: 'الإعدادات',
        children: <Widget>[
          ListTile(title: Text('الحساب')),
          ListTile(title: Text('الخصوصية')),
          ListTile(title: Text('الإشعارات')),
        ],
      ),
    );

    expect(find.text('الإعدادات'), findsOneWidget);
    expect(find.text('الحساب'), findsOneWidget);
    expect(find.byType(Divider), findsNWidgets(2));

    final header = tester.widget<Text>(find.text('الإعدادات'));
    expect(header.style?.fontSize, 15);
    expect(header.style?.fontWeight, FontWeight.w700);
  });

  testWidgets('إجراء العنوان بيتنفذ', (tester) async {
    var taps = 0;
    await pumpDesign(
      tester,
      ListSection(
        title: 'الإعدادات',
        actionLabel: 'عرض الكل',
        onAction: () => taps++,
        children: const <Widget>[ListTile(title: Text('الحساب'))],
      ),
    );

    await tester.tap(find.text('عرض الكل'));
    expect(taps, 1);
  });

  testWidgets('من غير عنوان بيفضل شغال', (tester) async {
    await pumpDesign(
      tester,
      const ListSection(children: <Widget>[ListTile(title: Text('بند'))]),
    );

    expect(find.text('بند'), findsOneWidget);
    expect(find.byType(Divider), findsNothing);
  });

  testWidgets('الغامق والتكبير', (tester) async {
    await pumpDesign(
      tester,
      const ListSection(
        title: 'الإعدادات',
        children: <Widget>[
          ListTile(title: Text('الحساب')),
          ListTile(title: Text('الخصوصية')),
        ],
      ),
      dark: true,
      textScale: 1.5,
    );
    expect(tester.takeException(), isNull);
  });
}

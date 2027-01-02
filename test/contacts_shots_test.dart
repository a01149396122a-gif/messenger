@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/contacts/contacts_screen.dart';
import 'package:messenger/features/contacts/contacts_store.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// لقطات دفتر الجهات: القايمة والبحث.
Future<void> _shoot(WidgetTester tester, Widget child, String name) async {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? c) => Directionality(
      textDirection: TextDirection.rtl,
      child: c ?? const SizedBox.shrink(),
    ),
    home: child,
  ));
  await tester.pumpAndSettle();
  await expectLater(
      find.byType(MaterialApp), matchesGoldenFile('shots/$name.png'));
}

void main() {
  testWidgets('دفتر الجهات', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final store = ContactsStore();
    for (final c in <AppContact>[
      const AppContact(id: '1', name: 'سارة', phone: '+201000000001'),
      const AppContact(id: '2', name: 'خالد', phone: '+201000000002'),
      const AppContact(id: '3', name: 'منى', phone: '+201000000003'),
      const AppContact(id: '4', name: 'طارق', phone: '+201000000004'),
    ]) {
      await store.add(c);
    }
    await _shoot(tester, ContactsScreen(store: store), 'wa_contacts_412');
  });

  testWidgets('دفتر فاضي', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await _shoot(
        tester, ContactsScreen(store: ContactsStore()), 'wa_contacts_empty_412');
  });
}

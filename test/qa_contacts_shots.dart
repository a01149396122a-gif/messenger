import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/features/contacts/contacts_screen.dart';
import 'package:messenger/features/contacts/contacts_store.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

const AppUser _me = AppUser(
    id: 'me', username: 'abdullah', displayName: 'عبدالله', onboarded: true);

Future<void> _pump(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    ContactsStore.storageKey: jsonEncode(<Map<String, Object?>>[
      <String, Object?>{'id': 'c1', 'name': 'سارة', 'phone': '+201001234567'},
      <String, Object?>{'id': 'c2', 'name': 'منى', 'phone': '+201007654321'},
      <String, Object?>{'id': 'c3', 'name': 'خالد', 'phone': '+201009876543'},
    ]),
  });
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTextStyle.merge(
        style: const TextStyle(fontFamily: 'Cairo'),
        child: child ?? const SizedBox.shrink(),
      ),
    ),
    home: const ContactsScreen(me: _me),
  ));
  await tester.pumpAndSettle();
}

Future<void> _shot(WidgetTester tester, String name) => expectLater(
    find.byType(MaterialApp), matchesGoldenFile('shots/qa/$name.png'));

void main() {
  testWidgets('shot: دفتر الجهات', (WidgetTester tester) async {
    await _pump(tester);
    await _shot(tester, 'contacts_list');
  });

  testWidgets('shot: شيت جهة الاتصال', (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.text('سارة'));
    await tester.pumpAndSettle();
    await _shot(tester, 'contacts_sheet');
  });
}

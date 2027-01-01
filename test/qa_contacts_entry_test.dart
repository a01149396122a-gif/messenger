import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/features/contacts/contacts_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'fake_status_repository.dart';

/// دفتر الجهات لازم يكون له طريق من «محادثة جديدة»، مش من لوحة الأرقام بس.
const AppUser _me = AppUser(
    id: 'me', username: 'abdullah', displayName: 'عبدالله', onboarded: true);

Future<void> _pumpList(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: ChatListScreen(
      repository: FakeRepository(me: _me, chats: const <ChatSummary>[]),
      auth: AuthService(),
      me: _me,
      statusRepository: FakeStatusRepository(),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('E2 «جهات الاتصال» في شيت «محادثة جديدة»', (WidgetTester tester) async {
    // **المدخل اتغيّر عن قصد:** «جهات الاتصال» اتشالت من قائمة ⋮ لأنها مش
    // في واتساب (شوف التعليق في chat_list_screen.dart:2737)، وبقت صف في
    // شيت «محادثة جديدة». التست كان لسه بيدوّر عليها في ⋮.
    await _pumpList(tester);
    await tester.tap(find.byTooltip('محادثة جديدة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('جهات الاتصال'));
    await tester.pumpAndSettle();
    expect(find.byType(ContactsScreen), findsOneWidget,
        reason: 'البند بيفتح الشاشة فعلًا مش بيعلق');
  });

  testWidgets('E1 «جهات الاتصال» في شيت محادثة جديدة', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatListScreen(
        repository: FakeRepository(me: _me, chats: const <ChatSummary>[]),
        auth: AuthService(),
        me: _me,
        statusRepository: FakeStatusRepository(),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('new_chat_fab')));
    await tester.pumpAndSettle();
    expect(find.text('جهات الاتصال'), findsOneWidget);
    await tester.tap(find.text('جهات الاتصال'));
    await tester.pumpAndSettle();
    expect(find.byType(ContactsScreen), findsOneWidget);
  });
}

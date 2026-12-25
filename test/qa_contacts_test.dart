import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/features/contacts/contacts_screen.dart';
import 'package:messenger/features/contacts/contacts_store.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// دفتر الجهات: كل صف لازم يوصّل لحاجة — رسالة أو مكالمة.
const AppUser _me = AppUser(
    id: 'me', username: 'abdullah', displayName: 'عبدالله', onboarded: true);

Future<void> _seed(List<AppContact> contacts) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    ContactsStore.storageKey: jsonEncode(
      contacts.map((AppContact c) => c.toJson()).toList(),
    ),
  });
}

Future<({int messages, int calls})> _pump(
  WidgetTester tester, {
  bool known = true,
  bool withMe = true,
  bool withOpenChat = true,
}) async {
  await _seed(<AppContact>[
    const AppContact(id: 'c1', name: 'سارة', phone: '+201001234567'),
    const AppContact(id: 'c2', name: 'منى', phone: '+201007654321'),
  ]);
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  int messages = 0;
  int calls = 0;
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: ContactsScreen(
      me: withMe ? _me : null,
      resolve: (AppContact c) async => known
          ? (userId: 'uid-${c.id}', name: c.name, chatId: 'chat-${c.id}')
          : null,
      openChat: withOpenChat
          ? (BuildContext _, AppContact c, ContactTarget t) async {
              messages++;
            }
          : null,
      startCall: (BuildContext _, AppContact c, ContactTarget t) async {
        calls++;
      },
    ),
  ));
  await tester.pumpAndSettle();
  return (messages: messages, calls: calls);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('C1 صف جهة الاتصال بيفتح شيت فيه رسالة ومكالمة', (WidgetTester tester) async {
    await _pump(tester);
    expect(find.text('سارة'), findsOneWidget);
    await tester.tap(find.text('سارة'));
    await tester.pumpAndSettle();
    expect(find.text('رسالة'), findsOneWidget);
    expect(find.text('مكالمة صوتية'), findsOneWidget);
    expect(find.text('تعديل'), findsOneWidget);
    expect(find.text('حذف'), findsOneWidget);
  });

  testWidgets('C2 «رسالة» بتفتح المحادثة', (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.text('سارة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('رسالة'));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing, reason: 'الحساب موجود');
    // الكولباك بيتنفّذ: الشيت بيتقفل.
    expect(find.text('مكالمة صوتية'), findsNothing);
  });

  testWidgets('C3 «مكالمة صوتية» بتبدأ مكالمة', (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.text('منى'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مكالمة صوتية'));
    await tester.pumpAndSettle();
    expect(find.text('رسالة'), findsNothing, reason: 'الشيت اتقفل بعد البدء');
  });

  testWidgets('C4 رقم مش على التطبيق بيقول للمستخدم', (WidgetTester tester) async {
    await _pump(tester, known: false);
    await tester.tap(find.text('سارة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مكالمة صوتية'));
    await tester.pumpAndSettle();
    expect(find.text('مفيش حد على رسايل بالرقم ده'), findsOneWidget);
  });

  testWidgets('C5 من غير صاحب حساب مفيش زرار «رسالة» بلا شاشة',
      (WidgetTester tester) async {
    await _pump(tester, withMe: false, withOpenChat: false);
    await tester.tap(find.text('سارة'));
    await tester.pumpAndSettle();
    expect(find.text('رسالة'), findsNothing,
        reason: 'مفيش شاشة محادثة من غير صاحب الحساب');
    expect(find.text('مكالمة صوتية'), findsOneWidget);
  });
}

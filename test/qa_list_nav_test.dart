import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/calls/call_history_screen.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/design/widgets/app_header.dart';
import 'package:messenger/features/status/status_page.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'fake_status_repository.dart';

/// شريط التنقل السفلي + تبويب التحديثات + شارة غير المقروء جنب الأفاتار.
const AppUser _me = AppUser(
    id: 'me', username: 'abdullah', displayName: 'عبدالله', onboarded: true);

ChatSummary _direct({
  required String id,
  required String uid,
  required String name,
  required String preview,
  int unread = 0,
}) =>
    ChatSummary(
      id: id,
      type: ChatType.direct,
      title: '',
      myRole: ChatRole.owner,
      seq: 10,
      members: <ChatMemberInfo>[
        const ChatMemberInfo(
            userId: 'me',
            role: ChatRole.owner,
            username: 'abdullah',
            displayName: 'عبدالله'),
        ChatMemberInfo(
            userId: uid,
            role: ChatRole.member,
            username: name,
            displayName: name),
      ],
      lastMessageText: preview,
      lastMessageAt: DateTime(2026, 12, 24, 2, 0),
      lastSenderId: uid,
      unreadCount: unread,
    );

Future<void> _pump(WidgetTester tester, {double width = 412, int unread = 2}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = Size(width, 915);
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
    home: ChatListScreen(
      repository: FakeRepository(me: _me, chats: <ChatSummary>[
        _direct(
            id: 'c1',
            uid: 'sara',
            name: 'سارة',
            preview: 'تمام',
            unread: unread),
        _direct(id: 'c2', uid: 'mona', name: 'منى', preview: 'ابعتلي الملف'),
      ]),
      auth: AuthService(),
      me: _me,
      statusRepository: FakeStatusRepository(),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('N1 شريط سفلي بتلات تبويبات ومفيش مجتمعات',
      (WidgetTester tester) async {
    await _pump(tester);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('الدردشات'), findsOneWidget);
    expect(find.text('التحديثات'), findsOneWidget);
    expect(find.text('المكالمات'), findsOneWidget);
    expect(find.text('المجتمعات'), findsNothing);
  });

  testWidgets('N2 العنوان بيتغيّر مع التبويب', (WidgetTester tester) async {
    await _pump(tester);
    expect(find.text('التحديثات'), findsOneWidget);
    await tester.tap(find.text('التحديثات'));
    await tester.pumpAndSettle();
    expect(find.byType(StatusPage), findsOneWidget);
    await tester.tap(find.text('المكالمات'));
    await tester.pumpAndSettle();
    expect(find.byType(CallHistoryScreen), findsOneWidget);
  });

  testWidgets('N3 أيقونة المكالمات اتشالت من الهيدر', (WidgetTester tester) async {
    await _pump(tester);
    // التبويب السفلي بيعمل tooltip بنفس الاسم، فبندوّر جوه الهيدر بس.
    expect(
      find.descendant(
          of: find.byType(AppHeader), matching: find.byTooltip('المكالمات')),
      findsNothing,
      reason: 'طريق واحد للمكالمات بس (التبويب)',
    );
  });

  testWidgets('N4 الشريط الأفقي للحالات اتشال من القايمة',
      (WidgetTester tester) async {
    await _pump(tester);
    expect(find.text('شريط الحالات'), findsNothing);
    expect(find.text('إضافة حالة'), findsNothing);
  });

  testWidgets('N5 شارة غير المقروء تحت الوقت على شمال الصف',
      (WidgetTester tester) async {
    await _pump(tester);
    // سكرين شوت المستخدم (٣٤١٥٣٧): الشارة دايرة خضرا بالأرقام تحت الوقت
    // على شمال الصف — مش جنب الأفاتار. قبل كده التست ده كان بيتأكد من
    // العكس.
    final Rect badge = tester.getRect(find.text('٢'));
    expect(badge.center.dx, lessThan(412 / 2),
        reason: 'في RTL الشمال هو نهاية الصف، تحت الوقت');
  });

  testWidgets('N6 أكتر من ٩٩ بتظهر ٩٩+', (WidgetTester tester) async {
    await _pump(tester, unread: 150);
    expect(find.text('٩٩+'), findsOneWidget);
  });

  testWidgets('N7 الشريط مش بيغطي آخر صف', (WidgetTester tester) async {
    await _pump(tester);
    final Rect nav = tester.getRect(find.byType(NavigationBar));
    final Rect lastRow = tester.getRect(find.text('ابعتلي الملف'));
    expect(lastRow.bottom, lessThanOrEqualTo(nav.top),
        reason: 'آخر صف لازم يبقى فوق الشريط');
  });

  testWidgets('N8 على ٣٦٠ مفيش overflow', (WidgetTester tester) async {
    await _pump(tester, width: 360);
    expect(tester.takeException(), isNull);
    expect(find.byType(NavigationBar), findsOneWidget);
  });
}

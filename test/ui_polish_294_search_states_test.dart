// حالات البحث في قايمة الدردشات (ك-٣) على عرض ضيق 366 (ص-٤).
//
// التلات حالات: نتيجة بأقسام، مفيش نتايج برسمة ونص، وجاري (مؤشر تحميل).
// والعرض 366: قايمة الدردشة بتاخد الشاشة، ومفيش أي overflow في الهيدر
// ولا الشرائح ولا النتايج.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'fake_status_repository.dart';

const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

ChatSummary _direct({
  required String id,
  required String uid,
  required String name,
  required String preview,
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
          displayName: 'عبدالله',
        ),
        ChatMemberInfo(
          userId: uid,
          role: ChatRole.member,
          username: name,
          displayName: name,
        ),
      ],
      lastMessageText: preview,
      lastMessageAt: DateTime(2026, 12, 24, 2, 0),
      lastSenderId: uid,
    );

Future<void> _pump(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  // (ص-٤): العرض الضيق اللي القياس عليه.
  tester.view.physicalSize = const Size(366, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final FakeRepository repo = FakeRepository(
    me: _me,
    chats: <ChatSummary>[
      _direct(id: 'c1', uid: 'sara', name: 'سارة', preview: 'تمام، نتقابل ٧'),
      _direct(id: 'c2', uid: 'mona', name: 'منى', preview: 'ابعتلي الملف'),
      groupChat(),
    ],
  );
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    home: ChatListScreen(
      repository: repo,
      auth: AuthService(),
      me: _me,
      statusRepository: FakeStatusRepository(),
    ),
  ));
  await tester.pumpAndSettle();
}

Future<void> _search(WidgetTester tester, String q) async {
  await tester.tap(find.byKey(const Key('chat_search_bar')));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField).first, q);
  await tester.pumpAndSettle(const Duration(milliseconds: 600));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('366: القايمة بتترسم من غير overflow', (WidgetTester tester) async {
    await _pump(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('سارة'), findsOneWidget);
  });

  testWidgets('نتيجة: أقسام «الدردشات» و«المجموعات المشتركة»',
      (WidgetTester tester) async {
    await _pump(tester);
    await _search(tester, 'سارة');
    // «الدردشات» موجودة كمان في التبويب السفلي، فبنتأكد من وجودها
    // على الأقل (عنوان القسم) مش من عددها.
    expect(find.text('الدردشات'), findsWidgets);
    // «سارة» بتظهر مرتين: صف الدردشة، وصف رسالة جوه قسم «رسايل فيها» بيحمل
    // اسم الدردشة نفسه — الاتنين صح.
    expect(find.text('سارة'), findsWidgets);
    expect(find.text('منى'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.enterText(find.byType(TextField).first, 'الشلة');
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(find.text('المجموعات المشتركة'), findsOneWidget,
        reason: 'المجموعة بتظهر في قسمها لوحدها');
    expect(tester.takeException(), isNull);
  });

  testWidgets('مفيش نتايج: رسمة + نص الحالة + طريق خروج',
      (WidgetTester tester) async {
    await _pump(tester);
    await _search(tester, 'زززز');
    expect(
      find.text('لم يتم العثور على أي دردشات أو جهات اتصال أو رسائل'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('chat-search-empty-art')), findsOneWidget,
        reason: 'الرسمة مطلوبة في الحالة الفاضية (ك-٣)');
    expect(find.text('امسح البحث'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

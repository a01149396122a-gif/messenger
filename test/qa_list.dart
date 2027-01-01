import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/features/profile/profile_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'fake_status_repository.dart';

/// فحص سلوكي لقائمة الشات والبحث والحالة والبروفايل: كل تست بيدوس فعلًا
/// ويتأكد إن اللي حصل هو اللي واتساب بيعمله.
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
  int unread = 0,
  int minutes = 5,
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
      lastMessageAt:
          DateTime(2026, 12, 24, 2, 0).subtract(Duration(minutes: minutes)),
      lastSenderId: uid,
      unreadCount: unread,
    );

FakeRepository _repo() => FakeRepository(
      me: _me,
      chats: <ChatSummary>[
        _direct(
          id: 'c1',
          uid: 'sara',
          name: 'سارة',
          preview: 'تمام، نتقابل الساعة ٧',
          unread: 2,
        ),
        _direct(id: 'c2', uid: 'mona', name: 'منى', preview: 'ابعتلي الملف'),
        _direct(id: 'c3', uid: 'khaled', name: 'خالد', preview: 'أبشر'),
      ],
    );

Future<void> _pump(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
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
    home: ChatListScreen(
      repository: _repo(),
      auth: AuthService(),
      me: _me,
      statusRepository: FakeStatusRepository(),
    ),
  ));
  await tester.pumpAndSettle();
}

Future<void> _search(WidgetTester tester, String q) async {
  await tester.tap(find.byTooltip('دوّر'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), q);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('L1 القايمة بتعرض الاسم والمعاينة', (WidgetTester tester) async {
    await _pump(tester);
    expect(find.text('سارة'), findsOneWidget);
    expect(find.text('منى'), findsOneWidget);
    expect(find.text('خالد'), findsOneWidget);
    expect(find.text('ابعتلي الملف'), findsOneWidget);
  });

  testWidgets('L2 الضغط على صف بيفتح المحادثة', (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.text('منى'));
    await tester.pumpAndSettle();
    expect(find.byType(ChatScreen), findsOneWidget);
  });

  testWidgets('L3 الضغط المطول بيفتح قايمة الإجراءات',
      (WidgetTester tester) async {
    await _pump(tester);
    await tester.longPress(find.text('خالد'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('أرشفة').evaluate().isNotEmpty ||
          find.textContaining('كتم').evaluate().isNotEmpty ||
          find.textContaining('حذف').evaluate().isNotEmpty,
      isTrue,
      reason: 'واتساب بيفتح قايمة إجراءات على الضغط المطول',
    );
  });

  testWidgets('L4 البحث بالاسم بيفلتر', (WidgetTester tester) async {
    await _pump(tester);
    await _search(tester, 'منى');
    expect(find.text('خالد'), findsNothing);
    expect(find.text('سارة'), findsNothing);
  });

  testWidgets('L5 البحث بمحتوى الرسالة بيلاقي المحادثة',
      (WidgetTester tester) async {
    await _pump(tester);
    await _search(tester, 'نتقابل');
    expect(find.text('سارة'), findsOneWidget);
    expect(find.text('خالد'), findsNothing);
  });

  testWidgets('L6 البحث بيتجاهل ة/ه في العربي', (WidgetTester tester) async {
    await _pump(tester);
    await _search(tester, 'ساره');
    expect(find.text('سارة'), findsOneWidget,
        reason: 'ة و ه نفس الحرف في البحث');
  });

  testWidgets('L7 البحث من غير نتايج بيعرض رسالة', (WidgetTester tester) async {
    await _pump(tester);
    await _search(tester, 'ززززز');
    expect(find.textContaining('مفيش').evaluate().isNotEmpty, isTrue);
  });

  testWidgets('L8 عداد غير المقروء ظاهر', (WidgetTester tester) async {
    await _pump(tester);
    // العدّاد بيتكتب بأرقام عربية زي باقي الشاشة.
    expect(find.text('٢'), findsOneWidget, reason: 'شارة ٢ على سارة');
  });

  testWidgets('L9 البروفايل بيفتح من أيقونة الهيدر', (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.byTooltip('بروفايلك'));
    await tester.pumpAndSettle();
    expect(find.byType(ProfileScreen), findsOneWidget);
    expect(find.text('عبدالله'), findsWidgets);
  });

  testWidgets('L10 الحالات ظاهرة كشريط فوق القايمة', (WidgetTester tester) async {
    await _pump(tester);
    expect(find.text('شريط الحالات'), findsOneWidget,
        reason: 'عندنا شريط حالات فوق القايمة');
    expect(find.text('إضافة حالة'), findsOneWidget);
  });

  testWidgets('L11 زر إنشاء محادثة بيفتح اختيار جهة اتصال',
      (WidgetTester tester) async {
    await _pump(tester);
    // الزرار شكله مخصص ومش FloatingActionButton — بنوصله بالـtooltip.
    final Finder compose = find.byTooltip('محادثة جديدة');
    expect(compose, findsOneWidget);
    await tester.tap(compose);
    await tester.pumpAndSettle();
    // واتساب بيفتح شيت بدء محادثة جديدة.
    expect(find.text('محادثة جديدة'), findsWidgets);
  });
}

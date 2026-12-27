// التحديد المتعدد في قائمة المحادثات: ضغطة مطولة بتبدأ تحديد، وشريط علوي
// فيه العدد والإجراءات الجماعية (قراءة/أرشفة/كتم/حذف).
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
    id: 'me', username: 'abdullah', displayName: 'عبدالله', onboarded: true);

ChatSummary _direct(String id, String uid, String name, {int unread = 0}) =>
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
      lastMessageText: 'تمام',
      lastMessageAt: DateTime(2026, 12, 24, 2, 0),
      lastSenderId: uid,
      unreadCount: unread,
    );

Future<FakeRepository> _pump(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final repo = FakeRepository(me: _me, chats: <ChatSummary>[
    _direct('c1', 'sara', 'سارة', unread: 2),
    _direct('c2', 'mona', 'منى', unread: 1),
    _direct('c3', 'khaled', 'خالد'),
  ]);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: ChatListScreen(
      repository: repo,
      auth: AuthService(),
      me: _me,
      statusRepository: FakeStatusRepository(),
    ),
  ));
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('M1 الضغطة المطولة بتبدأ تحديد', (WidgetTester tester) async {
    await _pump(tester);
    await tester.longPress(find.text('سارة'));
    await tester.pumpAndSettle();
    expect(find.text('١ محددة'), findsOneWidget);
    expect(find.byTooltip('إلغاء التحديد'), findsOneWidget);
    expect(find.byTooltip('أرشفة'), findsOneWidget);
    expect(find.byTooltip('حذف'), findsOneWidget);
  });

  testWidgets('M2 دوسة تانية بتضيف للتحديد', (WidgetTester tester) async {
    await _pump(tester);
    await tester.longPress(find.text('سارة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('منى'));
    await tester.pumpAndSettle();
    expect(find.text('٢ محددة'), findsOneWidget);
    expect(find.text('رسايل'), findsNothing, reason: 'الهيدر بقى شريط تحديد');
  });

  testWidgets('M3 تحديد كمقروء على أكتر من محادثة',
      (WidgetTester tester) async {
    final repo = await _pump(tester);
    await tester.longPress(find.text('سارة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('منى'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('تحديد كمقروء'));
    await tester.pumpAndSettle();
    final reads =
        repo.calls.where((String c) => c.startsWith('markRead')).length;
    expect(reads, greaterThanOrEqualTo(2), reason: 'الاتنين اتعلّموا مقروء');
    expect(find.text('٢ محددة'), findsNothing, reason: 'التحديد اتلغى');
  });

  testWidgets('M4 أرشفة جماعية بتشيل الصفوف', (WidgetTester tester) async {
    final repo = await _pump(tester);
    await tester.longPress(find.text('سارة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('منى'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('أرشفة'));
    await tester.pumpAndSettle();
    expect(repo.calls.where((String c) => c.contains('Archive')).length,
        greaterThanOrEqualTo(2));
    expect(find.text('سارة'), findsNothing);
    expect(find.text('منى'), findsNothing);
    expect(find.text('خالد'), findsOneWidget, reason: 'اللي مش محدد فضل');
  });

  testWidgets('M5 كتم جماعي بينادي الريبو', (WidgetTester tester) async {
    final repo = await _pump(tester);
    await tester.longPress(find.text('خالد'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('كتم'));
    await tester.pumpAndSettle();
    expect(repo.calls.any((String c) => c.toLowerCase().contains('mute')),
        isTrue);
  });

  testWidgets('M6 حذف جماعي بيتأكد الأول', (WidgetTester tester) async {
    final repo = await _pump(tester);
    await tester.longPress(find.text('سارة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('منى'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('حذف'));
    await tester.pumpAndSettle();
    expect(find.text('تمسح ٢ محادثات؟'), findsOneWidget);
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(repo.calls.any((String c) => c.startsWith('clearChat')), isFalse,
        reason: '«لا» مابتمسحش');
    // وبعدين نوافق
    await tester.tap(find.byTooltip('حذف'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('امسح'));
    await tester.pumpAndSettle();
    expect(repo.calls.where((String c) => c.startsWith('clearChat')).length,
        greaterThanOrEqualTo(2));
  });

  testWidgets('M7 الإغلاق بيرجّع القايمة زي ما كانت',
      (WidgetTester tester) async {
    await _pump(tester);
    await tester.longPress(find.text('سارة'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('إلغاء التحديد'));
    await tester.pumpAndSettle();
    // اسم التطبيق في الهيدر بقى «Kokly» (كان «رسايل»).
    expect(find.text('Kokly'), findsOneWidget);
    expect(find.text('سارة'), findsOneWidget);
    expect(find.byTooltip('أرشفة'), findsNothing);
  });

  testWidgets('M8 السوايب مقفول وانت بتحدد', (WidgetTester tester) async {
    final repo = await _pump(tester);
    await tester.longPress(find.text('سارة'));
    await tester.pumpAndSettle();
    await tester.drag(find.text('سارة'), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(find.text('سارة'), findsOneWidget,
        reason: 'السحب مابيأرشفش صف وانت بتحدد');
    expect(repo.calls.any((String c) => c.contains('Archive')), isFalse);
  });

  testWidgets('M9 «خيارات المحادثة» بتظهر مع صف واحد بس',
      (WidgetTester tester) async {
    await _pump(tester);
    await tester.longPress(find.text('سارة'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('خيارات المحادثة'), findsOneWidget);
    await tester.tap(find.text('منى'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('خيارات المحادثة'), findsNothing,
        reason: 'الشيت المفرد مالوش معنى مع أكتر من صف');
  });
}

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

/// قائمة صف المحادثة (ك-١): ٨ بنود بترتيب واتساب، من غير خطوط فاصلة، وآخر
/// بند بيتغيّر حسب نوع الصف، والقوائم الفرعية بتفتح وبتنفّذ فعل حقيقي.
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
      unreadCount: unread,
    );

ChatSummary _group({required String id, required String title}) => ChatSummary(
      id: id,
      type: ChatType.group,
      title: title,
      myRole: ChatRole.member,
      seq: 5,
      members: const <ChatMemberInfo>[
        ChatMemberInfo(
          userId: 'me',
          role: ChatRole.member,
          username: 'abdullah',
          displayName: 'عبدالله',
        ),
        ChatMemberInfo(
          userId: 'owner',
          role: ChatRole.owner,
          username: 'owner',
          displayName: 'صاحب الجروب',
        ),
      ],
      lastMessageText: 'أهلاً بيك',
      lastMessageAt: DateTime(2026, 12, 24, 1, 0),
      lastSenderId: 'owner',
    );

Future<FakeRepository> _pump(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final FakeRepository repo = FakeRepository(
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
      _group(id: 'g1', title: 'فريق'),
    ],
  );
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
      repository: repo,
      auth: AuthService(),
      me: _me,
      statusRepository: FakeStatusRepository(),
    ),
  ));
  await tester.pumpAndSettle();
  return repo;
}

Finder _menuRow(String label) =>
    find.widgetWithText(PopupMenuItem<String>, label);

/// بتفتح قائمة الصف: ضغطة مطولة بتدخل وضع التحديد، وبعدها ⋮ في شريط
/// التحديد بيفتح نفس القائمة اللي الكليك يمين بيفتحها.
Future<void> _openRowMenu(WidgetTester tester, String title) async {
  await tester.longPress(find.text(title));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('خيارات المحادثة'));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const List<String> expected = <String>[
    'أرشفة الدردشة',
    'كتم الإشعارات',
    'تثبيت الدردشة',
    'تمييز كمقروءة',
    'إضافة إلى المفضلة',
    'إضافة إلى القائمة',
    'مسح الدردشة',
    'حظر جهة الاتصال',
  ];

  testWidgets('القائمة فيها ٨ بنود بترتيب ك-١ ومن غير خطوط فاصلة',
      (WidgetTester t) async {
    await _pump(t);
    await _openRowMenu(t, 'سارة');
    expect(t.takeException(), isNull);
    double previous = -1;
    for (final String label in expected) {
      final Finder f = _menuRow(label);
      expect(f, findsOneWidget, reason: 'ناقص: $label');
      final double dy = t.getCenter(f).dy;
      expect(dy > previous, isTrue,
          reason: '«$label» مش في ترتيبه (dy=$dy بعد $previous)');
      previous = dy;
    }
    // ك-١: مفيش أي خط فاصل بين البنود.
    expect(find.byType(PopupMenuDivider), findsNothing);
  });

  testWidgets('صف الجروب: آخر بند «الخروج من المجموعة» مش الحظر',
      (WidgetTester t) async {
    await _pump(t);
    await _openRowMenu(t, 'فريق');
    expect(_menuRow('الخروج من المجموعة'), findsOneWidget);
    expect(_menuRow('حظر جهة الاتصال'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('«كتم الإشعارات» بتفتح قائمة فرعية بثلاث مدد',
      (WidgetTester t) async {
    await _pump(t);
    await _openRowMenu(t, 'سارة');
    await t.tap(_menuRow('كتم الإشعارات'));
    await t.pumpAndSettle();
    expect(_menuRow('٨ ساعات'), findsOneWidget);
    expect(_menuRow('أسبوع'), findsOneWidget);
    expect(_menuRow('دائمًا'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('«كتم الإشعارات ← ٨ ساعات» بينادي setChatMute فعلًا',
      (WidgetTester t) async {
    final FakeRepository repo = await _pump(t);
    await _openRowMenu(t, 'سارة');
    await t.tap(_menuRow('كتم الإشعارات'));
    await t.pumpAndSettle();
    await t.tap(_menuRow('٨ ساعات'));
    await t.pumpAndSettle();
    expect(repo.calls.where((String c) => c.startsWith('setChatMute')), isNotEmpty);
    expect(t.takeException(), isNull);
  });

  testWidgets('«أرشفة الدردشة» بينادي setChatArchived', (WidgetTester t) async {
    final FakeRepository repo = await _pump(t);
    await _openRowMenu(t, 'سارة');
    await t.tap(_menuRow('أرشفة الدردشة'));
    await t.pumpAndSettle();
    expect(
      repo.calls.where((String c) => c.startsWith('setChatArchived')),
      isNotEmpty,
    );
    expect(t.takeException(), isNull);
  });

  testWidgets('«إضافة إلى القائمة» بتفتح قائمة فرعية فيها «قائمة جديدة»',
      (WidgetTester t) async {
    await _pump(t);
    await _openRowMenu(t, 'سارة');
    await t.tap(_menuRow('إضافة إلى القائمة'));
    await t.pumpAndSettle();
    expect(_menuRow('قائمة جديدة'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/new_group_screen.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/features/chats/starred_screen.dart';
import 'package:messenger/features/settings/settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'fake_status_repository.dart';

/// قائمة ⋮ في قائمة الدردشات (فريم ٠٠٢): البنود وترتيبها، وكل بند بيعمل
/// الحاجة الحقيقية بتاعته — مش شكل.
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
      ],
    );

Future<FakeRepository> _pump(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final FakeRepository r = _repo();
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
      repository: r,
      auth: AuthService(),
      me: _me,
      statusRepository: FakeStatusRepository(),
    ),
  ));
  await tester.pumpAndSettle();
  return r;
}

/// البنود الستة بترتيب واتساب (ب-٧) من فوق لتحت.
const List<String> _expected = <String>[
  'مجموعة جديدة',
  'الرسائل المميزة بنجمة',
  'تحديد الدردشات',
  'تعليم كل الدردشات كمقروءة',
  'قفل التطبيق',
  'تسجيل الخروج',
];

/// صف القائمة بس — «المكالمات» مثلًا موجودة كمان في البار السفلي، فالبحث
/// بالنص لوحده بيلقط الاتنين.
Finder _menuRow(String label) =>
    find.widgetWithText(PopupMenuItem<String>, label);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('⋮ بيفتح القائمة ببنودها وترتيبها', (WidgetTester t) async {
    await _pump(t);
    await t.tap(find.byTooltip('خيارات'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    double previous = -1;
    for (final String label in _expected) {
      final Finder f = _menuRow(label);
      expect(f, findsOneWidget, reason: 'ناقص: $label');
      final double dy = t.getCenter(f).dy;
      expect(dy > previous, isTrue,
          reason: '«$label» مش في ترتيبه (dy=$dy بعد $previous)');
      previous = dy;
    }
  });

  testWidgets('«الرسائل المميزة بنجمة» بتفتح شاشة المحفوظات',
      (WidgetTester t) async {
    await _pump(t);
    await t.tap(find.byTooltip('خيارات'));
    await t.pumpAndSettle();
    await t.tap(_menuRow('الرسائل المميزة بنجمة'));
    await t.pumpAndSettle();
    expect(find.byType(StarredScreen), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('الإعدادات بقت أيقونة في الهيدر (مش بند في القائمة)',
      (WidgetTester t) async {
    await _pump(t);
    await t.tap(find.byTooltip('الإعدادات'));
    await t.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('«تحديد الدردشات» بتفتح وضع التحديد', (WidgetTester t) async {
    await _pump(t);
    await t.tap(find.byTooltip('خيارات'));
    await t.pumpAndSettle();
    await t.tap(_menuRow('تحديد الدردشات'));
    await t.pumpAndSettle();
    // شريط التحديد بيظهر بعدد صفر لحد ما المستخدم يختار صف.
    expect(find.text('٠ محددة'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('«تعليم كل الدردشات كمقروءة» بتنادي markRead لكل محادثة فيها '
      'غير مقروء', (WidgetTester t) async {
    final FakeRepository repo = await _pump(t);
    expect(repo.calls.where((String c) => c.startsWith('markRead')), isEmpty,
        reason: 'مفيش markRead قبل ما ندوس');
    await t.tap(find.byTooltip('خيارات'));
    await t.pumpAndSettle();
    await t.tap(_menuRow('تعليم كل الدردشات كمقروءة'));
    await t.pumpAndSettle();
    final List<String> reads =
        repo.calls.where((String c) => c.startsWith('markRead')).toList();
    expect(reads, <String>['markRead:10'],
        reason: 'محادثة واحدة بس فيها غير مقروء (c1)');
    expect(t.takeException(), isNull);
  });

  testWidgets('«مجموعة جديدة» بتفتح شاشة مجموعة جديدة', (WidgetTester t) async {
    await _pump(t);
    await t.tap(find.byTooltip('خيارات'));
    await t.pumpAndSettle();
    await t.tap(_menuRow('مجموعة جديدة'));
    await t.pumpAndSettle();
    expect(find.byType(NewGroupScreen), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('SHOT هيدر القايمة + شريط البحث', (WidgetTester t) async {
    await _pump(t);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('shots/qa/chatlist_header.png'));
  });

  testWidgets('SHOT قائمة ⋮ في الدردشات', (WidgetTester t) async {
    await _pump(t);
    await t.tap(find.byTooltip('خيارات'));
    await t.pumpAndSettle();
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('shots/qa/chatlist_menu.png'));
  });
}

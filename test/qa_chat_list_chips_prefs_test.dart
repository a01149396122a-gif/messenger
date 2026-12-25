// شرائح فلتر قائمة المحادثات بقت من ChatListsPrefs: الإطفاء والترتيب
// من الإعدادات بيأثروا على القايمة فورًا، والفلتر بيرجع لـ«الكل» لو
// الشريحة اللي هو عليها اتشالت.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/data/chat_lists_prefs.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/features/settings/lists_settings_screen.dart';
import 'package:messenger/features/settings/settings_screen.dart';
import 'package:messenger/features/settings/settings_widgets.dart';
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

ChatSummary _group(String id, String title) => ChatSummary(
      id: id,
      type: ChatType.group,
      title: title,
      myRole: ChatRole.owner,
      seq: 9,
      members: <ChatMemberInfo>[
        const ChatMemberInfo(
            userId: 'me',
            role: ChatRole.owner,
            username: 'abdullah',
            displayName: 'عبدالله'),
        const ChatMemberInfo(
            userId: 'sara',
            role: ChatRole.member,
            username: 'sara',
            displayName: 'سارة'),
      ],
      lastMessageText: 'اجتماع',
      lastMessageAt: DateTime(2026, 12, 24, 1, 0),
      lastSenderId: 'sara',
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
      child: child ?? const SizedBox.shrink(),
    ),
    home: ChatListScreen(
      repository: FakeRepository(me: _me, chats: <ChatSummary>[
        _direct('c1', 'sara', 'سارة', unread: 2),
        _group('g1', 'فريق الشغل'),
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

  setUp(() async {
    await ChatListsPrefs.instance.reset();
  });

  testWidgets('P1 إطفاء شريحة «المجموعات» بيشيلها من القايمة',
      (WidgetTester tester) async {
    await _pump(tester);
    expect(find.textContaining('المجموعات'), findsOneWidget);
    await ChatListsPrefs.instance.setVisible(ChatListChip.groups, false);
    await tester.pumpAndSettle();
    expect(find.textContaining('المجموعات'), findsNothing);
    expect(find.textContaining('غير مقروءة'), findsOneWidget, reason: 'التانية فضلت');
  });

  testWidgets('P2 إطفاء شريحة «غير مقروءة» بيشيلها',
      (WidgetTester tester) async {
    await _pump(tester);
    await ChatListsPrefs.instance.setVisible(ChatListChip.unread, false);
    await tester.pumpAndSettle();
    expect(find.textContaining('غير مقروءة'), findsNothing);
  });

  testWidgets('P3 ترتيب الشرائح بيتبع التفضيلات',
      (WidgetTester tester) async {
    await _pump(tester);
    // الافتراضي: غير مقروءة ثم المفضلة ثم المجموعات. بنطلّع المجموعات
    // للأول (خطوتين) ونتأكد إنها سبقت «غير مقروءة».
    await ChatListsPrefs.instance.move(ChatListChip.groups, -1);
    await ChatListsPrefs.instance.move(ChatListChip.groups, -1);
    await tester.pumpAndSettle();
    final groupsX = tester.getTopLeft(find.textContaining('المجموعات'));
    final unreadX = tester.getTopLeft(find.textContaining('غير مقروءة'));
    expect(groupsX.dx, greaterThan(unreadX.dx),
        reason: 'في RTL: الأقرب لليمين (dx أكبر) هو الأول');
  });

  testWidgets('P5 صف «القوائم» في الإعدادات بيفتح شاشة القوائم',
      (WidgetTester tester) async {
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
      home: SettingsScreen(
        repository: FakeRepository(me: _me, chats: const <ChatSummary>[]),
        auth: AuthService(),
        me: _me,
      ),
    ));
    await tester.pumpAndSettle();
    // الشاشة بقت أطول من الفيو، وListView(children:) بيبني العناصر
    // اللي في الفيو بس — فالصف مش موجود في الشجرة قبل التمرير.
    final Finder row = find.widgetWithText(SettingsTile, 'القوائم');
    await tester.scrollUntilVisible(row, 200);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.byType(ListsSettingsScreen), findsOneWidget);
  });

  testWidgets('P6 الإطفاء من شاشة القوائم بيوصل لقايمة المحادثات',
      (WidgetTester tester) async {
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
      home: const ListsSettingsScreen(),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('المجموعات'), findsWidgets);
    await tester.tap(find.textContaining('المجموعات').first);
    await tester.pumpAndSettle();
    expect(ChatListsPrefs.instance.chips.value.contains(ChatListChip.groups),
        isFalse, reason: 'التفضيل اتغيّر من الشاشة');
    // القايمة بقت تقرا من نفس التفضيل.
    await _pump(tester);
    expect(find.textContaining('المجموعات'), findsNothing);
  });

  testWidgets('P4 الفلتر بيرجع لـ«الكل» لو شريكته اتشالت',
      (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.textContaining('المجموعات'));
    await tester.pumpAndSettle();
    expect(find.text('سارة'), findsNothing, reason: 'مفلتر على المجموعات');
    await ChatListsPrefs.instance.setVisible(ChatListChip.groups, false);
    await tester.pumpAndSettle();
    expect(find.text('سارة'), findsOneWidget,
        reason: 'رجعت القايمة كاملة بدل ما تفضل مفلترة على شريحة مخفية');
  });
}

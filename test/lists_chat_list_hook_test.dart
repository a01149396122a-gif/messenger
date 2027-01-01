import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/data/chat_lists_prefs.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/features/settings/lists_settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// التحقق من هوك القوائم: إعدادات «القوائم» بتغيّر شرائح قايمة المحادثات
/// فعلًا (ظهور، ترتيب، ورجوع لـ«الكل» لما الشريحة الحالية تتقفل).
Widget _wrap(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? inner) => Directionality(
        textDirection: TextDirection.rtl,
        child: inner ?? const SizedBox.shrink(),
      ),
      home: child,
    );

Widget _chatList(FakeRepository repo) => _wrap(
      ChatListScreen(repository: repo, auth: AuthService(), me: repo.me),
    );

Widget _listsScreen() => _wrap(const ListsSettingsScreen());

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await ChatListsPrefs.instance.reset();
  });

  testWidgets('إخفاء «المجموعات» من الإعدادات بيشيلها من القايمة', (tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[directChat(), groupChat()],
    );
    await tester.pumpWidget(_chatList(repo));
    await tester.pumpAndSettle();
    expect(find.textContaining('المجموعات'), findsWidgets, reason: 'ظاهرة قبل الإخفاء');

    // من الشاشة نفسها: قفل «المجموعات».
    await tester.pumpWidget(_listsScreen());
    await tester.pumpAndSettle();
    final Finder groupsSwitch = find.descendant(
      of: find.ancestor(
        of: find.textContaining('المجموعات').first,
        matching: find.byType(MergeSemantics),
      ),
      matching: find.byType(Switch),
    );
    await tester.tap(groupsSwitch.first);
    await tester.pumpAndSettle();
    expect(ChatListsPrefs.instance.chips.value,
        isNot(contains(ChatListChip.groups)));
    expect(ChatListsPrefs.instance.chips.value, contains(ChatListChip.unread));

    // القايمة تاني: الشريحة اختفت.
    await tester.pumpWidget(_chatList(repo));
    await tester.pumpAndSettle();
    expect(find.textContaining('المجموعات'), findsNothing,
        reason: 'الشريحة اتشالت من فوق القايمة');
    expect(find.textContaining('غير مقروءة'), findsWidgets,
        reason: '«غير مقروءة» لسه مفتوحة');
  });

  testWidgets('ترتيب الشرائح في الإعدادات هو ترتيبها في القايمة',
      (tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[directChat(), groupChat()],
    );
    await tester.pumpWidget(_chatList(repo));
    await tester.pumpAndSettle();

    // RTL: أول شريحة = أقصى اليمين (dx أكبر). الافتراضي: غير مقروءة الأول.
    expect(
      tester.getCenter(find.textContaining('غير مقروءة').first).dx,
      greaterThan(tester.getCenter(find.textContaining('المجموعات').first).dx),
      reason: 'الترتيب الافتراضي: غير مقروءة ثم المجموعات',
    );

    // من الإعدادات: الشريحة اللي في المركز التاني تطلع فوق (أي شريحة،
    // مش بالاسم — عشان التست يفضل صح لما تتضاف شرائح جديدة).
    final List<ChatListChip> before =
        List<ChatListChip>.of(ChatListsPrefs.instance.chips.value);
    final ChatListChip moving = before[1];
    await tester.pumpWidget(_listsScreen());
    await tester.pumpAndSettle();
    final Finder up = find.descendant(
      of: find.ancestor(of: find.text('2.'), matching: find.byType(Row)),
      matching: find.byTooltip('اطلع فوق'),
    );
    await tester.tap(up.first);
    await tester.pumpAndSettle();
    expect(ChatListsPrefs.instance.chips.value[0], moving);

    await tester.pumpWidget(_chatList(repo));
    await tester.pumpAndSettle();
    expect(
      tester.getCenter(find.text(moving.label).first).dx,
      greaterThan(tester.getCenter(find.text(before[0].label).first).dx),
      reason: 'الترتيب الجديد بان في القايمة',
    );
  });

  testWidgets('قفل الشريحة اللي القايمة واقفة عليها بيرجّع «الكل»',
      (tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[directChat(), groupChat()],
    );
    await tester.pumpWidget(_chatList(repo));
    await tester.pumpAndSettle();

    // نوقف القايمة على «المجموعات»: المحادثة الفردية تختفي.
    await tester.tap(find.textContaining('المجموعات').first);
    await tester.pumpAndSettle();
    expect(find.text('آخر رسالة'), findsNothing,
        reason: 'فلتر المجموعات بيخفي المحادثة الفردية (معاينة آخر رسالة)');
    expect(find.text('الشلة'), findsWidgets,
        reason: 'المجموعة لسه ظاهرة');

    // وبعدين نقفل الشريحة من الإعدادات وهي واقفة عليها.
    await ChatListsPrefs.instance.setVisible(ChatListChip.groups, false);
    await tester.pumpAndSettle();

    expect(find.textContaining('المجموعات'), findsNothing, reason: 'الشريحة اتشالت');
    expect(find.text('آخر رسالة'), findsWidgets,
        reason: 'القايمة رجعت لـ«الكل» بدل ما تفضل فاضية');
  });
}

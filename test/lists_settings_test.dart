import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/data/chat_lists_prefs.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/features/settings/lists_settings_screen.dart';
import 'package:messenger/features/settings/settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// بند «القوائم»: أي شرائح تظهر فوق قايمة المحادثات وبأي ترتيب.
///
/// القايمة نفسها بتقرا من [ChatListsPrefs] (باتش منفصل لوكيل قائمة الشات)،
/// فهنا بنتأكد إن الاختيار بيتحفظ صح وإن الشاشة بتعرضه بصدق.
Widget _app(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? inner) => Directionality(
        textDirection: TextDirection.rtl,
        child: inner ?? const SizedBox.shrink(),
      ),
      home: child,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await ChatListsPrefs.instance.reset();
  });

  testWidgets('الافتراضي: الشرائح التلاتة ظاهرة و«الكل» ثابتة', (tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(const ListsSettingsScreen()));
    await tester.pumpAndSettle();

    expect(find.text('الكل'), findsOneWidget);
    expect(find.text('غير مقروءة'), findsWidgets);
    expect(find.text('المجموعات'), findsWidgets);
    expect(find.textContaining('ثابتة'), findsOneWidget,
        reason: '«الكل» مكتوب جنبها إنها ثابتة');
  });

  testWidgets('قفل «المجموعات» بيشيلها وبيتحفظ في التخزين', (tester) async {
    await tester.pumpWidget(_app(const ListsSettingsScreen()));
    await tester.pumpAndSettle();

    expect(ChatListsPrefs.instance.chips.value, contains(ChatListChip.groups));
    expect(ChatListsPrefs.instance.chips.value, contains(ChatListChip.unread));

    final Finder groupsSwitch = find.descendant(
      of: find.ancestor(
        of: find.text('المجموعات').first,
        matching: find.byType(MergeSemantics),
      ),
      matching: find.byType(Switch),
    );
    await tester.tap(groupsSwitch.first);
    await tester.pumpAndSettle();

    // النية: الشريحة اتشالت، والباقي فضل زي ما هو، واللي في الذاكرة هو
    // اللي في التخزين. مابنفترضش عدد الشرائح (شرائح جديدة بتتضاف).
    expect(ChatListsPrefs.instance.chips.value, isNot(contains(ChatListChip.groups)));
    expect(ChatListsPrefs.instance.chips.value, contains(ChatListChip.unread));
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('chat.list_chips'),
      ChatListsPrefs.instance.chips.value
          .map((ChatListChip c) => c.name)
          .join(','),
      reason: 'القايمة بتقرا من المفتاح ده بعد إعادة التشغيل',
    );
    expect(find.text('مخفية من القايمة'), findsOneWidget);
  });

  testWidgets('الترتيب: «المجموعات» تطلع فوق «غير مقروءة» وتتحفظ',
      (tester) async {
    await tester.pumpWidget(_app(const ListsSettingsScreen()));
    await tester.pumpAndSettle();

    // بناخد الشريحة اللي في المركز التاني في الترتيب — أي شريحة تكون،
    // مش «المجموعات» بالاسم — ونطلعها فوق. كده التست بيفضل صح لو اتضافت
    // شرائح جديدة.
    final List<ChatListChip> before = List<ChatListChip>.of(
        ChatListsPrefs.instance.chips.value);
    expect(before.length, greaterThanOrEqualTo(2),
        reason: 'الترتيب بيظهر لما فيه شريحتين على الأقل');
    final ChatListChip moving = before[1];

    final Finder up = find.descendant(
      of: find.ancestor(
        of: find.text('2.'),
        matching: find.byType(Row),
      ),
      matching: find.byTooltip('اطلع فوق'),
    );
    await tester.tap(up.first);
    await tester.pumpAndSettle();

    expect(ChatListsPrefs.instance.chips.value[0], moving,
        reason: 'الشريحة التانية بقت الأولى');
    expect(ChatListsPrefs.instance.chips.value[1], before[0],
        reason: 'والأولى نزلت مكانها');
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('chat.list_chips'),
      ChatListsPrefs.instance.chips.value
          .map((ChatListChip c) => c.name)
          .join(','),
      reason: 'الترتيب الجديد اتحفظ بالنص',
    );
  });

  testWidgets('مفيش «قريبًا» في الشاشة', (tester) async {
    await tester.pumpWidget(_app(const ListsSettingsScreen()));
    await tester.pumpAndSettle();
    expect(find.textContaining('قريبًا'), findsNothing);
  });

  testWidgets('الصف في الإعدادات بيفتح الشاشة', (tester) async {
    tester.view.physicalSize = const Size(412, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    const AppUser me = AppUser(
      id: 'me',
      username: 'abdullah',
      displayName: 'عبدالله',
      onboarded: true,
    );
    final FakeRepository repo = FakeRepository(me: me);
    await tester.pumpWidget(_app(SettingsScreen(
      repository: repo,
      auth: AuthService(),
      me: me,
      onSignOut: () async {},
    )));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('القوائم'), 200,
        scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('القوائم'));
    await tester.pumpAndSettle();

    expect(find.byType(ListsSettingsScreen), findsOneWidget);
    expect(find.text('شرائح قايمة المحادثات'), findsOneWidget);
  });
}

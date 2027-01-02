import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/cached_media_image.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// معلومات المجموعة بقت ٣ تابات زي واتساب (فريم `g_022`).
///
/// الاختبارات دي بتفشل على الشاشة القديمة (سكرول واحد بدون تابات) وبتنجح
/// على التابات، وبتثبّت الأرقام المقاسة من الفريم.

const AppUser _meUser = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

ChatMemberInfo _m(String id, ChatRole role, String name) => ChatMemberInfo(
      userId: id,
      role: role,
      username: id,
      displayName: name,
    );

ChatSummary _group({
  ChatRole myRole = ChatRole.admin,
  List<ChatMemberInfo>? members,
}) =>
    ChatSummary(
      id: 'group-1',
      type: ChatType.group,
      title: 'شلة الشغل',
      myRole: myRole,
      seq: 12,
      members: members ??
          <ChatMemberInfo>[
            _m('owner', ChatRole.owner, 'سارة'),
            _m('me', myRole, 'عبدالله'),
            _m('omar', ChatRole.member, 'عمر'),
          ],
      lastMessageText: 'تمام',
      lastMessageAt: DateTime(2026, 12, 20, 22, 40),
    );

Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Future<FakeRepository> open(
    WidgetTester tester, {
    ChatRole myRole = ChatRole.admin,
    String? description,
    List<ChatMemberInfo>? members,
  }) async {
    final chat = _group(myRole: myRole, members: members);
    final repo = FakeRepository(chats: <ChatSummary>[chat]);
    if (description != null) repo.descriptions['group-1'] = description;
    await tester.pumpWidget(_app(GroupInfoScreen(
      repository: repo,
      chat: chat,
      me: _meUser,
    )));
    await tester.pumpAndSettle();
    return repo;
  }

  Finder tab(String label) => find.descendant(
        of: find.byType(TabBar),
        matching: find.text(label),
      );

  Future<void> openTab(WidgetTester tester, String label) async {
    await tester.tap(tab(label));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('الأرقام المقاسة من فريم واتساب مثبّتة', (tester) async {
    expect(GroupTabsMetrics.tabCount, 3);
    expect(GroupTabsMetrics.tabBarHeight, 44);
    expect(GroupTabsMetrics.indicatorWidth, 28);
    expect(GroupTabsMetrics.indicatorHeight, 2);
    expect(GroupTabsMetrics.avatar, 86);
    expect(GroupTabsMetrics.circleSize, 44);
    expect(GroupTabsMetrics.circlePitch, 62);
    expect(GroupTabsMetrics.nameSize, 17);
    expect(GroupTabsMetrics.subtitleSize, 14);
    expect(GroupTabsMetrics.tabLabelSize, 14);
  });

  testWidgets('٣ تابات بعرض متساوي وبالترتيب الصح', (tester) async {
    await open(tester);

    final bar = tester.widget<TabBar>(find.byType(TabBar));
    expect(bar.tabs.length, 3);
    expect(bar.indicatorSize, TabBarIndicatorSize.tab);

    final labels = tester
        .widgetList<Tab>(find.byType(Tab))
        .map((t) => t.text)
        .toList();
    expect(labels, <String>['الأعضاء', 'الوسائط', 'الإعدادات']);

    // العرض متساوي: المسافة بين مراكز التابات الثلاثة واحدة.
    final centers = <double>[
      for (var i = 0; i < 3; i++) tester.getCenter(find.byType(Tab).at(i)).dx,
    ];
    final step1 = (centers[1] - centers[0]).abs();
    final step2 = (centers[2] - centers[1]).abs();
    expect(step1, closeTo(step2, 1.0));
    // ٣ أقسام على عرض الشاشة: كل قسم = عرض الشريط ÷ ٣.
    expect(step1, closeTo(tester.getSize(find.byType(TabBar)).width / 3, 1.0));
  });

  testWidgets('كل تاب بيعرض محتواه بس', (tester) async {
    await open(tester);

    // الأعضاء (الافتراضي): صف «ضيف عضو» + الأعضاء. (الليبل كان «أضف عضو»
    // وبقى «ضيف عضو» — نفس الفعل، صياغة اتغيّرت.)
    expect(find.text('ضيف عضو'), findsOneWidget);
    expect(find.text('عمر'), findsOneWidget);
    expect(find.text('وسائط وروابط ومستندات'), findsNothing);

    await openTab(tester, 'الوسائط');
    expect(find.text('وسائط وروابط ومستندات'), findsOneWidget);
    expect(find.text('ضيف عضو'), findsNothing);

    await openTab(tester, 'الإعدادات');
    expect(find.text('مغادرة المجموعة'), findsOneWidget);
    expect(find.text('وسائط وروابط ومستندات'), findsNothing);
  });

  testWidgets('تاب الوسائط: شبكة مصغرات من رسايل المحادثة', (tester) async {
    final chat = _group();
    final images = <ChatMessage>[
      for (var i = 0; i < 5; i++)
        ChatMessage(
          id: 'img-$i',
          chatId: 'group-1',
          seq: 10 + i,
          senderId: 'owner',
          content: 'صورة',
          type: 'image',
          createdAt: DateTime(2026, 12, 20, 20, i),
          metadata: <String, dynamic>{'path': 'https://example.invalid/$i.jpg'},
        ),
    ];
    final repo = FakeRepository(
      chats: <ChatSummary>[chat],
      messages: <String, List<ChatMessage>>{'group-1': images},
    );
    await tester.pumpWidget(_app(GroupInfoScreen(
      repository: repo,
      chat: chat,
      me: _meUser,
    )));
    await tester.pumpAndSettle();

    await openTab(tester, 'الوسائط');
    expect(find.byType(GridView), findsOneWidget);
    // المصغّرة بتمر على نفس مسار `CachedMediaImage` اللي شغال في «جميع
    // الوسائط» والشات. `Image.network` على مسار التخزين كان بيفشل دايمًا
    // (المسار مش URL والباكِت خاص) فالبلاطة كانت أيقونة صورة مكسورة.
    expect(find.byType(CachedMediaImage), findsNWidgets(5));
    expect(find.text('٥ عنصر'), findsOneWidget);
  });

  testWidgets('الهيدر: صورة ٨٦ + الاسم + «مجموعة · ٣ أعضاء» + لينك الوصف',
      (tester) async {
    await open(tester);

    expect(find.text('شلة الشغل'), findsWidgets);
    expect(find.text('مجموعة · ٣ أعضاء'), findsOneWidget);

    // لينك الوصف الأخضر للأدمن لما مفيش وصف.
    expect(find.text('إضافة وصف للمجموعة'), findsOneWidget);
    expect(find.text('ضيف وصف للمجموعة'), findsNothing);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/group_description_after.png'),
    );

    // الدواير: الوسائط + بحث (الوسائط مكتوبة كمان في التاب، فالدايرة
    // بتتأكد من الأيقونة والنص اللي برة شريط التابات).
    expect(find.byIcon(Icons.photo_library_outlined), findsWidgets);
    expect(find.text('بحث'), findsOneWidget);
  });

  testWidgets('عضو عادي من غير وصف: مفيش لينك إضافة', (tester) async {
    await open(tester, myRole: ChatRole.member);
    expect(find.text('إضافة وصف للمجموعة'), findsNothing);
    expect(find.text('ضيف وصف للمجموعة'), findsNothing);
  });

  testWidgets('مالك من غير وصف: لينك إضافة وصف ظاهر', (tester) async {
    await open(tester, myRole: ChatRole.owner);
    expect(find.text('إضافة وصف للمجموعة'), findsOneWidget);
    expect(find.text('ضيف وصف للمجموعة'), findsNothing);
  });

  testWidgets('وصف موجود: بيظهر تحت الاسم وبيفتح للقراءة للعضو',
      (tester) async {
    await open(tester, myRole: ChatRole.member, description: 'شغل المكتب');
    expect(find.text('شغل المكتب'), findsOneWidget);

    await tester.tap(find.text('شغل المكتب'));
    await tester.pumpAndSettle();
    expect(find.text('وصف المجموعة'), findsOneWidget);
    expect(find.text('تمام'), findsOneWidget);
  });

  testWidgets('إعدادات: المالك بيدوس خروج فيختار مين ياخد الملكية',
      (tester) async {
    await open(
      tester,
      myRole: ChatRole.owner,
      members: <ChatMemberInfo>[
        _m('me', ChatRole.owner, 'عبدالله'),
        _m('omar', ChatRole.member, 'عمر'),
      ],
    );
    await openTab(tester, 'الإعدادات');

    final row = find.ancestor(
      of: find.text('مغادرة المجموعة'),
      matching: find.byType(GroupRow),
    );
    expect(row, findsOneWidget);
    // فيه عضو تاني → الخروج متاح باختيار الوارث (مش أول أدمن بالسكوت).
    expect(find.text('هتفضل تقدر ترجع لو حد ضافك'), findsOneWidget);
  });

  testWidgets('إعدادات: مسح المحتوى بيسأل الأول وبعدين بينادي clearChat',
      (tester) async {
    final repo = await open(tester);
    await openTab(tester, 'الإعدادات');

    // الصف في آخر تاب الإعدادات — لازم يتظبط في الشاشة قبل اللمس،
    // وإلا اللمس بيقع على برّه ومفيش حوار بيتفتح.
    await tester.ensureVisible(find.text('مسح محتوى الدردشة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مسح محتوى الدردشة'));
    await tester.pumpAndSettle();
    expect(find.text('تمسح المحادثة؟'), findsOneWidget);

    await tester.tap(find.text('امسح'));
    await tester.pumpAndSettle();
    expect(repo.calls.where((c) => c.startsWith('clearChat')), isNotEmpty);
  });

  testWidgets('إعدادات: مدة اختفاء الرسايل بتتحفظ على المحادثة', (tester) async {
    final repo = await open(tester);
    await openTab(tester, 'الإعدادات');

    await tester.ensureVisible(find.text('الرسائل ذاتية الاختفاء'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الرسائل ذاتية الاختفاء'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('٢٤ ساعة'));
    await tester.pumpAndSettle();

    expect(
      repo.calls.where((c) => c == 'setChatDisappearing:group-1:86400'),
      isNotEmpty,
    );
  });
}

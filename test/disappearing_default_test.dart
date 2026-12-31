import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/contact_match_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/chat_info_screen.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:messenger/features/chat/new_group_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// مدة الاختفاء الافتراضية: الشاشة بتعرض اللي على السيرفر من أول فتح.
///
/// العيب اللي الاختبارات دي بتقفله: مجموعة جديدة بتاخد مدة الاختفاء
/// الافتراضية بتاعة صاحب الحساب من تريجر `chats_default_disappearing`
/// (`supabase/patch_132_default_disappearing.sql`) بعد الإنشاء، والعميل
/// بيفتح شاشة المجموعة بنسخة محلية بصفر — فالشاشة كانت بتقول «مقفولة»
/// والرسايل بتتمسح بعد المدة. الشاشة كانت بتصلّح نفسها بعد إعادة الفتح بس.

const AppUser _meUser = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

const List<ContactMatch> _contacts = <ContactMatch>[
  ContactMatch(
    userId: 'u-sara',
    username: 'sara',
    displayName: 'سارة',
    contactName: 'سارة',
  ),
];

ChatSummary _group(int seconds, {String id = 'group-1', String title = 'الشلة'}) =>
    ChatSummary(
      id: id,
      type: ChatType.group,
      title: title,
      myRole: ChatRole.owner,
      seq: 2,
      disappearingSeconds: seconds,
      members: const <ChatMemberInfo>[
        ChatMemberInfo(
          userId: 'me',
          role: ChatRole.owner,
          username: 'abdullah',
          displayName: 'عبدالله',
        ),
        // نفس معرّف جهة الاتصال اللي الشاشة بتختارها (`u-sara`): الشاشة
        // بتقارن المختار باللي اتحفظ، فمعرّف مختلف بيتقري «مااتضافش».
        ChatMemberInfo(
          userId: 'u-sara',
          role: ChatRole.member,
          username: 'sara',
          displayName: 'سارة',
        ),
      ],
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

  testWidgets('معلومات المجموعة: مدة الاختفاء بتظهر من أول فتح', (tester) async {
    // النسخة اللي مع الشاشة (اللي جاية من الإنشاء) بصفر، والصف على
    // السيرفر ٧ أيام — نفس حالة «جروب 206» في جولة التجربة.
    final stale = _group(0);
    final repo = FakeRepository(chats: <ChatSummary>[_group(604800)]);

    await tester.pumpWidget(_app(GroupInfoScreen(
      repository: repo,
      chat: stale,
      me: _meUser,
    )));
    await tester.pumpAndSettle();

    await tester.tap(find.descendant(
      of: find.byType(TabBar),
      matching: find.text('الإعدادات'),
    ));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));

    expect(
      find.text('٧ أيام'),
      findsOneWidget,
      reason: 'القيمة اللي على السيرفر هي اللي تتعرض، مش صفر النسخة المحلية',
    );
    expect(find.text('مقفولة'), findsNothing);
  });

  testWidgets('الشات: شريط الاختفاء بيظهر من أول فتح', (tester) async {
    final stale = directChat(disappearingSeconds: 0);
    final repo =
        FakeRepository(chats: <ChatSummary>[directChat(disappearingSeconds: 604800)]);

    await tester.pumpWidget(_app(ChatScreen(
      repository: repo,
      me: repo.me,
      chat: stale,
    )));
    await tester.pumpAndSettle();

    expect(find.text('الرسايل بتختفي بعد ٧ أيام'), findsOneWidget);
  });

  testWidgets('معلومات المحادثة: السطر بيقرا المدة الحقيقية', (tester) async {
    final stale = directChat(disappearingSeconds: 0);
    final repo =
        FakeRepository(chats: <ChatSummary>[directChat(disappearingSeconds: 604800)]);

    await tester.pumpWidget(_app(ChatInfoScreen(
      repository: repo,
      chat: stale,
      me: repo.me,
    )));
    await tester.pumpAndSettle();

    expect(find.text('الرسائل تختفي بعد ٧ أيام'), findsOneWidget);
  });

  group('إنشاء مجموعة', () {
    /// بيفتح شاشة «مجموعة جديدة» من زرار ويرجّع اللي الشاشة عملته pop.
    Future<List<ChatSummary?>> openCreate(
      WidgetTester tester,
      FakeRepository repo,
    ) async {
      final popped = <ChatSummary?>[];
      await tester.pumpWidget(_app(Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async {
                popped.add(await Navigator.of(context).push<ChatSummary>(
                  MaterialPageRoute<ChatSummary>(
                    builder: (_) => NewGroupScreen(
                      repository: repo,
                      me: repo.me,
                      contactsLoader: (_) async => _contacts,
                    ),
                  ),
                ));
              },
              child: const Text('افتح'),
            ),
          ),
        ),
      )));
      await tester.tap(find.text('افتح'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('سارة'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('new-group-next')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'شلة الشغل');
      await tester.pumpAndSettle();
      await tester.tap(find.text('إنشاء المجموعة'));
      await tester.pumpAndSettle();
      return popped;
    }

    testWidgets('النسخة اللي بترجع للسطور اللي بعدها فيها مدة السيرفر',
        (tester) async {
      // `createGroupChat` في الريبو الوهمي بيرجّع `group-new`، والصف اللي
      // على «السيرفر» فيه ٧ أيام زي ما التريجر بيعمل.
      final repo = FakeRepository(chats: <ChatSummary>[
        _group(604800, id: 'group-new', title: 'شلة الشغل'),
      ]);

      final popped = await openCreate(tester, repo);

      expect(popped, hasLength(1));
      expect(
        popped.single?.disappearingSeconds,
        604800,
        reason: 'النسخة المحلية بصفر كانت بتخلي شاشة المجموعة تقول «مقفولة»',
      );
      expect(popped.single?.title, 'شلة الشغل');
    });

    testWidgets('لو قراءة الصف فشلت المجموعة بتفضل متعملة والرجوع بيكمل',
        (tester) async {
      final repo = FakeRepository()
        ..loadChatError = Exception('network');

      final popped = await openCreate(tester, repo);

      expect(popped, hasLength(1));
      expect(popped.single?.id, 'group-new');
      expect(popped.single?.title, 'شلة الشغل');
    });
  });
}

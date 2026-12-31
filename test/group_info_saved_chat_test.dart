import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/saved_chat.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// «الرسائل المحفوظة» جروب بعضو واحد تقنيًا (saved_chat.dart)، فشاشة معلومات
/// المجموعة كانت بتعرض فيها صفوف مجموعة حقيقية: «مغادرة المجموعة» ·
/// «إبلاغ عن المجموعة» · «عرض تغييرات الأعضاء» · «إدارة الأعضاء».
///
/// الاختبار بيسأل السؤال اللي المستخدم بيسأله: دي محادثة مع نفسي، أعمل
/// فيها إبلاغ عن مين؟ والصفوف لازم ترجع لو الجروب جروب فعلًا.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    SavedChat.resetForTest();
  });

  Future<void> openSettingsTab(
    WidgetTester tester,
    ChatSummary chat,
    FakeRepository repo,
  ) async {
    tester.view.physicalSize = const Size(720, 1600);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: GroupInfoScreen(repository: repo, chat: chat, me: repo.me),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(Tab, 'الإعدادات'));
    await tester.pumpAndSettle();
  }

  testWidgets('المحفوظة: صفوف المجموعة مش موجودة', (WidgetTester tester) async {
    final ChatSummary chat = savedChatSummary();
    final FakeRepository repo = FakeRepository(chats: <ChatSummary>[chat]);
    await openSettingsTab(tester, chat, repo);

    expect(find.text('مغادرة المجموعة'), findsNothing,
        reason: 'محادثة مع نفسك — مفيش حد تسيبه');
    expect(find.text('إبلاغ عن المجموعة'), findsNothing,
        reason: 'مفيش حد تبلّغ عنه');
    expect(find.text('عرض تغييرات الأعضاء'), findsNothing);
    expect(find.text('إدارة الأعضاء'), findsNothing);
  });

  testWidgets('جروب عادي: الصفوف موجودة زي ما هي',
      (WidgetTester tester) async {
    final ChatSummary chat = groupChat();
    final FakeRepository repo = FakeRepository(chats: <ChatSummary>[chat]);
    await openSettingsTab(tester, chat, repo);

    expect(find.text('مغادرة المجموعة'), findsOneWidget);
    expect(find.text('إبلاغ عن المجموعة'), findsOneWidget);
  });
}

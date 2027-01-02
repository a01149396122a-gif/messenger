import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'fake_status_repository.dart';

/// «المحفوظات»: محادثة مع النفس (جروب بعضو واحد). قبل الإصلاح كانت
/// `create_group_chat` بترفض العضو الواحد بـ400، والدوسة كانت بتعدّي في
/// السكوت — الزرار بيبان ميّت.
const AppUser _me = AppUser(
    id: 'me', username: 'abdullah', displayName: 'عبدالله', onboarded: true);

ChatSummary _saved() => ChatSummary(
      id: 'saved-1',
      type: ChatType.group,
      title: 'الرسائل المحفوظة',
      myRole: ChatRole.owner,
      seq: 3,
      members: const <ChatMemberInfo>[
        ChatMemberInfo(
            userId: 'me',
            role: ChatRole.owner,
            username: 'abdullah',
            displayName: 'عبدالله'),
      ],
      lastMessageText: 'لينك',
      lastMessageAt: DateTime(2026, 12, 24, 2, 0),
      lastSenderId: 'me',
    );

/// فشل إنشاء المحفوظات: الشاشة كانت بتسكت خالص والزرار يبان ميّت.
/// السلوك الحالي: الفشل بيتسجّل، القايمة بتفضل شغالة، والمحاولة بتتكرر في
/// الفتحة الجاية (`_ensureSavedChat` بيرجّع `_savedChatEnsured = false`).
class _FailingCreate extends FakeRepository {
  _FailingCreate({required super.me, required super.chats});
  int attempts = 0;
  @override
  Future<String> createSavedChat() async {
    attempts++;
    throw Exception('network down');
  }
}

Future<void> _pump(WidgetTester tester, FakeRepository repo) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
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
}

/// المحفوظات بقت **صف في القايمة** مش بند في قائمة «خيارات»
/// (`chat_list_screen.dart:2714-2716`)، فالمدخل هو الدوس على الصف نفسه.
Future<void> _openSaved(WidgetTester tester) async {
  await tester.tap(find.text('الرسائل المحفوظة').first);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('المحفوظات موجودة ⟹ بتفتح الشات', (WidgetTester tester) async {
    await _pump(tester, FakeRepository(me: _me, chats: <ChatSummary>[_saved()]));
    await _openSaved(tester);
    expect(find.byType(ChatScreen), findsOneWidget);
    // تفريغ مؤقت إذن الإشعارات (٩٠ث) قبل نهاية التست.
    await tester.pump(const Duration(seconds: 91));
  });

  testWidgets('فشل الإنشاء ⟹ القايمة بتفضل شغالة والمحاولة بتتكرر',
      (WidgetTester tester) async {
    final repo = _FailingCreate(me: _me, chats: <ChatSummary>[_directForList()]);
    await _pump(tester, repo);
    // الإنشاء بيحصل في الإقلاع مش بدوسة: الفشل مابيكسرش الشاشة.
    expect(repo.attempts, greaterThanOrEqualTo(1),
        reason: 'المحاولة ماحصلتش أصلًا');
    expect(tester.takeException(), isNull,
        reason: 'فشل الإنشاء رمى استثناء بدل ما يتسجّل');
    expect(find.byType(ChatListScreen), findsOneWidget);
    expect(find.text('سارة'), findsOneWidget,
        reason: 'القايمة اتأثرت بفشل المحفوظات');
    await tester.pump(const Duration(seconds: 91));
  });
}

ChatSummary _directForList() => ChatSummary(
      id: 'c1',
      type: ChatType.direct,
      title: '',
      myRole: ChatRole.owner,
      seq: 10,
      members: const <ChatMemberInfo>[
        ChatMemberInfo(
            userId: 'me',
            role: ChatRole.owner,
            username: 'abdullah',
            displayName: 'عبدالله'),
        ChatMemberInfo(
            userId: 'sara',
            role: ChatRole.member,
            username: 'سارة',
            displayName: 'سارة'),
      ],
      lastMessageText: 'تمام',
      lastMessageAt: DateTime(2026, 12, 24, 2, 0),
      lastSenderId: 'sara',
    );

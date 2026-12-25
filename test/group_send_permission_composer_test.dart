import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// قفل الكتابة في مجموعة «المشرفين بس» (patch_137).
///
/// نفس القاعدة اللي في معلومات المجموعة: القفل بيظهر بس لو السيرفر قال
/// `send_permission = admins` وأنا مش مشرف. لو العمود مش موجود (null) أو
/// الإعداد `all` أو أنا مشرف — الكومبوزر عادي.

const String _lockedNotice = 'المشرفين بس اللي يقدروا يبعتوا في المجموعة دي.';

ChatSummary _group({
  ChatRole role = ChatRole.member,
  String? sendPermission = ChatSendPermission.admins,
}) =>
    ChatSummary(
      id: 'group-1',
      type: ChatType.group,
      title: 'شلة الشغل',
      myRole: role,
      seq: 12,
      members: <ChatMemberInfo>[
        const ChatMemberInfo(
            userId: 'owner',
            role: ChatRole.owner,
            username: 'sara',
            displayName: 'سارة'),
        ChatMemberInfo(
            userId: 'me',
            role: role,
            username: 'abdullah',
            displayName: 'عبدالله'),
      ],
      lastMessageText: 'تمام',
      lastMessageAt: DateTime(2026, 12, 20, 22, 40),
      sendPermission: sendPermission,
    );

Future<FakeRepository> _open(WidgetTester tester, ChatSummary chat) async {
  final repo = FakeRepository(chats: <ChatSummary>[chat]);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: ChatScreen(repository: repo, me: repo.me, chat: chat),
  ));
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
  return repo;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('عضو عادي في «المشرفين بس»: الكومبوزر مقفول وسطر بيقول السبب',
      (tester) async {
    await _open(tester, _group());

    expect(find.text(_lockedNotice), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('«كل المشاركين»: الكومبوزر شغال', (tester) async {
    await _open(tester, _group(sendPermission: ChatSendPermission.all));

    expect(find.text(_lockedNotice), findsNothing);
    expect(find.byType(TextField), findsWidgets);
  });

  testWidgets('السيرفر القديم (مفيش عمود): الكومبوزر شغال', (tester) async {
    await _open(tester, _group(sendPermission: null));

    expect(find.text(_lockedNotice), findsNothing);
    expect(find.byType(TextField), findsWidgets);
  });

  testWidgets('المشرف في «المشرفين بس»: الكومبوزر شغال', (tester) async {
    await _open(tester, _group(role: ChatRole.admin));

    expect(find.text(_lockedNotice), findsNothing);
    expect(find.byType(TextField), findsWidgets);
  });
}

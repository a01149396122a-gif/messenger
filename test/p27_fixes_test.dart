import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chats/chat_list_preview.dart';
import 'package:messenger/theme/app_palette.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'record_channel_mock.dart';

/// حُرّاس p27: النص العربي الكامل، الرسالة الفاضية، والكومبوزر على ٣٩٠.

ChatSummary _chat() => const ChatSummary(
      id: 'chat-1',
      type: ChatType.direct,
      title: '',
      myRole: ChatRole.owner,
      seq: 4,
      members: <ChatMemberInfo>[
        ChatMemberInfo(
          userId: 'me',
          role: ChatRole.owner,
          username: 'abdullah',
          displayName: 'عبدالله',
        ),
        ChatMemberInfo(
          userId: 'friend',
          role: ChatRole.member,
          username: 'sara',
          displayName: 'سارة',
        ),
      ],
    );

FakeRepository _repo() => FakeRepository(
      chats: <ChatSummary>[_chat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          ChatMessage(
            id: 'm1',
            chatId: 'chat-1',
            seq: 1,
            senderId: 'friend',
            content: 'أهلاً',
            createdAt: DateTime(2026, 12, 24, 10),
          ),
        ],
      },
    );

Widget _app(FakeRepository repo) => MaterialApp(
      theme: AppTheme.build(
        brightness: Brightness.dark,
        palette: AppPalette.waDark,
      ),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(repository: repo, me: repo.me, chat: _chat()),
    );

void main() {
  setUp(mockRecordChannel);
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('جملة عربية كاملة بتوصل كاملة', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final FakeRepository repo = _repo();
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    const String sentence = 'السلام عليكم ورحمة الله وبركاته، إزيك يا صاحبي';
    await tester.enterText(find.byType(TextField), sentence);
    await tester.pump();

    // الإرسال: زرار الإرسال بيظهر أول ما يبقى فيه نص.
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(repo.sent.map((ChatMessage m) => m.content), contains(sentence));
  });

  testWidgets('رسالة من نقطة واحدة مش بتتبعت', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final FakeRepository repo = _repo();
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '...');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump(const Duration(milliseconds: 50));

    expect(repo.sent, isEmpty);
  });

  testWidgets('فقاعة فاضية من نقطتين عربيتين مش بتتبعت', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final FakeRepository repo = _repo();
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    // «••» اللي كانت بتطلع فقاعة خضرا فاضية فيها الوقت بس.
    await tester.enterText(find.byType(TextField), '••');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump(const Duration(milliseconds: 50));

    expect(repo.sent, isEmpty);
  });

  testWidgets('الكومبوزر مش بيفيض على ٣٩٠', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final FakeRepository repo = _repo();
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    // شرائح المرفقات مفتوحة على أضيق عرض.
    await tester.tap(find.byIcon(Icons.attach_file_rounded));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('الكاميرا'), findsOneWidget);
  });

  test('معاينة الرسالة المحذوفة في القايمة', () {
    final ChatSummary chat = ChatSummary(
      id: 'c',
      type: ChatType.direct,
      title: '',
      myRole: ChatRole.owner,
      seq: 9,
      members: const <ChatMemberInfo>[
        ChatMemberInfo(
          userId: 'me',
          role: ChatRole.owner,
          username: 'abdullah',
          displayName: 'عبدالله',
        ),
      ],
      lastMessageText: 'رسالة محذوفة',
      lastSenderId: 'me',
    );
    expect(chatListSubtitle(chat: chat, meId: 'me', saved: false),
        'تم حذف هذه الرسالة');
  });
}

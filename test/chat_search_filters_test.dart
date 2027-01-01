// فلاتر البحث جوه المحادثة: تاريخ + مرسل + نوع، والنتيجة بتفتح الرسالة.
//
// القفزة للرسالة والتحديد متغطيين في `search_jump_test.dart`؛ هنا الفلاتر
// اللي كانت ناقصة: البحث كان بيعرف النوع بس، فمستخدم في جروب مش قادر
// يقول «رسايل سارة في آخر أسبوع».
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/search_messages_sheet.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

List<ChatMessage> _messages(String chatId) => <ChatMessage>[
      ChatMessage(
        id: 'm1',
        chatId: chatId,
        seq: 3,
        senderId: 'friend',
        content: 'عقد الإيجار الجديد',
        type: 'text',
        createdAt: DateTime.now().subtract(const Duration(hours: 2)),
      ),
      ChatMessage(
        id: 'm2',
        chatId: chatId,
        seq: 2,
        senderId: 'me',
        content: 'عقد الإيجار القديم',
        type: 'text',
        createdAt: DateTime.now().subtract(const Duration(days: 20)),
      ),
      ChatMessage(
        id: 'm3',
        chatId: chatId,
        seq: 1,
        senderId: 'friend',
        content: 'فاتورة الكهرباء',
        type: 'text',
        createdAt: DateTime.now().subtract(const Duration(days: 3)),
      ),
    ];

Future<FakeRepository> _open(WidgetTester tester) async {
  tester.view.physicalSize = const Size(412, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final chat = groupChat();
  final messages = _messages(chat.id);
  final repo = FakeRepository(
    chats: <ChatSummary>[chat],
    messages: <String, List<ChatMessage>>{chat.id: messages},
  );
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.dark(),
    home: Scaffold(
      body: SearchMessagesSheet(
        repository: repo,
        chatId: chat.id,
        localMessages: messages,
        senderNameOf: chat.nameOf,
        myId: 'me',
      ),
    ),
  ));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), 'عقد');
  // الـdebounce ٣٥٠ms قبل ما البحث يشتغل.
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
  return repo;
}

int _rows(WidgetTester tester) => tester.widgetList(find.byType(ListTile)).length;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('فلتر التاريخ بيقصّ النتايج القديمة', (tester) async {
    await _open(tester);
    expect(_rows(tester), 2, reason: '«عقد» موجود في رسالتين');

    // قبل الفيكس: الشيب ده مكانش موجود أصلًا، والنتايج كانت بتفضل ٢.
    expect(find.text('٧ أيام'), findsOneWidget);
    await tester.tap(find.text('٧ أيام'));
    await tester.pumpAndSettle();

    expect(_rows(tester), 1, reason: 'رسالة الـ٢٠ يوم لازم تختفي');
  });

  testWidgets('فلتر المرسل بيختار رسايل شخص واحد', (tester) async {
    await _open(tester);
    expect(_rows(tester), 2);

    // أسماء المرسلين بتيجي من المحادثة: «انت» + «سارة».
    expect(find.text('من أي حد'), findsOneWidget);
    await tester.tap(find.text('سارة'));
    await tester.pumpAndSettle();

    expect(_rows(tester), 1, reason: 'رسالة «انت» لازم تختفي');
  });

  testWidgets('التاريخ والمرسل بيتجمعوا مع بعض', (tester) async {
    await _open(tester);

    await tester.tap(find.text('٣٠ يوم'));
    await tester.pumpAndSettle();
    expect(_rows(tester), 2, reason: 'الاتنين في آخر ٣٠ يوم');

    await tester.tap(find.text('انت'));
    await tester.pumpAndSettle();
    expect(_rows(tester), 1);
  });

  testWidgets('النتيجة بترجع الرسالة نفسها للشات', (tester) async {
    ChatMessage? picked;
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final chat = groupChat();
    final messages = _messages(chat.id);
    final repo = FakeRepository(
      chats: <ChatSummary>[chat],
      messages: <String, List<ChatMessage>>{chat.id: messages},
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: FilledButton(
              onPressed: () async {
                picked = await Navigator.of(context).push<ChatMessage>(
                  MaterialPageRoute<ChatMessage>(
                    builder: (_) => Scaffold(
                      body: SearchMessagesSheet(
                        repository: repo,
                        chatId: chat.id,
                        localMessages: messages,
                        senderNameOf: chat.nameOf,
                        myId: 'me',
                      ),
                    ),
                  ),
                );
              },
              child: const Text('افتح'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'فاتورة');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    // النتيجة الوحيدة: الضغط عليها لازم يرجّع الرسالة للشات.
    expect(find.byType(ListTile), findsOneWidget);
    await tester.tap(find.byType(ListTile));
    await tester.pumpAndSettle();

    // الرسالة كاملة (بـseq) هي اللي بترجع — القفزة محتاجة الـseq.
    expect(picked, isNotNull);
    expect(picked!.id, 'm3');
    expect(picked!.seq, 1);
  });
}

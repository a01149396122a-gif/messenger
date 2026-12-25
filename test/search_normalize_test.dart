import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/search_messages_sheet.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// البحث لازم يلاقي اللي المستخدم بيدوّر عليه مهما كان شكل الحرف اللي كتبه
/// أو الشكل اللي الرسالة متخزّنة بيه:
///   - «احمد» → «أحمد»
///   - «2024» → «٢٠٢٤»
///   - «❤»  → «❤️»
/// ونتايج الرسايل المحمّلة تظهر فورًا من غير ما تستنى السيرفر.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpSheet(
    WidgetTester tester,
    List<ChatMessage> messages, {
    FakeRepository? repository,
  }) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final repo = repository ??
        FakeRepository(
          chats: <ChatSummary>[directChat()],
          messages: <String, List<ChatMessage>>{'chat-1': messages},
        );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(
        body: SearchMessagesSheet(
          repository: repo,
          chatId: 'chat-1',
          localMessages: messages,
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    // الشيت بيستنى 350ms قبل ما يبعت للسيرفر.
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
  }

  testWidgets('«احمد» بيلاقي «أحمد» جوه المحادثة', (tester) async {
    await pumpSheet(tester, <ChatMessage>[
      message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'أحمد جاي بكرة'),
      message(id: 'm2', chatId: 'chat-1', seq: 2, content: 'محمد جاي بكرة'),
    ]);
    await type(tester, 'احمد');

    // الرسالة اللي فيها «أحمد» بس هي اللي تظهر (التظليل بيحوّل النص لـRichText
    // فبنعدّ صفوف النتايج مش بندوّر على نص).
    expect(find.byType(ListTile), findsOneWidget);
    expect(find.text('مفيش نتايج'), findsNothing);
  });

  testWidgets('«2024» بيلاقي «٢٠٢٤»', (tester) async {
    await pumpSheet(tester, <ChatMessage>[
      message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'الفاتورة ٢٠٢٤ خلصت'),
    ]);
    await type(tester, '2024');

    expect(find.byType(ListTile), findsOneWidget);
    expect(find.text('مفيش نتايج'), findsNothing);
  });

  testWidgets('«❤» بيلاقي «❤️»', (tester) async {
    await pumpSheet(tester, <ChatMessage>[
      message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'تمام ❤️'),
    ]);
    await type(tester, '❤');

    expect(find.byType(ListTile), findsOneWidget);
    expect(find.text('مفيش نتايج'), findsNothing);
  });

  testWidgets('نتيجة واحدة للرسالة الواحدة (محلي + سيرفر مش مكرر)',
      (tester) async {
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'رسالة 5 وصلت'),
        ],
      },
    );
    await pumpSheet(
      tester,
      <ChatMessage>[
        message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'رسالة 5 وصلت'),
      ],
      repository: repo,
    );
    await type(tester, 'رسالة 5');

    // الريبو بيرجّع نفس الرسالة، والمحلي عنده نفس الرسالة: لازم تظهر مرة.
    expect(find.byType(ListTile), findsOneWidget);
  });

  testWidgets('النتيجة الناتجة من التطبيع بتتظلّل', (tester) async {
    await pumpSheet(tester, <ChatMessage>[
      message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'أحمد جاي بكرة'),
    ]);
    await type(tester, 'احمد');

    var highlighted = false;
    for (final widget in tester.widgetList<RichText>(find.byType(RichText))) {
      final span = widget.text;
      if (span is! TextSpan) continue;
      for (final child in span.children ?? const <InlineSpan>[]) {
        if (child is TextSpan && child.style?.backgroundColor != null) {
          highlighted = true;
        }
      }
    }
    expect(highlighted, isTrue,
        reason: 'النتيجة ظهرت من غير تظليل — المستخدم بيفتكرها نتيجة غلط');
  });

  testWidgets('قايمة المحادثات: «ساره» بيلاقي «سارة»', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{'chat-1': <ChatMessage>[]},
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatListScreen(
        repository: repo,
        auth: AuthService(),
        me: repo.me,
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.search_rounded));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'ساره');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    expect(find.text('سارة'), findsOneWidget);
  });
}

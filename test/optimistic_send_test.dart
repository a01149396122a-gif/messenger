import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

Widget chatApp(FakeRepository repo, ChatSummary chat) => MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: chat),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('الرسالة بتظهر قبل ما السيرفر يرد، والساعة بتتحول لعلامة', (tester) async {
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'إزيك')],
      },
    );
    final gate = Completer<void>();
    repo.sendGate = gate;

    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'وصلت بسرعة؟');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump();

    // لسه السيرفر ما ردش، والرسالة ظاهرة بساعة
    expect(find.text('وصلت بسرعة؟'), findsOneWidget);
    expect(find.byIcon(Icons.schedule_rounded), findsOneWidget);
    // ومربع الكتابة اتفضى فورًا
    final field = tester.widget<TextField>(find.byType(TextField).first);
    expect(field.controller?.text ?? '', isEmpty);

    repo.sendGate = null;
    gate.complete();
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.schedule_rounded), findsNothing);
    expect(find.text('وصلت بسرعة؟'), findsOneWidget);
  });

  testWidgets('الفشل بيفضل ظاهر، والدوس عليه بيحاول تاني بنفس الرسالة', (tester) async {
    final repo = FakeRepository(chats: <ChatSummary>[directChat()]);
    repo.sendError = Exception('الصلاحيات اتمنعت');

    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'هتفشل');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();

    // مش بتختفي
    expect(find.text('هتفشل'), findsOneWidget);
    expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);

    // الرسالة العائمة بتقعد 6 ثواني فوق الكومبوزر وممكن تغطي الرسالة،
    // فبنسيبها تروح قبل الضغطة.
    await tester.pump(const Duration(seconds: 7)); // design-lint: ok
    await tester.pumpAndSettle();

    // الرسالة العائمة بتقعد فوق الكومبوزر وممكن تغطي آخر فقاعة لحد ما
    // تروح؛ بنقفلها قبل الضغطة على الرسالة.
    tester
        .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))
        .clearSnackBars();
    await tester.pumpAndSettle();
    await tester.tap(find.text('هتفشل'));
    await tester.pumpAndSettle();

    final sends = repo.calls.where((c) => c == 'sendMessage:هتفشل').length;
    expect(sends, 2);
    expect(find.byIcon(Icons.error_outline_rounded), findsNothing);
    expect(find.text('هتفشل'), findsOneWidget);
  });

  testWidgets('المسودة بتتحفظ وترجع لما الشات يتفتح تاني، وبتتشال بعد الإرسال',
      (tester) async {
    final repo = FakeRepository(chats: <ChatSummary>[directChat()]);

    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'نص لسه مش مبعوت');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));

    // نقفل الشات ونفتحه من جديد
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    final restored = tester.widget<TextField>(find.byType(TextField).first);
    expect(restored.controller?.text, 'نص لسه مش مبعوت');

    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    final afterSend = tester.widget<TextField>(find.byType(TextField).first);
    expect(afterSend.controller?.text ?? '', isEmpty);
  });
}

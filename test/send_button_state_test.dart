import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('الزرار يبقى مايك بعد الإرسال، ويرجع سهم مع كتابة جديدة',
      (tester) async {
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: {'chat-1': <ChatMessage>[]},
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pumpAndSettle();

    // قبل الكتابة: مايك.
    expect(find.byIcon(Icons.mic_rounded), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'أهلاً');
    await tester.pump();
    expect(find.byIcon(Icons.send_rounded), findsOneWidget);

    // بنمسك الإرسال مفتوح عشان نشوف الحالة وهو لسه شغال.
    repo.sendGate = Completer<void>();
    await tester.tap(find.byIcon(Icons.send_rounded));
    // النص بيتفضى عند بدء الإرسال، فالفعل يرجع لمايك واحد حتى لو السيرفر
    // لسه ماسك الطلب. الزرار نفسه يفضل مقفول طول ما الإرسال شغال.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byIcon(Icons.mic_rounded), findsOneWidget);
    expect(find.byIcon(Icons.send_rounded), findsNothing);

    repo.sendGate!.complete();
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.mic_rounded), findsOneWidget);
  });
}

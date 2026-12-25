// المايك: ضغطة سريعة مالهاش تسجيل، والضغط المستمر بيسجل. على الشاشة الحقيقية.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fake_repository.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('المايك: نقرة سريعة مفيش تسجيل، ضغط مستمر بيسجل', (tester) async {
    final chat = directChat();
    final repo = FakeRepository(
      chats: <ChatSummary>[chat],
      messages: <String, List<ChatMessage>>{
        chat.id: <ChatMessage>[
          ChatMessage(
            id: 'm1',
            chatId: chat.id,
            seq: 1,
            senderId: 'friend',
            content: 'أهلاً',
            type: 'text',
            createdAt: DateTime.now().subtract(const Duration(minutes: 2)),
          ),
        ],
      },
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(repository: repo, me: repo.me, chat: chat),
    ));
    await _settle(tester);
    await tester.pumpAndSettle();

    final mic = find.byIcon(Icons.mic_rounded);
    expect(mic, findsOneWidget);

    // ١) نقرة سريعة.
    await tester.tap(mic);
    await tester.pump(const Duration(milliseconds: 60));
    final quickBar = find.textContaining('جاري التسجيل').evaluate().length +
        find.byIcon(Icons.stop).evaluate().length;
    // ignore: avoid_print
    print('MIC|quick|recording-ui=$quickBar');

    // ٢) ضغط مستمر.
    final gesture = await tester.startGesture(tester.getCenter(mic));
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 100));
    final heldBar = find.textContaining('جاري التسجيل').evaluate().length +
        find.byIcon(Icons.stop).evaluate().length +
        find.byIcon(Icons.pause).evaluate().length +
        find.byIcon(Icons.delete).evaluate().length;
    final texts = <String>[];
    for (final e in find.byType(Text).evaluate()) {
      final d = (e.widget as Text).data;
      if (d != null && d.trim().isNotEmpty) texts.add(d.trim());
    }
    // ignore: avoid_print
    print('MIC|hold|recording-ui=$heldBar|texts=${texts.take(8).join(" / ")}');
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 400));
    // ignore: avoid_print
    print('MIC|exception|${tester.takeException()}');
  });
}

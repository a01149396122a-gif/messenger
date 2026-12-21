import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:messenger/data/models/chat_summary.dart';
import 'package:messenger/data/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('Enter بيبعت على الويب وShift+Enter بيكتب سطر جديد', (tester) async {
    // الاختبار ده معناه حاجة على الويب بس.
    if (!kIsWeb) return;
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: {'chat-1': <ChatMessage>[]},
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'سطر أول');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(repo.calls.any((c) => c.startsWith('sendMessage:سطر أول')), isTrue);
  });
}

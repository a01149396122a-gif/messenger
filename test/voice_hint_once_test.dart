// تلميح «اضغط مطوّلًا على المايك عشان تسجل» لازم يظهر **مرة واحدة في العمر**.
//
// قبل كده كان `_voiceHint = true` في كل فتح للشات، فكان بيقعد شريط دايم
// فوق الكومبوزر — وده مش واتساب (المستخدم شافه في اللقطة وقال «زبالة»).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'record_channel_mock.dart';

const String _hint = 'اضغط مطوّلًا على المايك عشان تسجل';

Future<void> _open(WidgetTester tester) async {
  tester.view.physicalSize = const Size(412, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final ChatSummary chat = directChat();
  final FakeRepository repo = FakeRepository(
    chats: <ChatSummary>[chat],
    messages: <String, List<ChatMessage>>{
      chat.id: <ChatMessage>[
        message(id: 'm1', chatId: chat.id, seq: 1, content: 'أهلاً'),
      ],
    },
  );
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.dark(),
    home: ChatScreen(repository: repo, me: repo.me, chat: chat),
  ));
  await tester.pumpAndSettle();
}

void main() {
  setUp(mockRecordChannel);
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('أول مرة: التلميح بيظهر', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await _open(tester);
    expect(find.text(_hint), findsOneWidget);
  });

  testWidgets('بعد «فهمت»: مايظهرش تاني في نفس الجلسة',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await _open(tester);
    await tester.tap(find.text('فهمت'));
    await tester.pumpAndSettle();
    expect(find.text(_hint), findsNothing);
  });

  testWidgets('لو المستخدم قال «فهمت» قبل كده: مايظهرش من أول فتح',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'voice_hint_seen_v1': true,
    });
    await _open(tester);
    expect(find.text(_hint), findsNothing);
  });
}

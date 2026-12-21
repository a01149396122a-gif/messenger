import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:messenger/data/app_settings.dart';
import 'package:messenger/data/models/chat_summary.dart';
import 'package:messenger/design/app_text_scale.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// 51: التكبير 2.0 كان بيكبّر الرسايل بس. الهيدر والكومبوزر كانوا بيقروا
/// قياسات ثابتة، فكانوا بيفضلوا بنفس الحجم.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pump(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: {
        'chat-1': [message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'أهلاً')],
      },
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: AppTextScale(
        child: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('تكبير 2.0 بيوصل للهيدر والكومبوزر', (tester) async {
    // مباشرة على الـnotifier: الـsetter بينتظر SharedPreferences وده بيعلّق
    // التست في fake async.
    AppSettings.instance.textScale.value = 1.0;
    await pump(tester);

    final normalMic = tester.getSize(find.byIcon(Icons.mic_rounded));
    final normalHeader = tester.getSize(find.byIcon(Icons.arrow_back_rounded));

    AppSettings.instance.textScale.value = 2.0;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final bigMic = tester.getSize(find.byIcon(Icons.mic_rounded));
    final bigHeader = tester.getSize(find.byIcon(Icons.arrow_back_rounded));

    expect(bigMic.width, greaterThan(normalMic.width),
        reason: 'زر الكومبوزر ما كبرش ($normalMic → $bigMic)');
    expect(bigHeader.width, greaterThan(normalHeader.width),
        reason: 'سهم الهيدر ما كبرش ($normalHeader → $bigHeader)');

    AppSettings.instance.textScale.value = 1.0;
  });
}

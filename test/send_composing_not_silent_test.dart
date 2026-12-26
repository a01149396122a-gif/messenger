import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// نص لسه بيتكوّن في الـIME: الضغط على «إرسال» كان بيرجع في سكوت — لا
/// فقاعة ولا خطأ ولا حتى مسح للنص. دلوقتي بيثبّت التركيب ويبعت النص الكامل.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('إرسال ونص الـIME بيتكوّن: الرسالة بتتبعت مش تختفي',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{'chat-1': <ChatMessage>[]},
    );

    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pumpAndSettle();
    final Finder hint = find.text('فهمت');
    if (hint.evaluate().isNotEmpty) {
      await tester.tap(hint.first);
      await tester.pumpAndSettle();
    }

    final Finder field = find.byType(TextField).last;
    await tester.tap(field);
    await tester.pumpAndSettle();

    // تركيب مفتوح: النص موجود والـcomposing لسه شغال.
    tester.testTextInput.updateEditingValue(const TextEditingValue(
      text: 'رسالة بتركيب مفتوح',
      selection: TextSelection.collapsed(offset: 18),
      composing: TextRange(start: 0, end: 18),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.send_rounded).last);
    await tester.pumpAndSettle();

    expect(find.text('رسالة بتركيب مفتوح'), findsWidgets,
        reason: 'الرسالة لازم تظهر كفقاعة، مش تضيع في سكوت');
    await tester.pump(const Duration(seconds: 91));
  });
}

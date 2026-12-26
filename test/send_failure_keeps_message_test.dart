import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// فشل إرسال حقيقي (مش شبكة): الرسالة لازم تفضل في الشات بحالة فشل مع
/// إعادة محاولة — مش تختفي.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('فشل الإرسال: الفقاعة بتفضل ظاهرة بحالة فشل',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{'chat-1': <ChatMessage>[]},
    );
    repo.sendError = StateError('الصلاحية اتلغت');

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

    await tester.enterText(find.byType(TextField).last, 'رسالة هتفشل');
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.send_rounded).last);
    await tester.pumpAndSettle();

    expect(find.text('رسالة هتفشل'), findsWidgets,
        reason: 'النص لازم يفضل في الشات مش يختفي');
    expect(find.byIcon(Icons.error_outline_rounded), findsWidgets,
        reason: 'علامة الفشل لازم تبان على الفقاعة');
    await tester.pump(const Duration(seconds: 91));
  });
}

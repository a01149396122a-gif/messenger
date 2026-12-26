import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/message_limits.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// حد الرسالة ٤٠٠٠ حرف لازم يكون مفروض على **الإدخال**، مش على الإرسال بس:
/// لصق ١٠٠٠٠ حرف كان بيدخل كله، والإرسال يتمنع، والمستخدم يمسح بإيده.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('لصق نص أطول من الحد بيتقصّر عند ٤٠٠٠', (WidgetTester tester) async {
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
    await tester.enterText(field, 'ا' * 10000);
    await tester.pumpAndSettle();

    final TextField widget = tester.widget<TextField>(field);
    final int length = widget.controller!.text.length;
    expect(length, lessThanOrEqualTo(kMaxMessageChars),
        reason: 'الإدخال نفسه لازم يتوقف عند الحد');
    expect(length, greaterThan(0),
        reason: 'اللصق بيتقصّر، مش بيترفض كله');
    await tester.pump(const Duration(seconds: 91));
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/calls/call_history_screen.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// كل بند في قائمة المحادثة لازم يعمل حاجة. البند اللي ملهوش `case` في
/// `_chatMenu` كان بيقفل القائمة ويقول «تم» وهو مش عمل حاجة.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('«سجل المكالمات» في القائمة بيفتح الشاشة', (tester) async {
    // على العرض الضيق أزرار الهيدر بتنتقل لقائمة الخيارات.
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.reset);

    final repo = FakeRepository(chats: <ChatSummary>[directChat()]);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('خيارات المحادثة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('سجل المكالمات').last);
    await tester.pumpAndSettle();

    expect(find.byType(CallHistoryScreen), findsOneWidget);
  });
}

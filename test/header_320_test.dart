import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// الهيدر على أضيق عرض (320) مع تكبير كبير: مفيش overflow، وأول ضغطة على
/// أيقونة ⋮ تفتح قائمتها مش بروفايل الطرف التاني.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpAt(WidgetTester tester, double scale) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: {
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'أهلاً'),
        ],
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final scale in <double>[1.3, 2.0]) {
    testWidgets('320 × $scale: مفيش overflow', (tester) async {
      await pumpAt(tester, scale);
      expect(tester.takeException(), isNull);
    });

    testWidgets('320 × $scale: أول ضغطة على ⋮ تفتح قائمتها', (tester) async {
      await pumpAt(tester, scale);
      final more = find.byIcon(Icons.more_vert);
      expect(more, findsOneWidget);
      await tester.tap(more);
      await tester.pumpAndSettle();
      // قائمة الخيارات فيها «خيارات المحادثة» أو عناصرها — مش شيت البروفايل.
      expect(find.text('ثبّت المحادثة'), findsWidgets);
    });
  }

  testWidgets('320: «بحث في المحادثة» موجود في قائمة ⋮', (tester) async {
    await pumpAt(tester, 1.0);
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    expect(find.text('بحث في المحادثة'), findsOneWidget);
  });
}

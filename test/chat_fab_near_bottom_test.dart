import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// زر «النزول لآخر المحادثة» بيظهر كطبقة فوق القايمة؛ ظهورُه ما يغيّرش
/// حشو القايمة ولا يحرك الرسائل.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pump(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: {
        'chat-1': <ChatMessage>[
          for (var i = 1; i <= 60; i++)
            message(id: 'm$i', chatId: 'chat-1', seq: i, content: 'M$i'),
        ],
      },
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('قريب من آخر الشات: مفيش FAB خالص', (tester) async {
    await pump(tester);
    // سكرول بسيط (أقل من 240) — آخر رسالة لسه ظاهرة.
    await tester.drag(find.byType(ListView).first, const Offset(0, 120));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('scroll-down-in')), findsNothing,
        reason: 'الـFAB ظهر وآخر رسالة لسه تحت');
  });

  testWidgets('بعيد عن آخر الشات: الـFAB overlay من غير حجز مساحة', (tester) async {
    await pump(tester);
    await tester.drag(find.byType(ListView).first, const Offset(0, 1200));
    await tester.pumpAndSettle();

    final fab = find.byKey(const ValueKey<String>('scroll-down-in'));
    expect(fab, findsOneWidget);
    final ListView list = tester.widget<ListView>(find.byType(ListView).first);
    final EdgeInsets padding = list.padding! as EdgeInsets;
    expect(padding.top, 12);
    expect(padding.bottom, 12,
        reason: 'ظهور زر النزول ما يغيّرش هندسة القايمة');
  });

  testWidgets('في آخر الشات: مفيش FAB', (tester) async {
    await pump(tester);
    await tester.drag(find.byType(ListView).first, const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('scroll-down-in')), findsNothing);
  });
}

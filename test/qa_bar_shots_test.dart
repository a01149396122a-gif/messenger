@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));
  testWidgets('الشريط ٦ أزرار بس: «تحديد» في ⋮ مش في الشريط', (tester) async {
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'الرسالة الأولى'),
        ],
      },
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
    await tester.longPress(find.text('الرسالة الأولى').first);
    await tester.pumpAndSettle();
    // الشريط: ٥ أزرار + ⋮. «تحديد» مكانها ⋮.
    expect(find.byTooltip('تحديد رسايل'), findsNothing,
        reason: '«تحديد» لازم تكون في ⋮ مش في الشريط');
    for (final String label in <String>[
      'تحويل',
      'احفظ الرسالة',
      'انسخ النص',
      'رد على الرسالة',
      'المزيد',
    ]) {
      expect(find.byTooltip(label), findsOneWidget, reason: 'ناقص: $label');
    }
    await tester.tap(find.byTooltip('المزيد'));
    await tester.pumpAndSettle();
    expect(find.text('تحديد رسايل'), findsOneWidget,
        reason: '«تحديد رسايل» لازم تبقى موجودة في ⋮');
  });

  for (final List<Object> c in <List<Object>>[
    <Object>['412', const Size(412, 915)],
    <Object>['360', const Size(360, 800)],
  ]) {
    testWidgets('bar ${c[0]}', (tester) async {
      final repo = FakeRepository(
        chats: <ChatSummary>[directChat()],
        messages: <String, List<ChatMessage>>{
          'chat-1': <ChatMessage>[
            message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'الرسالة الأولى'),
            message(id: 'm2', chatId: 'chat-1', seq: 2, senderId: 'me', content: 'ردي أنا', createdAt: DateTime.now()),
          ],
        },
      );
      tester.view.physicalSize = c[1] as Size;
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
      await tester.longPress(find.text('الرسالة الأولى').first);
      await tester.pumpAndSettle();
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/qa/bar_${c[0]}.png'));
    });
  }
}

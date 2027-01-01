// شرائح المرفقات: بتقفل بـEscape وبتقفل مع الإرسال.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
}

Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<FakeRepository> open(WidgetTester tester) async {
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'أهلاً'),
        ],
      },
    );
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(ChatScreen(
      repository: repo,
      me: repo.me,
      chat: directChat(),
    )));
    await _settle(tester);
    await tester.pump(const Duration(seconds: 6));
    await _settle(tester);
    final Finder hint = find.text('فهمت');
    if (hint.evaluate().isNotEmpty) {
      await tester.tap(hint.first);
      await _settle(tester);
    }
    return repo;
  }

  testWidgets('Escape بيقفل شرائح المرفقات', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('مرفقات').first);
    await _settle(tester);
    // ورقة المرفقات بقت ٨ عناصر بأيقونات (ب-١٤)، فأول بند بقى «مستند»
    // بدل شريحة «المعرض» النصّية.
    expect(find.byKey(const ValueKey<String>('attach-document')), findsOneWidget,
        reason: 'الورقة اتفتحت');

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await _settle(tester);
    expect(find.byKey(const ValueKey<String>('attach-document')), findsNothing,
        reason: 'Escape قفلها');
  });

  testWidgets('الإرسال بيقفل شرائح المرفقات', (tester) async {
    final FakeRepository repo = await open(tester);
    await tester.tap(find.byTooltip('مرفقات').first);
    await _settle(tester);
    expect(find.byKey(const ValueKey<String>('attach-document')), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'رسالة');
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey<String>('composer-action')));
    await _settle(tester);

    expect(find.byKey(const ValueKey<String>('attach-document')), findsNothing,
        reason: 'الورقة قفلت مع الإرسال');
    expect(repo.sent, isNotEmpty, reason: 'الرسالة اتبعتت');
  });
}

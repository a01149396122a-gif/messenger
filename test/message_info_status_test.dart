import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// تعارض «معلومات الرسالة» مع الفقاعة: الشيت كان بيقرا `localStatus` بس،
/// وده بيفضل `sent` بعد ما السيرفر يستلم، فالشيت يقول «اتبعتت» والفقاعة
/// عليها ✓✓. دلوقتي الاتنين بياخدوا نفس القيمة من `deliveryStateOf`.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeRepository repo;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(
            id: 'm2',
            chatId: 'chat-1',
            seq: 2,
            senderId: 'me',
            content: 'ردي أنا',
            createdAt: DateTime.now(),
          ),
        ],
      },
    );
  });

  Future<void> openChat(WidgetTester tester) async {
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
  }

  Future<void> openInfo(WidgetTester tester) async {
    await tester.longPress(find.text('ردي أنا').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('المزيد'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('معلومات الرسالة'));
    await tester.pumpAndSettle();
  }

  /// عدد علامات الصح المرسومة على الفقاعة (١ أو ٢).
  int tickCount(WidgetTester tester) {
    final TickMark mark = tester.widget<TickMark>(find.byType(TickMark).first);
    return mark.count;
  }

  testWidgets('السيرفر استلم بس: ✓ واحدة والشيت «اتبعتت»',
      (WidgetTester tester) async {
    repo.deliveredCeiling = 0;
    repo.readCeiling = 0;
    await openChat(tester);

    expect(tickCount(tester), 1);
    await openInfo(tester);
    expect(find.text('اتبعتت'), findsOneWidget);
  });

  testWidgets('وصلت جهاز الطرف التاني: ✓✓ رمادي والشيت «اتسلّمت»',
      (WidgetTester tester) async {
    repo.deliveredCeiling = 2;
    repo.readCeiling = 0;
    await openChat(tester);

    expect(tickCount(tester), 2);
    await openInfo(tester);
    expect(find.text('اتسلّمت'), findsOneWidget,
        reason: 'الفقاعة عليها ✓✓، فالشيت مايقولش «اتبعتت»');
    expect(find.text('اتبعتت'), findsNothing);
  });

  testWidgets('اتقرت: ✓✓ والشيت «اتقرت»', (WidgetTester tester) async {
    repo.deliveredCeiling = 2;
    repo.readCeiling = 2;
    await openChat(tester);

    expect(tickCount(tester), 2);
    await openInfo(tester);
    expect(find.text('اتقرت'), findsOneWidget);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'message_menu_test_utils.dart';

/// نافذة «حذف للجميع»: القرار لازم يتبع **ساعة السيرفر**، مش ساعة الجهاز.
///
/// قبل patch_161 الكلاينت كان بيحسب `createdAt + ٣٦٠٠` بساعة الجهاز، فساعة
/// متأخرة ساعتين كانت بتخفي البند على رسالة لسه مسموحة، وساعة مقدّمة كانت
/// بتظهره على رسالة قفلت — والسيرفر يرفض بعد الضغط.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeRepository repo;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<void> openWith(WidgetTester tester, ChatMessage msg) async {
    repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[msg],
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
    final Finder hint = find.text('فهمت');
    if (hint.evaluate().isNotEmpty) {
      await tester.tap(hint.first);
      await tester.pumpAndSettle();
    }
    await tester.longPress(find.text('النص').first);
    await tester.pumpAndSettle();
    // البنود الثقيلة (حذف للجميع / عندي) جوه قائمة ⋮.
    await tester.tap(find.byTooltip('المزيد'));
    await tester.pumpAndSettle();
  }

  testWidgets('ساعة الجهاز ورا: البند بيظهر لأن موعد السيرفر لسه مفتوح',
      (WidgetTester tester) async {
    // الرسالة من ٣٠ دقيقة، ونافذة السيرفر لسه مفتوحة ٤٧ ساعة.
    final DateTime serverNow = DateTime.now();
    await openWith(
      tester,
      message(
        id: 'm1',
        chatId: 'chat-1',
        seq: 1,
        senderId: 'me',
        content: 'النص',
        createdAt: serverNow.subtract(const Duration(minutes: 30)),
        deleteEveryoneUntil: serverNow.add(const Duration(hours: 47)),
      ),
    );

    expect(find.text('حذف للجميع'), findsOneWidget,
        reason: 'الموعد من السيرفر لسه مفتوح، فالبند لازم يظهر');
    await tester.pump(const Duration(seconds: 91));
  });

  testWidgets('ساعة الجهاز مقدّمة: البند بيختفي لأن موعد السيرفر قفل',
      (WidgetTester tester) async {
    final DateTime serverNow = DateTime.now();
    await openWith(
      tester,
      message(
        id: 'm1',
        chatId: 'chat-1',
        seq: 1,
        senderId: 'me',
        content: 'النص',
        // «من دقيقة» بساعة الجهاز، لكن السيرفر بيقول النافذة قفلت.
        createdAt: serverNow.subtract(const Duration(minutes: 1)),
        deleteEveryoneUntil: serverNow.subtract(const Duration(hours: 1)),
      ),
    );

    expect(find.text('حذف للجميع'), findsNothing,
        reason: 'السيرفر قفل النافذة: البند يختفي بدل ما يفشل بعد الضغط');
    expect(find.text('حذف عندي'), findsOneWidget);
    await tester.pump(const Duration(seconds: 91));
  });
}

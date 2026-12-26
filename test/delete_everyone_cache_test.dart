// «حذف للجميع» لازم يعلّم الكاش كمان، مش الليستة في الذاكرة بس.
//
// «حذف عندي» كان بيسجّل الرسالة في طقم المخفي ([_store.addHidden])،
// «حذف للجميع» لأ: الرسالة كانت تختفي من الشات وترجع تبان أول ما الشات
// يتفتح من اللقطة المخزّنة. الاختبار بيقرا التخزين نفسه بعد الحذف.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/local_message_store.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeRepository repo;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    LocalMessageStore.currentUser = 'me';
    repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'الرسالة الأولى'),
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

  testWidgets('حذف للجميع بيكتب الرسالة في مخفي الكاش', (WidgetTester tester) async {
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

    // حذف للجميع لرسالتي أنا.
    await tester.longPress(find.text('ردي أنا').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.delete_sweep_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حذف للجميع'));
    await tester.pumpAndSettle();

    // مهلة التراجع ٦ ثواني، وبعدها نداء السيرفر.
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    expect(
      repo.calls.where((String c) => c.startsWith('delete')),
      isNotEmpty,
      reason: 'السيرفر اتنادى فعلًا',
    );

    // **المهم:** الرسالة اتسجلت في مخفي الكاش.
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? hidden =
        prefs.getString('hidden_v1_${LocalMessageStore.currentUser}_chat-1');
    expect(hidden, isNotNull,
        reason: 'مخفي الكاش لازم يتكتب بعد حذف للجميع');
    expect(hidden, contains('m2'),
        reason: 'الرسالة المحذوفة لازم تتفلتر من الكاش عند الفتح الجاي');
  });
}

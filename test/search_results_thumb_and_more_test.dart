import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/search_messages_sheet.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// ورقة «كل النتايج»: مصغّرة لنتايج الصور، وزرار «حمّل نتايج أكتر» ظاهر
/// فوق الكيبورد.
ChatMessage _msg(String id, int seq, String body, {String type = 'text'}) =>
    ChatMessage(
      id: id,
      chatId: 'chat-1',
      seq: seq,
      senderId: 'friend',
      content: body,
      type: type,
      createdAt: DateTime(2026, 12, 22, 10, seq % 60),
      metadata: type == 'image'
          ? <String, dynamic>{
              'path': 'chat-1/$id.jpg',
              'thumb': 'chat-1/${id}_thumb.jpg',
            }
          : null,
    );

Future<void> _open(
  WidgetTester tester,
  FakeRepository repo, {
  required List<ChatMessage> messages,
  double keyboard = 0,
}) async {
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          viewInsets: EdgeInsets.only(bottom: keyboard),
        ),
        child: Directionality(
          textDirection: TextDirection.rtl,
          // SingleChildScrollView = الشيت مش محصور في ارتفاع الشاشة، زي
          // showModalBottomSheet بـisScrollControlled. من غيرها الـSizedBox
          // بيتقصّر على الشاشة والعيب مش بيبان.
          child: SingleChildScrollView(child: child ?? const SizedBox.shrink()),
        ),
      ),
      home: Scaffold(
        body: SearchMessagesSheet(
          repository: repo,
          chatId: 'chat-1',
          localMessages: messages,
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('نتيجة صورة في «كل النتايج» ليها مصغّرة مش سطر نص بس',
      (tester) async {
    final image = _msg('m1', 1, 'صورة من الرحلة', type: 'image');
    final repo = FakeRepository(
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[image],
      },
    );
    await _open(tester, repo, messages: <ChatMessage>[image]);

    await tester.enterText(find.byType(TextField), 'الرحلة');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();

    expect(
      find.byKey(const ValueKey<String>('search-thumb-m1')),
      findsOneWidget,
      reason: 'صف الصورة لازم يعرض مصغّرة',
    );
  });

  testWidgets('«حمّل نتايج أكتر» ظاهر فوق الكيبورد وبيجيب صفحة تانية',
      (tester) async {
    final messages = <ChatMessage>[
      for (int i = 1; i <= 50; i++) _msg('m$i', i, 'تقرير رقم $i'),
    ];
    final repo = FakeRepository(
      messages: <String, List<ChatMessage>>{'chat-1': messages},
    );
    await _open(
      tester,
      repo,
      messages: messages,
      keyboard: 300,
    );

    await tester.enterText(find.byType(TextField), 'تقرير');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();

    final button = find.text('حمّل نتايج أكتر');
    expect(button, findsOneWidget, reason: 'صفحة كاملة = فيه احتمال نتايج بعدها');

    // الكيبورد بيغطي آخر ٣٠٠ من ٨٠٠، فالزرار لازم يبقى فوقيهم.
    expect(
      tester.getRect(button).bottom,
      lessThanOrEqualTo(501),
      reason: 'الزرار ما يقعش تحت الكيبورد',
    );

    final before =
        repo.calls.where((String c) => c.startsWith('searchMessages:')).length;
    await tester.tap(button);
    await tester.pump();
    await tester.pump();

    final after =
        repo.calls.where((String c) => c.startsWith('searchMessages:')).length;
    expect(after, greaterThan(before), reason: 'الدوسة بتطلب صفحة أكبر فعلًا');
  });
}

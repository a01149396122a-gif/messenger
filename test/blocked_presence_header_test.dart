// «متصل الآن» في هيدر المحادثة كان جاي من قناة presence بتتبعت من العميل
// (`_liveOnline`)، واللي مش بتعرف حاجة عن الحظر. `chat_presence` على السيرفر
// بتحجب آخر ظهور عن المحظور في أي اتجاه — فالسيرفر بيرجّع null. البوابة
// الجديدة: مفيش «متصل الآن» لو آخر ظهور محجوب أو أنا حاظر.
import 'package:flutter/material.dart';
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

Future<FakeRepository> _open(
  WidgetTester tester,
  ChatSummary chat, {
  DateTime? peerLastSeen,
}) async {
  final FakeRepository repo = FakeRepository(
    chats: <ChatSummary>[chat],
    messages: <String, List<ChatMessage>>{
      chat.id: <ChatMessage>[
        message(id: 'm1', chatId: chat.id, seq: 1, content: 'أهلاً'),
      ],
    },
  );
  // آخر ظهور قبل الفتح: أول سؤال للسيرفر بيحصل أثناء التركيب.
  repo.lastSeen[chat.otherUid(repo.me.id)!] = peerLastSeen;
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
    home: ChatScreen(repository: repo, me: repo.me, chat: chat),
  ));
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('آخر ظهور محجوب من السيرفر: مفيش «متصل الآن»',
      (WidgetTester tester) async {
    final ChatSummary chat = directChat();
    final FakeRepository repo = await _open(tester, chat);
    final String peer = chat.otherUid(repo.me.id)!;
    // السيرفر بيرجّع null (حظر أو إعداد خصوصية)، بس قناة الـpresence
    // الخام بتقول إنه متصل.
    repo.lastSeen[peer] = null;
    repo.presenceOf(chat.id).emit(<String>[peer]);
    await _settle(tester);

    expect(find.text('متصل الآن'), findsNothing,
        reason: '«متصل الآن» بان رغم إن السيرفر حجب آخر ظهوره');
    // ومش بس ما بنعرضش: ما بنبعتش وجودنا كمان.
    expect(repo.presenceOf(chat.id).announce, isFalse,
        reason: 'وجودنا لسه بيتبعت لطرف مايشوفش حضورنا');
  });

  testWidgets('آخر ظهور مسموح: «متصل الآن» بيبان', (WidgetTester tester) async {
    final ChatSummary chat = directChat();
    final FakeRepository repo =
        await _open(tester, chat, peerLastSeen: DateTime.now());
    final String peer = chat.otherUid(repo.me.id)!;
    repo.presenceOf(chat.id).emit(<String>[peer]);
    await _settle(tester);

    expect(find.text('متصل الآن'), findsWidgets);
  });
}

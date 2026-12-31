// P1-5 (تكملة): بوابة «فيه ميديا منتهية» في `_displayKeyNow`.
//
// `_displayKeyNow` بتحسب `second` بس لما فيه رسالة عندها `expiresAt`. البوابة
// دي لازم تتأكد من الاتجاهين، وإلا تبقى بوابة بتكدب: لو رجّعت `false` دايمًا
// العدّاد مش هيظهر في الشات اللي فيه ميديا منتهية (سلوك المستخدم بيتغيّر)،
// ولو رجّعت `true` دايمًا مفيش أي مكسب.
//
// القياس: `debugDisplayBuilds` = عدد مرات `_computeDisplay` (لفّة على كل
// الرسايل). بنحرّك `WallClock` بإيدنا ثانية كل فريم عشان الثانية تتغيّر زي
// ما بتتغيّر في الجهاز.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/wall_clock.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

// لازم يبقى قريب من ساعة الجهاز الحقيقية: `WallClock` بيقارن العدّاد بساعة
// النظام، وقفزة أكبر من دقيقتين بتتجاهل (فالثانية ما كانتش هتتغيّر في التست).
final DateTime _base = DateTime.now();

ChatMessage _msg(int seq, {DateTime? expiresAt}) => ChatMessage(
      id: 'm$seq',
      chatId: 'chat-1',
      seq: seq,
      senderId: seq.isEven ? 'me' : 'friend',
      content: 'رسالة رقم $seq',
      createdAt: _base.add(Duration(minutes: seq)),
      expiresAt: expiresAt,
    );

/// بيسكرول ١٢ فريم والساعة بتتقدّم ثانية كل فريم، ويرجّع عدد حساب القايمة.
Future<int> _scrollWithClock(WidgetTester tester,
    {required bool withExpiring}) async {
  int fakeSeconds = 0;
  WallClock.wallSource = () => _base.add(Duration(seconds: fakeSeconds));

  final List<ChatMessage> messages = <ChatMessage>[
    for (int i = 1; i <= 30; i++)
      _msg(
        i,
        // رسالة واحدة بميديا منتهية بعد ساعة: موجودة، مؤقتها شغال.
        expiresAt: withExpiring && i == 30
            ? _base.add(const Duration(hours: 1))
            : null,
      ),
  ];
  final FakeRepository repo = FakeRepository(
    chats: <ChatSummary>[directChat()],
    messages: <String, List<ChatMessage>>{'chat-1': messages},
  );

  Widget app() => MaterialApp(
        theme: AppTheme.dark(),
        home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
      );

  await tester.pumpWidget(app());
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));

  ChatScreen.debugDisplayBuilds = 0;
  // كل فريم: ثانية عدّت على الساعة + إعادة بناء حقيقية للشاشة (بنسلّم نفس
  // الودجت من جديد، فالحالة بتفضل والبناء بيتنفّذ). السحب لوحده مابيعملش
  // build، فكان هيقيس «مفيش build» مش «المفتاح اتكسر».
  for (int i = 0; i < 12; i++) {
    fakeSeconds += 1;
    await tester.pumpWidget(app());
    await tester.pump();
  }
  return ChatScreen.debugDisplayBuilds;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));
  tearDown(() => WallClock.wallSource = DateTime.now);

  testWidgets('من غير ميديا منتهية: السكرول مابيعيدش حساب القايمة',
      (WidgetTester tester) async {
    final int builds = await _scrollWithClock(tester, withExpiring: false);
    expect(
      builds,
      0,
      reason: 'حساب القايمة اتعمل $builds مرة في ١٢ فريم من غير ميديا منتهية',
    );
  });

  testWidgets('مع ميديا منتهية: العدّاد لسه بيشتغل (البوابة بتفتح)',
      (WidgetTester tester) async {
    final int builds = await _scrollWithClock(tester, withExpiring: true);
    expect(
      builds,
      greaterThan(0),
      reason: 'البوابة قفلت المفتاح في شات فيه رسالة بميديا منتهية — '
          'العدّاد مش هيتحدّث، وده تغيير سلوك',
    );
  });
}

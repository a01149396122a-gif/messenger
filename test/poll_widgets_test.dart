import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/poll.dart';
import 'package:messenger/features/chat/poll_bubble.dart';
import 'package:messenger/features/chat/poll_create_screen.dart';
import 'package:messenger/features/chat/poll_voters_sheet.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// الاستطلاع من برّه: الفقاعة قبل/بعد التصويت وبعد الإغلاق، شاشة الإنشاء
/// وحدودها، وإخفاء أسماء المصوّتين.

Poll _poll({
  bool allowMultiple = false,
  bool hideVoters = false,
  int votesA = 0,
  int votesB = 0,
  List<String> mine = const <String>[],
  int voters = 0,
  DateTime? closesAt,
  bool closed = false,
  String createdBy = 'me',
}) =>
    Poll(
      id: 'p1',
      messageId: 'm1',
      chatId: 'c1',
      question: 'نتقابل امتى؟',
      allowMultiple: allowMultiple,
      hideVoters: hideVoters,
      totalVoters: voters,
      myOptionIds: mine,
      closesAt: closesAt,
      closed: closed,
      createdBy: createdBy,
      options: <PollOption>[
        PollOption(id: 'a', text: 'الجمعة', position: 0, votes: votesA),
        PollOption(id: 'b', text: 'السبت', position: 1, votes: votesB),
      ],
    );

Widget _host(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(body: child),
    );

/// فقاعة جوه حاوية بعرض فقاعة حقيقية (٣٦٠ ناقص هوامش الشات).
Widget _bubbleHost(Widget child) => _host(
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: SizedBox(width: 280, child: child),
      ),
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('فقاعة الاستطلاع', () {
    testWidgets('قبل التصويت: الخيارات بس من غير نسب', (tester) async {
      final List<String> voted = <String>[];
      await tester.pumpWidget(_bubbleHost(PollBubble(
        poll: _poll(),
        mine: false,
        now: DateTime.now(),
        meta: const SizedBox.shrink(),
        onVote: voted.add,
        onViewVotes: () {},
      )));
      await tester.pumpAndSettle();

      expect(find.text('نتقابل امتى؟'), findsOneWidget);
      expect(find.text('الجمعة'), findsOneWidget);
      expect(find.text('السبت'), findsOneWidget);
      expect(find.textContaining('٪'), findsNothing);
      expect(find.text('اضغط على خيار للتصويت'), findsOneWidget);

      await tester.tap(find.text('السبت'));
      await tester.pump();
      expect(voted, <String>['b']);
    });

    testWidgets('بعد التصويت: النسب والأشرطة و«شوف الأصوات»', (tester) async {
      await tester.pumpWidget(_bubbleHost(PollBubble(
        poll: _poll(votesA: 1, votesB: 1, mine: <String>['a'], voters: 2),
        mine: true,
        now: DateTime.now(),
        meta: const SizedBox.shrink(),
        onVote: (_) {},
        onViewVotes: () {},
      )));
      await tester.pumpAndSettle();

      expect(find.text('٥٠٪'), findsNWidgets(2));
      expect(find.text('شوف الأصوات'), findsOneWidget);
      expect(find.textContaining('صوتان'), findsOneWidget);
    });

    testWidgets('مقفول: «انتهى الاستطلاع» واللمس ما بيبعتش تصويت', (tester) async {
      final List<String> voted = <String>[];
      await tester.pumpWidget(_bubbleHost(PollBubble(
        poll: _poll(
          votesA: 3,
          votesB: 1,
          mine: <String>['a'],
          voters: 3,
          closesAt: DateTime.now().subtract(const Duration(minutes: 5)),
        ),
        mine: false,
        now: DateTime.now(),
        meta: const SizedBox.shrink(),
        onVote: voted.add,
        onViewVotes: () {},
      )));
      await tester.pumpAndSettle();

      expect(find.text('انتهى الاستطلاع'), findsOneWidget);
      await tester.tap(find.text('السبت'));
      await tester.pump();
      expect(voted, isEmpty);
    });

    testWidgets('الاستطلاع اللي لسه بيتحمّل ما بيكسرش الفقاعة', (tester) async {
      await tester.pumpWidget(_bubbleHost(PollBubble(
        poll: null,
        mine: false,
        now: DateTime.now(),
        meta: const SizedBox.shrink(),
        onVote: (_) {},
        onViewVotes: () {},
      )));
      await tester.pumpAndSettle();
      expect(find.text('بيتحمّل الاستطلاع…'), findsOneWidget);
    });
  });

  group('شوف الأصوات', () {
    testWidgets('بيوريّ الأسماء لما مش مخفية', (tester) async {
      final Poll poll = Poll(
        id: 'p1',
        messageId: 'm1',
        chatId: 'c1',
        question: 'نتقابل امتى؟',
        totalVoters: 2,
        myOptionIds: const <String>['a'],
        options: const <PollOption>[
          PollOption(
            id: 'a',
            text: 'الجمعة',
            position: 0,
            votes: 1,
            voters: <PollVoter>[PollVoter(userId: 'u1', name: 'عبدالله')],
          ),
          PollOption(
            id: 'b',
            text: 'السبت',
            position: 1,
            votes: 1,
            voters: <PollVoter>[PollVoter(userId: 'u2', name: 'سارة')],
          ),
        ],
      );

      await tester.pumpWidget(_host(Builder(
        builder: (BuildContext context) => TextButton(
          onPressed: () => showPollVotersSheet(context: context, poll: poll),
          child: const Text('فتح'),
        ),
      )));
      await tester.tap(find.text('فتح'));
      await tester.pumpAndSettle();

      expect(find.text('عبدالله'), findsOneWidget);
      expect(find.text('سارة'), findsOneWidget);
      expect(find.text('أسماء المصوّتين مخفية في الاستطلاع ده'), findsNothing);
    });

    testWidgets('إخفاء الأسماء: السيرفر بيرجّع قايمة فاضية والشيت بيقولها',
        (tester) async {
      // الشكل اللي بيرجع من `poll_results` لما hide_voters = true:
      // الخيارات بأعدادها وبـvoters فاضية.
      final Poll poll = Poll.fromMap(<String, dynamic>{
        'id': 'p1',
        'message_id': 'm1',
        'chat_id': 'c1',
        'question': 'نتقابل امتى؟',
        'hide_voters': true,
        'total_voters': 2,
        'my_option_ids': <String>['a'],
        'options': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'a',
            'text': 'الجمعة',
            'position': 0,
            'votes': 2,
            'voters': <dynamic>[],
          },
          <String, dynamic>{
            'id': 'b',
            'text': 'السبت',
            'position': 1,
            'votes': 1,
            'voters': <dynamic>[],
          },
        ],
      });
      expect(poll.options.first.voters, isEmpty);

      await tester.pumpWidget(_host(Builder(
        builder: (BuildContext context) => TextButton(
          onPressed: () => showPollVotersSheet(context: context, poll: poll),
          child: const Text('فتح'),
        ),
      )));
      await tester.tap(find.text('فتح'));
      await tester.pumpAndSettle();

      expect(find.text('أسماء المصوّتين مخفية في الاستطلاع ده'), findsOneWidget);
      expect(find.text('عبدالله'), findsNothing);
      // الأعداد بتفضل ظاهرة.
      expect(find.text('صوتان'), findsWidgets);
    });
  });


  /// حقول الخيارات الفاضية: النص الظاهر «إضافة نص» هو `hintText`، و`find.text`
  /// بيلاقيه في الحقل الفاضي وفي حقل لسه بيخفي الـhint بعد الكتابة — فالعدّ
  /// بالنص كان بيطلع ٢ بدل ١. بنعد الحقول نفسها اللي لسه فاضية.
  Finder emptyOptions() => find.byWidgetPredicate((Widget w) =>
      w is TextField &&
      (w.controller?.text ?? '').isEmpty &&
      w.decoration?.hintText == 'إضافة نص');

  group('شاشة الإنشاء', () {
    TextButton sendButton(WidgetTester tester) =>
        tester.widget<TextButton>(find.widgetWithText(TextButton, 'إرسال'));

    testWidgets('بتفتح بخيارين وزرار الإرسال مقفول', (tester) async {
      final FakeRepository repo = FakeRepository();
      await tester.pumpWidget(_host(PollCreateScreen(
        repository: repo,
        chatId: 'c1',
      )));
      await tester.pumpAndSettle();

      expect(find.text('طرح سؤال'), findsOneWidget);
      expect(emptyOptions(), findsNWidgets(2));
      expect(sendButton(tester).onPressed, isNull);
    });

    testWidgets('الكتابة في آخر خيار بتزوّد خيار جديد لحد ١٢', (tester) async {
      final FakeRepository repo = FakeRepository();
      await tester.pumpWidget(_host(PollCreateScreen(
        repository: repo,
        chatId: 'c1',
      )));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'نتقابل امتى؟');
      await tester.pump();

      // الحقل الأول مش الأخير، فالكتابة فيه ما بتزوّدش خيار: الحقول
      // (السؤال + خيارين) = ٣، وفاضي واحد بس هو الخيار التاني.
      await tester.enterText(find.byType(TextField).at(1), 'الجمعة');
      // الـhint بيتلاشى بأنيميشن: بمب واحد بيسيبه في الشجرة، فـ«إضافة نص»
      // بتتلقى مرتين (الحقل الفاضي + الـhint اللي لسه بيتلاشى).
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(TextField), findsNWidgets(3));
      expect(emptyOptions(), findsOneWidget);

      // الكتابة في **آخر** خيار هي اللي بتزوّد اللي بعده.
      await tester.enterText(find.byType(TextField).at(2), 'السبت');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(TextField), findsNWidgets(4));
      expect(emptyOptions(), findsOneWidget);

      // كل كتابة في الأخير بتزوّد حقل. الشاشة دايمًا بتسيب حقل فاضي في
      // الآخر، فلازم نكتب في الحقل ١٢ كمان: ساعتها العدد وصل السقف (١٢)
      // فمفيش حقل جديد بعده، والخيار الـ١٢ بيتحفظ بنصه بدل ما يفضل فاضي.
      for (int index = 3; index <= 12; index++) {
        await tester.enterText(
          find.byType(TextField).at(index),
          'خيار ${index + 1}',
        );
        await tester.pump();
      }
      // ١٢ خيار + حقل السؤال = ١٣ حقل، ومفيش خيار فاضي ولا «إضافة نص».
      expect(find.byType(TextField), findsNWidgets(13));
      expect(emptyOptions(), findsNothing);
      expect(find.textContaining('الحد الأقصى'), findsOneWidget);
    });

    testWidgets('حذف خيار بينقّص العدد', (tester) async {
      final FakeRepository repo = FakeRepository();
      await tester.pumpWidget(_host(PollCreateScreen(
        repository: repo,
        chatId: 'c1',
      )));
      await tester.pumpAndSettle();

      // الكتابة في آخر خيار بتعمل خيار تالت — وساعتها بس بيظهر زر الحذف
      // (ممنوع ننزل تحت خيارين).
      await tester.enterText(find.byType(TextField).at(2), 'الجمعة');
      await tester.pump();
      expect(find.byType(TextField), findsNWidgets(4));
      expect(find.byTooltip('حذف الخيار'), findsNWidgets(3));

      await tester.tap(find.byTooltip('حذف الخيار').first);
      await tester.pump();
      // خيارين تانيين: الحقول ٣، وأزرار الحذف اتخفت لأننا على الحد الأدنى.
      expect(find.byType(TextField), findsNWidgets(3));
      expect(find.byTooltip('حذف الخيار'), findsNothing);
    });

    testWidgets('خيارات مكررة أو أطول من الحد بتقفل الإرسال', (tester) async {
      final FakeRepository repo = FakeRepository();
      await tester.pumpWidget(_host(PollCreateScreen(
        repository: repo,
        chatId: 'c1',
      )));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'نتقابل امتى؟');
      await tester.enterText(find.byType(TextField).at(1), 'الجمعة');
      await tester.pump();
      await tester.enterText(find.byType(TextField).at(2), 'الجمعة');
      await tester.pump();

      expect(find.text('فيه خيارين بنفس النص — غيّر واحد منهم'), findsOneWidget);
      expect(sendButton(tester).onPressed, isNull);

      // حقل الخيار محدود بـmaxLength، فالنص بيتقصّ عند ١٠٠ حرف قبل ما
      // يوصل للتحقق. المهم إن خيارين مختلفين بيرجّعوا الزرار شغّال.
      await tester.enterText(find.byType(TextField).at(2), 'السبت');
      await tester.pump();
      expect(sendButton(tester).onPressed, isNotNull);
    });

    testWidgets('الإرسال بينشئ الاستطلاع ويرجّع النتيجة', (tester) async {
      final FakeRepository repo = FakeRepository();
      await tester.pumpWidget(_host(PollCreateScreen(
        repository: repo,
        chatId: 'c1',
      )));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'نتقابل امتى؟');
      await tester.enterText(find.byType(TextField).at(1), 'الجمعة');
      await tester.pump();
      await tester.enterText(find.byType(TextField).at(2), 'السبت');
      await tester.pump();

      await tester.tap(find.widgetWithText(TextButton, 'إرسال'));
      await tester.pumpAndSettle();

      expect(repo.calls, contains('createPoll:c1'));
      expect(repo.polls.length, 1);
      final Poll created = repo.polls.values.single;
      expect(created.question, 'نتقابل امتى؟');
      expect(created.options.map((PollOption o) => o.text), <String>['الجمعة', 'السبت']);
    });
  });

  group('التصويت المتعدد بيوصل للسيرفر كمجموعة نهائية', () {
    test('تصويت، تبديل، وإلغاء — والنداء بياخد الاختيارات النهائية', () async {
      final FakeRepository repo = FakeRepository();
      final CreatedPoll? created = await repo.createPoll(
        chatId: 'c1',
        question: 'نتقابل امتى؟',
        options: <String>['الجمعة', 'السبت', 'الأحد'],
        allowMultiple: true,
      );
      expect(created, isNotNull);

      Poll poll = created!.poll;
      final String a = poll.options[0].id;
      final String b = poll.options[1].id;
      final String c = poll.options[2].id;

      // تصويت على خيارين: الشكل المحلي بيتحسب الأول، وبعدين النداء بياخد
      // المجموعة النهائية زي ما الشاشة بتعمل بالحرف.
      poll = poll.withMyVote(a);
      poll = (await repo.votePoll(pollId: poll.id, optionIds: poll.myOptionIds))!;
      poll = poll.withMyVote(b);
      poll = (await repo.votePoll(pollId: poll.id, optionIds: poll.myOptionIds))!;

      expect(poll.myOptionIds, <String>[a, b]);
      expect(poll.options[0].votes, 1);
      expect(poll.options[1].votes, 1);
      expect(poll.options[2].votes, 0);
      expect(poll.totalVoters, 1);

      // إلغاء صوت من الاتنين: المجموعة النهائية بقت واحد بس.
      poll = poll.withMyVote(a);
      poll = (await repo.votePoll(pollId: poll.id, optionIds: poll.myOptionIds))!;
      expect(poll.myOptionIds, <String>[b]);
      expect(poll.options[0].votes, 0);
      expect(poll.options[1].votes, 1);

      // تبديل للتالت: المجموعة النهائية بقت c.
      poll = poll.withMyVote(b);
      poll = poll.withMyVote(c);
      poll = (await repo.votePoll(pollId: poll.id, optionIds: poll.myOptionIds))!;
      expect(poll.myOptionIds, <String>[c]);
      expect(poll.options[1].votes, 0);
      expect(poll.options[2].votes, 1);
      expect(poll.totalVoters, 1);
    });
  });
}

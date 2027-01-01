import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/poll.dart';
import 'package:messenger/features/chat/poll_bubble.dart';

/// منطق الاستطلاع اللي بيشتغل قبل ما السيرفر يرد، وصيغ النصوص العربية.
///
/// الهدف: الشكل اللي المستخدم بيشوفه في نفس الفريم يطابق قاعدة السيرفر
/// (patch_172): خيار واحد في الاستطلاع الفردي، تبديل في المتعدد، والنسبة
/// من إجمالي الأصوات.
Poll _poll({
  bool allowMultiple = false,
  int votesA = 0,
  int votesB = 0,
  List<String> mine = const <String>[],
  int voters = 0,
  DateTime? closesAt,
}) =>
    Poll(
      id: 'p1',
      messageId: 'm1',
      chatId: 'c1',
      question: 'نتقابل امتى؟',
      allowMultiple: allowMultiple,
      totalVoters: voters,
      myOptionIds: mine,
      closesAt: closesAt,
      options: <PollOption>[
        PollOption(id: 'a', text: 'الجمعة', position: 0, votes: votesA),
        PollOption(id: 'b', text: 'السبت', position: 1, votes: votesB),
      ],
    );

void main() {
  group('Poll.fromMap', () {
    test('بيقرا الخيارات وأصواتي ووقت الإغلاق', () {
      final Poll poll = Poll.fromMap(<String, dynamic>{
        'id': 'p1',
        'message_id': 'm1',
        'chat_id': 'c1',
        'question': 'نتقابل امتى؟',
        'allow_multiple': true,
        'hide_voters': true,
        'total_voters': 2,
        'my_option_ids': <String>['b'],
        'closes_at': '2027-01-01T10:00:00Z',
        'options': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'a',
            'text': 'الجمعة',
            'position': 0,
            'votes': 1,
            'voters': <Map<String, dynamic>>[
              <String, dynamic>{'user_id': 'u2', 'name': 'سارة'},
            ],
          },
          <String, dynamic>{
            'id': 'b',
            'text': 'السبت',
            'position': 1,
            'votes': 1,
            'voters': <Map<String, dynamic>>[],
          },
        ],
      });

      expect(poll.allowMultiple, isTrue);
      expect(poll.hideVoters, isTrue);
      expect(poll.totalVoters, 2);
      expect(poll.myOptionIds, <String>['b']);
      expect(poll.isMine('b'), isTrue);
      expect(poll.isMine('a'), isFalse);
      expect(poll.totalVotes, 2);
      expect(poll.sortedOptions.map((PollOption o) => o.id), <String>['a', 'b']);
      expect(poll.options.first.voters.single.name, 'سارة');
      expect(poll.closesAt, isNotNull);
    });

    test('خيارات ناقصة أو شكل غريب ما بيكسرش الشاشة', () {
      final Poll poll = Poll.fromMap(<String, dynamic>{'id': 'p1'});
      expect(poll.options, isEmpty);
      expect(poll.myOptionIds, isEmpty);
      expect(poll.totalVotes, 0);
      expect(poll.hasVotes, isFalse);
      expect(poll.iVoted, isFalse);
    });
  });

  group('النسبة', () {
    test('من إجمالي الأصوات مش من عدد المصوّتين', () {
      final Poll poll = _poll(votesA: 2, votesB: 1, voters: 2);
      expect(poll.totalVotes, 3);
      expect(poll.percentFor(poll.options[0]), 67);
      expect(poll.percentFor(poll.options[1]), 33);
    });

    test('مفيش أصوات = صفر مش قسمة على صفر', () {
      final Poll poll = _poll();
      expect(poll.percentFor(poll.options[0]), 0);
    });
  });

  group('withMyVote — خيار واحد', () {
    test('أول تصويت بيزوّد صوت ومصوّت واحد', () {
      final Poll poll = _poll().withMyVote('a');
      expect(poll.myOptionIds, <String>['a']);
      expect(poll.options[0].votes, 1);
      expect(poll.totalVoters, 1);
    });

    test('التبديل بينقل الصوت ومش بيزوّد المصوّتين', () {
      final Poll after = _poll().withMyVote('a').withMyVote('b');
      expect(after.myOptionIds, <String>['b']);
      expect(after.options[0].votes, 0);
      expect(after.options[1].votes, 1);
      expect(after.totalVoters, 1);
    });

    test('الضغط على المختار بيشيل الصوت', () {
      final Poll after = _poll().withMyVote('a').withMyVote('a');
      expect(after.myOptionIds, isEmpty);
      expect(after.options[0].votes, 0);
      expect(after.totalVoters, 0);
    });

    test('النسخة الأصلية ما بتتغيّرش (الرجوع عند فشل الشبكة)', () {
      final Poll original = _poll(votesA: 1, votesB: 1, voters: 2);
      original.withMyVote('a');
      expect(original.myOptionIds, isEmpty);
      expect(original.options[0].votes, 1);
    });
  });

  group('withMyVote — إجابات متعددة', () {
    test('خيارين مع بعض ومصوّت واحد', () {
      final Poll poll = _poll(allowMultiple: true)
          .withMyVote('a')
          .withMyVote('b');
      expect(poll.myOptionIds, <String>['a', 'b']);
      expect(poll.options[0].votes, 1);
      expect(poll.options[1].votes, 1);
      expect(poll.totalVoters, 1);
    });

    test('إلغاء واحد بيسيب التاني', () {
      final Poll poll = _poll(allowMultiple: true)
          .withMyVote('a')
          .withMyVote('b')
          .withMyVote('a');
      expect(poll.myOptionIds, <String>['b']);
      expect(poll.options[0].votes, 0);
      expect(poll.options[1].votes, 1);
      expect(poll.totalVoters, 1);
    });
  });

  group('الإغلاق', () {
    test('وقت الانتهاء اللي عدّى بيقفل الاستطلاع', () {
      final Poll poll = _poll(
        closesAt: DateTime.now().subtract(const Duration(minutes: 1)),
      );
      expect(poll.isClosedAt(DateTime.now()), isTrue);
    });

    test('وقت الانتهاء اللي جاي ما بيقفلش', () {
      final Poll poll = _poll(
        closesAt: DateTime.now().add(const Duration(hours: 1)),
      );
      expect(poll.isClosedAt(DateTime.now()), isFalse);
    });

    test('من غير وقت انتهاء بيفضل مفتوح', () {
      expect(_poll().isClosedAt(DateTime.now()), isFalse);
    });
  });

  group('نصوص الأعداد', () {
    test('الأصوات', () {
      expect(pollVotesLabel(0), 'مفيش أصوات');
      expect(pollVotesLabel(1), 'صوت واحد');
      expect(pollVotesLabel(2), 'صوتان');
      expect(pollVotesLabel(3), '٣ أصوات');
      expect(pollVotesLabel(11), '١١ صوت');
    });

    test('المصوّتون', () {
      expect(pollVotersLabel(0), 'مفيش مشاركين');
      expect(pollVotersLabel(1), 'مشارك واحد');
      expect(pollVotersLabel(2), 'مشاركان');
      expect(pollVotersLabel(5), '٥ مشاركين');
      expect(pollVotersLabel(12), '١٢ مشارك');
    });
  });
}

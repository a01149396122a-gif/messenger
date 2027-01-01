/// استطلاع الرأي: الشكل اللي بيرجع من `create_poll` / `poll_results` /
/// `poll_vote` في القاعدة (patch_172).
///
/// الموديل ده عرض بس: مفيش منطق شبكة ولا حالة شاشة. القرارات اللي بتفرّق
/// فعليًا (مين يقدر يصوّت، خيار واحد ولا كذا، الاستطلاع مقفول ولا لأ،
/// إخفاء الأسماء) بتتحسب على السيرفر، وهنا بنعرضها ونشتغل عليها.
library;

import 'message.dart';

/// مصوّت واحد على خيار.
///
/// `name` بيرجع فاضي لما الاستطلاع بيخفي الأسماء — القاعدة هي اللي بتمنع
/// إرسال الاسم أصلًا، مش الواجهة.
class PollVoter {
  const PollVoter({required this.userId, required this.name});

  final String userId;
  final String name;

  factory PollVoter.fromMap(Map<String, dynamic> map) => PollVoter(
        userId: (map['user_id'] as String?) ?? '',
        name: ((map['name'] as String?) ?? '').trim(),
      );

  Map<String, dynamic> toLocalJson() => <String, dynamic>{
        'user_id': userId,
        'name': name,
      };
}

/// خيار واحد في الاستطلاع: النص، ترتيبه، عدد أصواته، ومين صوّت له.
class PollOption {
  const PollOption({
    required this.id,
    required this.text,
    required this.position,
    required this.votes,
    this.voters = const <PollVoter>[],
  });

  final String id;
  final String text;
  final int position;
  final int votes;

  /// المصوّتون على الخيار ده (فاضية لو الأسماء مخفية أو لسه مفيش صوت).
  final List<PollVoter> voters;

  factory PollOption.fromMap(Map<String, dynamic> map) {
    final rawVoters = map['voters'];
    return PollOption(
      id: (map['id'] as String?) ?? '',
      text: (map['text'] as String?) ?? '',
      position: (map['position'] as num?)?.toInt() ?? 0,
      votes: (map['votes'] as num?)?.toInt() ?? 0,
      voters: rawVoters is List
          ? rawVoters
              .whereType<Map>()
              .map((e) => PollVoter.fromMap(Map<String, dynamic>.from(e)))
              .toList(growable: false)
          : const <PollVoter>[],
    );
  }

  PollOption copyWith({int? votes}) => PollOption(
        id: id,
        text: text,
        position: position,
        votes: votes ?? this.votes,
        voters: voters,
      );

  Map<String, dynamic> toLocalJson() => <String, dynamic>{
        'id': id,
        'text': text,
        'position': position,
        'votes': votes,
        'voters': voters.map((v) => v.toLocalJson()).toList(growable: false),
      };
}

/// استطلاع رأي واحد مربوط برسالة في المحادثة.
class Poll {
  const Poll({
    required this.id,
    required this.messageId,
    required this.chatId,
    required this.question,
    required this.options,
    this.allowMultiple = false,
    this.hideVoters = false,
    this.totalVoters = 0,
    this.myOptionIds = const <String>[],
    this.closesAt,
    this.closed = false,
    this.createdBy = '',
  });

  final String id;
  final String messageId;
  final String chatId;
  final String question;
  final List<PollOption> options;

  /// «السماح بإجابات متعددة».
  final bool allowMultiple;

  /// «إخفاء أسماء المصوّتين».
  final bool hideVoters;

  /// عدد المصوّتين (أشخاص، مش أصوات — في المتعدد الرقمين بيختلفوا).
  final int totalVoters;

  /// الخيارات اللي أنا صوّت لها دلوقتي.
  final List<String> myOptionIds;

  /// وقت الإغلاق (null = مفتوح لحد ما).
  final DateTime? closesAt;

  /// السيرفر قال إنه مقفول (وقت الإغلاق عدّى وقت القراءة).
  final bool closed;

  final String createdBy;

  /// الخيارات بترتيبها الصحيح على الشاشة.
  List<PollOption> get sortedOptions {
    final list = <PollOption>[...options];
    list.sort((a, b) => a.position.compareTo(b.position));
    return list;
  }

  /// مجموع الأصوات على كل الخيارات — ده مقام النسبة المئوية.
  int get totalVotes =>
      options.fold<int>(0, (sum, option) => sum + option.votes);

  bool get hasVotes => totalVotes > 0;

  bool get iVoted => myOptionIds.isNotEmpty;

  bool isMine(String optionId) => myOptionIds.contains(optionId);

  /// مقفول دلوقتي؟ بيجمع قرار السيرفر (`closed`) مع وقت الإغلاق المحلي،
  /// عشان الشاشة تقفل من غير ما تستنى تحديث جديد.
  bool isClosedAt(DateTime now) {
    if (closed) return true;
    final at = closesAt;
    return at != null && !at.isAfter(now);
  }

  /// نسبة الخيار من إجمالي الأصوات (عدد صحيح ٠..١٠٠).
  int percentFor(PollOption option) {
    final total = totalVotes;
    if (total <= 0) return 0;
    return ((option.votes * 100) / total).round().clamp(0, 100);
  }

  /// نتيجة الضغط على خيار، قبل ما السيرفر يرد.
  ///
  /// نفس قاعدة السيرفر: استطلاع بخيار واحد = اختيار واحد بس (والضغط على
  /// المختار بيشيله)، ومتعدد = تبديل للخيار ده لوحده. بيرجّع نسخة جديدة
  /// والأصل ما بيتغيّرش، فالرجوع عند الفشل هو مجرد استخدام القديم.
  Poll withMyVote(String optionId) {
    final bool adding = !myOptionIds.contains(optionId);
    final List<String> next;
    if (allowMultiple) {
      next = adding
          ? <String>[...myOptionIds, optionId]
          : myOptionIds.where((id) => id != optionId).toList(growable: false);
    } else {
      next = adding ? <String>[optionId] : const <String>[];
    }

    final removed = myOptionIds.where((id) => !next.contains(id)).toSet();
    final added = next.where((id) => !myOptionIds.contains(id)).toSet();

    final adjusted = <PollOption>[
      for (final option in options)
        option.copyWith(
          votes: (option.votes +
                  (added.contains(option.id) ? 1 : 0) -
                  (removed.contains(option.id) ? 1 : 0))
              .clamp(0, 1 << 30),
        ),
    ];

    // عدد المصوّتين بيتغيّر بس لما أكون مصوّت قبل كده (تبديل) أو أول مرة.
    int voters = totalVoters;
    if (added.isNotEmpty && myOptionIds.isEmpty) {
      voters += 1;
    } else if (next.isEmpty && myOptionIds.isNotEmpty) {
      voters = (voters - 1).clamp(0, 1 << 30);
    }

    return Poll(
      id: id,
      messageId: messageId,
      chatId: chatId,
      question: question,
      options: adjusted,
      allowMultiple: allowMultiple,
      hideVoters: hideVoters,
      totalVoters: voters,
      myOptionIds: next,
      closesAt: closesAt,
      closed: closed,
      createdBy: createdBy,
    );
  }

  factory Poll.fromMap(Map<String, dynamic> map) {
    final rawOptions = map['options'];
    final rawMine = map['my_option_ids'];
    final rawCloses = map['closes_at'];
    return Poll(
      id: (map['id'] as String?) ?? '',
      messageId: (map['message_id'] as String?) ?? '',
      chatId: (map['chat_id'] as String?) ?? '',
      question: (map['question'] as String?) ?? '',
      options: rawOptions is List
          ? rawOptions
              .whereType<Map>()
              .map((e) => PollOption.fromMap(Map<String, dynamic>.from(e)))
              .toList(growable: false)
          : const <PollOption>[],
      allowMultiple: map['allow_multiple'] == true,
      hideVoters: map['hide_voters'] == true,
      totalVoters: (map['total_voters'] as num?)?.toInt() ?? 0,
      myOptionIds: rawMine is List
          ? rawMine.whereType<String>().toList(growable: false)
          : const <String>[],
      closesAt: rawCloses is String ? DateTime.tryParse(rawCloses)?.toLocal() : null,
      closed: map['closed'] == true,
      createdBy: (map['created_by'] as String?) ?? '',
    );
  }

  /// نسخة محفوظة على الجهاز — نفس مفاتيح السيرفر بالحرف، عشان
  /// [Poll.fromMap] يقراها من غير مسار تاني.
  Map<String, dynamic> toLocalJson() => <String, dynamic>{
        'id': id,
        'message_id': messageId,
        'chat_id': chatId,
        'question': question,
        'allow_multiple': allowMultiple,
        'hide_voters': hideVoters,
        'total_voters': totalVoters,
        'my_option_ids': myOptionIds,
        'closes_at': closesAt?.toUtc().toIso8601String(),
        'closed': closed,
        'created_by': createdBy,
        'options': options.map((o) => o.toLocalJson()).toList(growable: false),
      };
}

/// نتيجة إنشاء استطلاع: الرسالة اللي اتعملت في المحادثة + الاستطلاع نفسه.
///
/// الرسالة كاملة (مش الـ id بس) لأن الشاشة بتحطها في مخزن المحادثة على
/// طول — من غيرها الاستطلاع مش بيبان لحد ما الصفحة تتزامن من السيرفر.
class CreatedPoll {
  const CreatedPoll({required this.message, required this.poll});

  final ChatMessage message;
  final Poll poll;
}

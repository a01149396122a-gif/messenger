import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/local_message_store.dart';
import 'package:messenger/domain/models/message.dart';

/// فك كاش الرسايل على أجزاء: أول شاشة بأحدث الرسايل، والباقي بيكمّل.
///
/// العيب اللي كان: ٢٠٠ رسالة في الكاش كانت بتتفك كلها في مهمة واحدة على
/// المين ثريد (٥٦٥–٦٥٥ مللي في القياس)، وأول فريم كان بيستناها.
Map<String, dynamic> _json(int seq) => <String, dynamic>{
      'id': 'm$seq',
      'chat_id': 'chat-1',
      'seq': seq,
      'sender_id': seq.isEven ? 'friend' : 'me',
      'content': 'رسالة $seq',
      'type': 'text',
      'created_at': DateTime(2026, 12, 20, 10, 0)
          .add(Duration(minutes: seq))
          .toIso8601String(),
      'client_msg_id': 'c$seq',
      'revision': 1000 + seq,
      'metadata': <String, dynamic>{},
    };

void main() {
  const chunk = 12;
  final raw = jsonEncode(<Map<String, dynamic>>[
    for (var i = 1; i <= 200; i++) _json(i),
  ]);

  test('نص الكاش البايظ بيرجّع null عشان الشاشة ترجع للمسار القديم', () {
    expect(LocalMessageStore.decodeItems('{مش JSON'), isNull);
    expect(LocalMessageStore.decodeItems('{"a":1}'), isNull);
    expect(LocalMessageStore.decodeItems('[]'), isEmpty);
  });

  test('العنصر البايظ ما يفشّلش باقي الكاش', () {
    expect(LocalMessageStore.decodeItem('نص مش خريطة'), isNull);
    expect(LocalMessageStore.decodeItem(<String, dynamic>{}), isNull);
    final m = LocalMessageStore.decodeItem(_json(7));
    expect(m, isNotNull);
    expect(m!.seq, 7);
  });

  test('أول دفعة هي أحدث الرسايل، والفك الكامل بيرجّع الـ٢٠٠ كلهم', () {
    final items = LocalMessageStore.decodeItems(raw);
    expect(items, isNotNull);
    expect(items!.length, 200);

    var decodeFrom = items.length - chunk;
    final first = <ChatMessage>[];
    for (var i = decodeFrom; i < items.length; i++) {
      final m = LocalMessageStore.decodeItem(items[i]);
      if (m != null) first.add(m);
    }
    first.sort((a, b) => a.seq.compareTo(b.seq));

    // أول شاشة: ١٢ رسالة بس، وكلها الأحدث (١٨٩..٢٠٠).
    expect(first.length, chunk);
    expect(first.first.seq, 189);
    expect(first.last.seq, 200);

    // الباقي: كل الـ٢٠٠ مرة واحدة، من غير تكرار ولا نقص.
    final all = <ChatMessage>[...first];
    var next = decodeFrom;
    while (next > 0) {
      final start = next - chunk > 0 ? next - chunk : 0;
      for (var i = start; i < next; i++) {
        final m = LocalMessageStore.decodeItem(items[i]);
        if (m != null) all.add(m);
      }
      next = start;
    }
    final seqs = all.map((m) => m.seq).toList()..sort();
    expect(seqs.length, 200);
    expect(seqs.toSet().length, 200);
    expect(seqs.first, 1);
    expect(seqs.last, 200);
  });
}

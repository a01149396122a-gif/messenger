import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/batch_receipts.dart';
import 'package:messenger/data/chat_repository.dart';
import 'package:messenger/data/delivery_marker.dart';

/// `_flush` في `DeliveryMarker`: كل علامة تسليم لازم تتكتب، والتقسيم مش
/// بيرمي شغل.
///
/// الخلفية: `_flush` كان بيلف على كل المحادثات في سلسلة كتابات بلا فواصل،
/// وكل `markDelivered` كتابة على القاعدة (تريجر `tg_message_seq` بيمسك صف
/// الشات لحد الـcommit) — فالسلسلة بتستنى نفسها.
///
/// flutter test test/delivery_marker_flush_test.dart

class _Repo implements ChatRepository {
  final List<String> delivered = <String>[];
  final Set<String> failFor = <String>{};

  @override
  Future<int> markDelivered({required String chatId, required int seq}) async {
    if (failFor.contains(chatId)) throw StateError('offline');
    delivered.add(chatId);
    return seq;
  }

  @override
  noSuchMethod(Invocation invocation) => throw UnimplementedError(
        '${invocation.memberName} مش مستخدم في التست',
      );
}

/// مستودع بيدعم النداء الواحد للدُفعة.
class _BatchRepo extends _Repo implements BatchReceiptsRepository {
  int batchCalls = 0;
  final List<List<String>> batches = <List<String>>[];

  @override
  Future<bool> markDeliveredBatch({
    required List<String> chatIds,
    required List<int> seqs,
  }) async {
    batchCalls++;
    batches.add(chatIds);
    delivered.addAll(chatIds);
    return true;
  }

  @override
  Future<bool> markReadBatch({
    required List<String> chatIds,
    required List<int> seqs,
  }) async =>
      true;
}

void main() {
  test('١٠٠ محادثة: كلهم اتكتبوا، ومفيش شغل ضاع', () async {
    final _Repo repo = _Repo();
    DeliveryMarker.instance.start(repository: repo, uid: 'me');
    addTearDown(DeliveryMarker.instance.stop);

    final Map<String, int> batch = <String, int>{
      for (int i = 0; i < 100; i++) 'chat-$i': i + 1,
    };
    DeliveryMarker.instance.debugQueue(batch);
    await DeliveryMarker.instance.debugFlushNow();

    expect(repo.delivered.length, 100, reason: 'مفيش علامة ضاعت');
    expect(repo.delivered.toSet(), batch.keys.toSet());
  });

  test('محادثة فشلت: الباقي بيكمّل، والفاشلة ترجع للطابور', () async {
    final _Repo repo = _Repo()..failFor.add('chat-3');
    DeliveryMarker.instance.start(repository: repo, uid: 'me');
    addTearDown(DeliveryMarker.instance.stop);

    final Map<String, int> batch = <String, int>{
      for (int i = 0; i < 50; i++) 'chat-$i': i + 1,
    };
    DeliveryMarker.instance.debugQueue(batch);
    await DeliveryMarker.instance.debugFlushNow();

    expect(repo.delivered.length, 49, reason: 'الفاشلة بس هي اللي ناقصة');
    expect(repo.delivered, isNot(contains('chat-3')));

    // المحاولة الجاية: الفاشلة لوحدها بتتبعت.
    repo.failFor.clear();
    await DeliveryMarker.instance.debugFlushNow();
    expect(repo.delivered, contains('chat-3'));
    expect(repo.delivered.length, 50);
  });

  test('التقسيم: الدفعة الواحدة مابتبعتش أكتر من flushChunk في نفس اللقطة',
      () async {
    final _Repo repo = _Repo();
    DeliveryMarker.instance.start(repository: repo, uid: 'me');
    addTearDown(DeliveryMarker.instance.stop);

    expect(DeliveryMarker.flushChunk, 20);

    final Map<String, int> batch = <String, int>{
      for (int i = 0; i < 45; i++) 'chat-$i': i + 1,
    };
    DeliveryMarker.instance.debugQueue(batch);
    await DeliveryMarker.instance.debugFlushNow();

    // ٤٥ = ٢٠ + ٢٠ + ٥: تلات دُفعات، وكلهم اتكتبوا.
    expect(repo.delivered.length, 45);
    expect(DeliveryMarker.instance.debugFlushes, 45);
  });

  test('الـrpc موجودة: ١٠٠ محادثة = ٥ نداءات (٢٠ في الدفعة)، ومفيش شغل ضاع',
      () async {
    final _BatchRepo repo = _BatchRepo();
    DeliveryMarker.instance.start(repository: repo, uid: 'me');
    addTearDown(DeliveryMarker.instance.stop);

    final Map<String, int> batch = <String, int>{
      for (int i = 0; i < 100; i++) 'chat-$i': i + 1,
    };
    DeliveryMarker.instance.debugQueue(batch);
    await DeliveryMarker.instance.debugFlushNow();

    expect(repo.batchCalls, 5, reason: '١٠٠ / ٢٠');
    expect(repo.batches.every((List<String> b) => b.length <= 20), isTrue);
    expect(repo.delivered.length, 100, reason: 'كل علامة اتكتبت');
    expect(repo.delivered.toSet(), batch.keys.toSet());
  });

  test('الـrpc مش منشورة: بيرجع للمسار القديم ومحدش بيضيع', () async {
    final _Repo repo = _Repo(); // مش بينفذ BatchReceiptsRepository
    DeliveryMarker.instance.start(repository: repo, uid: 'me');
    addTearDown(DeliveryMarker.instance.stop);

    DeliveryMarker.instance.debugQueue(<String, int>{'chat-1': 1, 'chat-2': 2});
    await DeliveryMarker.instance.debugFlushNow();

    expect(repo.delivered.length, 2);
  });
}

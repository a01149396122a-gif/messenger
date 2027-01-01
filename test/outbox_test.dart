import 'package:flutter_test/flutter_test.dart';

import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:messenger/data/media_service.dart';
import 'package:messenger/data/outbox.dart';
import 'package:messenger/data/outbox_flusher.dart';

void main() {
  test('عنصر الطابور بيرجع زي ما هو بعد التخزين، ومعاه الملف والتراجع', () {
    final item = OutboxItem(
      clientMsgId: 'c1',
      chatId: 'chat-1',
      text: 'صورة',
      createdAt: DateTime.parse('2026-12-20T10:00:00Z'),
      type: 'image',
      metadata: <String, dynamic>{'name': 'a.jpg', 'mime': 'image/jpeg', 'size': 12},
      localPath: '/tmp/x/a.jpg',
      attempts: 3,
      nextAttemptAt: DateTime.parse('2026-12-20T10:05:00Z'),
    );
    final back = OutboxItem.fromJson(item.toJson())!;
    expect(back.clientMsgId, 'c1');
    expect(back.type, 'image');
    expect(back.localPath, '/tmp/x/a.jpg');
    expect(back.attempts, 3);
    expect(back.nextAttemptAt, isNotNull);
    expect(back.metadata?['name'], 'a.jpg');
  });

  test('التراجع الأسي بيكبر ومبيقفش عند حد', () {
    expect(OutboxFlusher.backoffFor(0), const Duration(seconds: 10));
    expect(OutboxFlusher.backoffFor(1), const Duration(seconds: 20));
    expect(OutboxFlusher.backoffFor(2), const Duration(seconds: 40));
    expect(OutboxFlusher.backoffFor(20), const Duration(seconds: 600));
  });

  test('العنصر المرفوض بيتخزن ويرجع، وresetForRetry بيصفّر المحاولات', () {
    final item = OutboxItem(
      clientMsgId: 'c2',
      chatId: 'chat-1',
      text: 'hi',
      createdAt: DateTime.parse('2026-12-20T10:00:00Z'),
      attempts: 3,
      rejections: 3,
      failed: true,
    );
    final back = OutboxItem.fromJson(item.toJson())!;
    expect(back.failed, isTrue);
    expect(back.rejections, 3);

    final again = back.resetForRetry();
    expect(again.failed, isFalse);
    expect(again.rejections, 0);
    expect(again.attempts, 0);
    expect(again.clientMsgId, 'c2');
  });

  test('محاولة فاشلة بتتسجل بالوقت الجديد', () {
    final item = OutboxItem(
      clientMsgId: 'c1',
      chatId: 'chat-1',
      text: 'hi',
      createdAt: DateTime.now(),
    );
    final next = DateTime.now().add(const Duration(seconds: 40));
    final updated = item.withAttempt(attempts: 2, nextAttemptAt: next);
    expect(updated.attempts, 2);
    expect(updated.nextAttemptAt, next);
    expect(updated.clientMsgId, 'c1');
  });

  test('فشل «الملف كبير» بيتخزن ويعود من غير ما يفضل يتعاد', () {
    final item = OutboxItem(
      clientMsgId: 'c9',
      chatId: 'chat-1',
      text: '',
      createdAt: DateTime.now(),
      type: 'voice',
      localPath: '/tmp/x/v.m4a',
      tooLarge: true,
    );
    final back = OutboxItem.fromJson(item.toJson())!;
    expect(back.tooLarge, isTrue);
    expect(back.lostFile, isFalse);
    // محاولة لاحقة بتحافظ على العلامة
    final later = back.withAttempt(
      attempts: 4,
      nextAttemptAt: DateTime.now(),
    );
    expect(later.tooLarge, isTrue);
  });

  test('413 و«الملف كبير» بيتعرفوا كفشل دائم', () {
    expect(MediaService.isTooLargeError(const MediaTooLarge(151 * 1024 * 1024)),
        isTrue);
    expect(
      MediaService.isTooLargeError(
        const StorageException('Payload too large', statusCode: '413'),
      ),
      isTrue,
    );
    expect(
      MediaService.isTooLargeError(
        const StorageException('The object exceeded the maximum allowed size'),
      ),
      isTrue,
    );
    expect(
      MediaService.isTooLargeError(const StorageException('Unauthorized',
          statusCode: '403')),
      isFalse,
    );
    expect(MediaService.isTooLargeError(const SocketException('offline')),
        isFalse);
  });

  _outboxQuarantineTests();
}

/// تخزين في الذاكرة للاختبار: بيعدّ عمليات النقل الجانبي.
class _MemoryStore implements OutboxStore {
  _MemoryStore([this.raw]);

  String? raw;
  bool failRead = false;
  final List<String> quarantined = <String>[];

  @override
  Future<String?> read() async {
    if (failRead) throw StateError('الملف مقفول');
    return raw;
  }

  @override
  Future<void> write(String data) async => raw = data;

  @override
  Future<void> clear() async => raw = null;

  @override
  Future<void> quarantine() async {
    final current = raw;
    if (current != null) quarantined.add(current);
    raw = null;
  }
}

void _outboxQuarantineTests() {
  test('محتوى بايظ بيتنقل جانبًا بدل ما يتمسح في أول كتابة', () async {
    final store = _MemoryStore('{ مش JSON');
    Outbox.instance.useStoreForTest(store);

    await Outbox.instance.load();

    expect(store.quarantined, hasLength(1));
    expect(store.quarantined.single, '{ مش JSON');
    expect(store.raw, isNull);
    expect(await Outbox.instance.count, 0);
  });

  test('فشل قراءة عابر مش بينقل الطابور جانبًا (الملف بيفضل مكانه)',
      () async {
    final store = _MemoryStore('[]')..failRead = true;
    Outbox.instance.useStoreForTest(store);

    await Outbox.instance.load();

    // خطأ I/O (ملف مقفول، قرص مشغول) عابر: الطابور بيشتغل فاضي في
    // الذاكرة، والملف ما بيتمسّش — كان بينقل جانبًا على أي خطأ، يعني
    // رسالة مستنية تختفي بسبب قرص مشغول لحظة.
    expect(store.quarantined, isEmpty);
    expect(store.raw, '[]');
    expect(await Outbox.instance.count, 0);
  });

  test('محتوى مش JSON بيتنقل جانبًا', () async {
    final store = _MemoryStore('{ مش JSON');
    Outbox.instance.useStoreForTest(store);

    await Outbox.instance.load();

    expect(store.quarantined, hasLength(1));
    expect(await Outbox.instance.count, 0);
  });
}

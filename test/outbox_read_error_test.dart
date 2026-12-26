// فشل قراءة عابر في الطابور مش معناه إن الطابور فاضي.
//
// قبل كده: `load()` كانت بتسجّل الخطأ وبتعلّم `_loaded` وبتفضّي الذاكرة،
// وأول `enqueue` بعدها كانت بتكتب الليستة الفاضية فوق الملف — يعني كل
// الرسايل المستنية القديمة تتمسح في صمت. الاختبار بيثبت إن الملف ما
// بيتلمسش، وإن الكتابة ممنوعة لحد ما قراءة تنجح.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/outbox.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FlakyStore implements OutboxStore {
  String? raw;
  bool failReads = false;
  int writes = 0;

  @override
  Future<String?> read() async {
    if (failReads) throw const FileSystemException('الملف مقفول');
    return raw;
  }

  @override
  Future<void> write(String data) async {
    writes++;
    raw = data;
  }

  @override
  Future<void> clear() async => raw = null;

  @override
  Future<void> quarantine() async => raw = null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('قراءة بترمي FileSystemException ما بتمسحش الرسايل المستنية', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final _FlakyStore store = _FlakyStore();
    await Outbox.instance.useUser('u1');
    Outbox.instance.useStoreForTest(store);

    // طابور فيه رسالة مستنية، محفوظة على «القرص».
    await Outbox.instance.enqueue(OutboxItem(
      clientMsgId: 'pending-1',
      chatId: 'chat-1',
      text: 'رسالة مستنية من قبل',
      createdAt: DateTime.now(),
    ));
    final String saved = store.raw ?? '';
    expect(saved, contains('رسالة مستنية من قبل'));

    // التطبيق اتقفل وفتح، والقرص مشغول: القراءة بترمي.
    store.failReads = true;
    Outbox.instance.useStoreForTest(store);
    expect(await Outbox.instance.all(), isEmpty,
        reason: 'مش قادرين نقرا، فمفيش حاجة في الذاكرة');

    // رسالة جديدة في الوقت ده: ممنوع تتكتب فوق الملف القديم.
    final bool queued = await Outbox.instance.enqueue(OutboxItem(
      clientMsgId: 'new-1',
      chatId: 'chat-1',
      text: 'رسالة جديدة',
      createdAt: DateTime.now(),
    ));
    expect(queued, isFalse,
        reason: 'لازم نقول بصراحة إننا مش قادرين نحفظ');
    expect(store.raw, saved,
        reason: 'الملف ما اتغيّرش — الرسايل القديمة لسه مكانها');
    expect(store.writes, 1, reason: 'مفيش كتابة خالص بعد القراءة الفاشلة');

    // القرص رجع: القراءة بتنجح والرسايل القديمة رجعت، والكتابة بتشتغل.
    store.failReads = false;
    expect((await Outbox.instance.all()).length, 1,
        reason: 'الرسالة القديمة رجعت بعد نجاح القراءة');
    expect(
      await Outbox.instance.enqueue(OutboxItem(
        clientMsgId: 'new-1',
        chatId: 'chat-1',
        text: 'رسالة جديدة',
        createdAt: DateTime.now(),
      )),
      isTrue,
    );
    expect(store.raw ?? '', contains('رسالة مستنية من قبل'));
    expect(store.raw ?? '', contains('رسالة جديدة'));
  });
}

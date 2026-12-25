import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/cache_save_guard.dart';
import 'package:messenger/data/local_message_store.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// ترتيب حفظ الكاش: الرسايل الأول، والـrevision بعدها وبنفس اللقطة.
///
/// لو الـrevision اتكتب والرسايل ما اتكتبتش، المزامنة الجاية بتفترض إن كل
/// اللي قبل الـrevision متخزّن وتتخطّاه — رسايل بتضيع للأبد. الاختبارات دي
/// بتحرس الترتيب ده.
ChatMessage _message(String id, int seq) => ChatMessage(
      id: id,
      chatId: 'chat-1',
      seq: seq,
      senderId: 'a',
      content: 'رسالة $seq',
      createdAt: DateTime(2026, 12, 22, 9, 0),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('CacheSaveGuard', () {
    test('الـrevision بيتكتب بعد الرسايل، وبنفس القيمة', () async {
      final guard = CacheSaveGuard();
      final order = <String>[];
      final revisions = <int>[];

      final wrote = await guard.save(
        saveMessages: () async {
          order.add('messages');
          return true;
        },
        revision: 42,
        saveRevision: (rev) async {
          order.add('revision');
          revisions.add(rev);
        },
      );

      expect(wrote, isTrue);
      expect(order, <String>['messages', 'revision']);
      expect(revisions, <int>[42]);
    });

    test('فشل حفظ الرسايل: الـrevision ما يتكتبش خالص', () async {
      final guard = CacheSaveGuard();
      var revisionWrites = 0;

      final wrote = await guard.save(
        saveMessages: () async => false,
        revision: 7,
        saveRevision: (_) async => revisionWrites++,
      );

      expect(wrote, isFalse);
      expect(revisionWrites, 0);
    });

    test('لقطة قديمة خلّصت بعد أحدث: ما بتكتبش revision أقدم', () async {
      final guard = CacheSaveGuard();
      final written = <int>[];

      // اللقطة القديمة: حفظ الرسايل بتاعها لسه معلّق.
      final oldDone = Completer<bool>();
      final oldSave = guard.save(
        saveMessages: () => oldDone.future,
        revision: 10,
        saveRevision: (rev) async => written.add(rev),
      );

      // لقطة أحدث بتبدأ وتخلص الأول.
      final newSave = await guard.save(
        saveMessages: () async => true,
        revision: 20,
        saveRevision: (rev) async => written.add(rev),
      );

      // وبعدها القديمة بتخلص بنجاح — بس دورها عدّى.
      oldDone.complete(true);
      final oldWrote = await oldSave;

      expect(newSave, isTrue);
      expect(oldWrote, isFalse);
      expect(written, <int>[20]);
    });

    test('لقطة أحدث بدأت بس لسه ما خلّصتش: القديمة ما بتكتبش', () async {
      final guard = CacheSaveGuard();
      final written = <int>[];

      final firstDone = Completer<bool>();
      final first = guard.save(
        saveMessages: () => firstDone.future,
        revision: 5,
        saveRevision: (rev) async => written.add(rev),
      );

      final secondDone = Completer<bool>();
      unawaited(guard.save(
        saveMessages: () => secondDone.future,
        revision: 9,
        saveRevision: (rev) async => written.add(rev),
      ));

      firstDone.complete(true);
      await first;
      expect(written, isEmpty);

      secondDone.complete(true);
      await Future<void>.delayed(Duration.zero);
      expect(written, <int>[9]);
    });
  });

  group('LocalMessageStore', () {
    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      LocalMessageStore.currentUser = 'u1';
    });

    tearDown(() {
      LocalMessageStore.currentUser = null;
    });

    test('save بترجّع true والرسايل بتترجع زي ما هي', () async {
      final store = LocalMessageStore();
      final ok = await store.save('chat-1', <ChatMessage>[
        _message('m1', 1),
        _message('m2', 2),
      ]);

      expect(ok, isTrue);
      expect((await store.load('chat-1')).map((m) => m.id), <String>['m1', 'm2']);
    });

    test('saveRevision ما بتنزّلش الـrevision', () async {
      final store = LocalMessageStore();
      await store.saveRevision('chat-1', 30);
      await store.saveRevision('chat-1', 12);

      expect(await store.loadRevision('chat-1'), 30);
    });

    test('رسايل محفوظة + revision: إعادة الفتح بتقرا الاتنين', () async {
      final store = LocalMessageStore();
      expect(await store.save('chat-1', <ChatMessage>[_message('m1', 1)]), isTrue);
      await store.saveRevision('chat-1', 8);

      final again = LocalMessageStore();
      expect((await again.load('chat-1')).length, 1);
      expect(await again.loadRevision('chat-1'), 8);
    });
  });
}

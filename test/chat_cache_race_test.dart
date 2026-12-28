import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/cache_save_guard.dart';
import 'package:messenger/data/local_message_store.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// سباق الحفظ: لقطة قديمة بتوصل القرص بعد لقطة أحدث.
///
/// المسار الحقيقي في الشاشة: المؤقت (٢ ثانية بعد آخر تغيير) بيبدأ حفظ،
/// وبعدها المستخدم بيقفل الشات فـ`dispose` بينادي حفظ تاني فورًا. الحفظ
/// التاني بياخد قايمة فيها رسالة زيادة، والاتنين بيعملوا `encode` على
/// isolate تاني. لو الأول خلص بعد التاني، بياخد مكانه على القرص.
///
/// وده مش «شات أقدم شوية»: `CacheSaveGuard` بيمنع كتابة revision أقدم،
/// فالـrevision بتاع اللقطة الأحدث بيفضل على القرص. المزامنة بعد كده
/// بتفترض إن كل اللي قبل الـrevision متخزّن، فالرسالة اللي اتمسحت من
/// اللقطة الأقدم بتتخطّى للأبد.
ChatMessage _message(int seq) => ChatMessage(
      id: 'm$seq',
      chatId: 'chat-1',
      seq: seq,
      senderId: 'friend',
      content: 'رسالة $seq',
      createdAt: DateTime(2026, 12, 22, 10, seq),
      revision: 100 + seq,
    );

List<ChatMessage> _messages(int count) =>
    <ChatMessage>[for (var i = 1; i <= count; i++) _message(i)];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    LocalMessageStore.currentUser = 'u1';
    LocalMessageStore.debugPrefs = SharedPreferences.getInstance;
    LocalMessageStore.debugResetWrites();
  });

  tearDown(() {
    LocalMessageStore.currentUser = null;
    LocalMessageStore.debugPrefs = SharedPreferences.getInstance;
    LocalMessageStore.debugResetWrites();
  });

  /// أول نداء تخزين بيتوقف لحد ما الاختبار يفتح البوابة — نفس اللي بيحصل
  /// لما الـ`encode` ياخد وقت على isolate تاني.
  Completer<void> gateFirstPrefsCall() {
    final gate = Completer<void>();
    var calls = 0;
    LocalMessageStore.debugPrefs = () async {
      calls++;
      if (calls == 1) await gate.future;
      return SharedPreferences.getInstance();
    };
    return gate;
  }

  test('لقطة قديمة خلصت بعد أحدث: ما بتمسحش الرسالة الأحدث من القرص', () async {
    final store = LocalMessageStore();
    final gate = gateFirstPrefsCall();

    final oldSave = store.save('chat-1', _messages(2));
    final newSave = store.save('chat-1', _messages(3));

    gate.complete();
    await Future.wait(<Future<bool>>[oldSave, newSave]);

    final onDisk = await store.load('chat-1');
    // ignore: avoid_print
    print('RACE messagesOnDisk=${onDisk.length} '
        'seqs=${onDisk.map((m) => m.seq).toList()}');
    expect(onDisk.map((m) => m.seq), <int>[1, 2, 3]);
  });

  test('نفس السباق من مسار الشاشة: CacheSaveGuard مش بيحمي الرسايل', () async {
    final store = LocalMessageStore();
    final guard = CacheSaveGuard();
    final gate = gateFirstPrefsCall();

    final oldSave = guard.save(
      saveMessages: () => store.save('chat-1', _messages(2)),
      revision: 10,
      saveRevision: (rev) => store.saveRevision('chat-1', rev),
    );
    final newSave = guard.save(
      saveMessages: () => store.save('chat-1', _messages(3)),
      revision: 20,
      saveRevision: (rev) => store.saveRevision('chat-1', rev),
    );

    gate.complete();
    final results = await Future.wait(<Future<bool>>[oldSave, newSave]);
    // ignore: avoid_print
    print('RACE guard newWrote=${results[1]} oldWrote=${results[0]}');

    // الحارس شغال: الـrevision الأحدث بس هو اللي اتكتب.
    expect(results[1], isTrue);
    expect(results[0], isFalse);
    expect(await store.loadRevision('chat-1'), 20);
    // والرسايل لازم تكون الأحدث كمان، مش نسخة أقدم بنفس الـrevision.
    expect((await store.load('chat-1')).map((m) => m.seq), <int>[1, 2, 3]);
  });

  test('كتابة معلّقة ما بتقفلش الطابور: اللي بعدها بيكتب بعد السقف', () async {
    LocalMessageStore.writeTimeout = const Duration(milliseconds: 150);
    final store = LocalMessageStore();
    final never = Completer<void>();
    var calls = 0;
    // المنصة ما بتردّش خالص على أول كتابة.
    LocalMessageStore.debugPrefs = () async {
      calls++;
      if (calls == 1) await never.future;
      return SharedPreferences.getInstance();
    };

    // اللقطة دي بتفضل معلّقة للأبد (المنصة ما بتردّش). مش بنستناها: اللي
    // يهم إن اللي بعدها ما اتعلقش معاها.
    unawaited(store.save('chat-1', _messages(1)));
    // بنستنى السقف يعدّي.
    await Future<void>.delayed(const Duration(milliseconds: 250));

    final watch = Stopwatch()..start();
    final next = await store.save('chat-1', _messages(3));
    watch.stop();

    // ignore: avoid_print
    print('RACE stalledWrites=${LocalMessageStore.stalledWrites} '
        'waitedMs=${watch.elapsedMilliseconds}');

    // الحفظ الجديد عدّى، وكتب لقطته.
    expect(next, isTrue);
    expect(watch.elapsedMilliseconds, lessThan(2000));
    expect((await store.load('chat-1')).map((m) => m.seq), <int>[1, 2, 3]);
    // والعدّاد بيقول إن فيه كتابة عدّت السقف — مش لغز، رقم.
    expect(LocalMessageStore.stalledWrites, greaterThan(0));
  });

  test('فجوة سكون مش تعليق: حفظ قبله خلص ما بيتحسبش وقفة', () async {
    LocalMessageStore.writeTimeout = const Duration(milliseconds: 150);
    final store = LocalMessageStore();

    expect(await store.save('chat-1', _messages(1)), isTrue);
    // فجوة أطول من السقف — الوضع الطبيعي بين حفظين متباعدين.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(await store.save('chat-1', _messages(2)), isTrue);

    // ignore: avoid_print
    print('RACE idleGap stalledWrites=${LocalMessageStore.stalledWrites}');
    // اللي قبله خلص خلاص: مفيش حد مستني حد، فمفيش تعليق.
    expect(LocalMessageStore.stalledWrites, 0);
    expect((await store.load('chat-1')).map((m) => m.seq), <int>[1, 2]);
  });

  test('لقطة قديمة رجعت بعد ما الأحدث اتكتبت: ما بتمسحش الأحدث', () async {
    LocalMessageStore.writeTimeout = const Duration(milliseconds: 150);
    final store = LocalMessageStore();
    final gate = gateFirstPrefsCall();

    // الأولى بتعلّق جوّه التخزين، والتانية بتفوّتها بالسقف فبتكتب الأول.
    final oldSave = store.save('chat-1', _messages(2));
    await Future<void>.delayed(const Duration(milliseconds: 250));
    expect(await store.save('chat-1', _messages(3)), isTrue);
    expect((await store.load('chat-1')).map((m) => m.seq), <int>[1, 2, 3]);

    // دلوقتي الأولى بتكمّل — بعد ما الأحدث بقى على القرص.
    gate.complete();
    final oldWrote = await oldSave;

    // ignore: avoid_print
    print('RACE staleReturned oldWrote=$oldWrote '
        'seqs=${(await store.load('chat-1')).map((m) => m.seq).toList()}');
    expect(oldWrote, isFalse);
    // اللقطة الأقدم ما بتمسحش الرسالة اللي الأحدث كتبها.
    expect((await store.load('chat-1')).map((m) => m.seq), <int>[1, 2, 3]);
  });

  test('مسح المحادثة أثناء حفظ شغّال: الرسايل ما بترجعش للقرص', () async {
    final store = LocalMessageStore();
    final gate = gateFirstPrefsCall();

    final pending = store.save('chat-1', _messages(3));
    final cleared = store.clear('chat-1');

    gate.complete();
    await Future.wait(<Future<void>>[
      pending.then((_) {}),
      cleared,
    ]);

    final onDisk = await store.load('chat-1');
    // ignore: avoid_print
    print('RACE afterPurge=${onDisk.length}');
    expect(onDisk, isEmpty);
  });
}

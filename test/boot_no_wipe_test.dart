// الإقلاع مش خروج.
//
// `_loadProfile()` بتتنادى في `initState` و`_auth.currentUser` بيكون null
// لحظة الإقلاع (الجلسة بترجع بعد أول فريم على الويب)، فبلوك «مفيش مستخدم»
// كان بينفّذ `Outbox.clearAll()` + `LocalMessageStore.clearAllUsers()` +
// `ChatListCache.clearAll()` **في كل فتح للتطبيق**: كل الرسايل المستنية
// تتمسح، والكاش يتفضّى. الاختبار بيثبت القرار ونتيجته على الطابور.
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/account_wipe_guard.dart';
import 'package:messenger/data/outbox.dart';
import 'package:messenger/data/outbox_flusher.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

class _MemoryStore implements OutboxStore {
  String? raw;
  @override
  Future<String?> read() async => raw;
  @override
  Future<void> write(String data) async => raw = data;
  @override
  Future<void> clear() async => raw = null;
  @override
  Future<void> quarantine() async => raw = null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('الإقلاع بلا مستخدم = «مش عارف»، مش خروج', () {
    expect(
      shouldWipeAccountData(hadUser: false, signingOutManually: false),
      isFalse,
      reason: 'أول إقلاع والجلسة لسه ما رجعتش: ممنوع أي مسح',
    );
    expect(
      shouldWipeAccountData(hadUser: true, signingOutManually: false),
      isTrue,
      reason: 'كان فيه مستخدم وبقى null: خروج حقيقي',
    );
    expect(
      shouldWipeAccountData(hadUser: false, signingOutManually: true),
      isTrue,
      reason: 'المستخدم داس خروج بنفسه',
    );
  });

  test('إقلاع جديد: الصفوف التلاتة بتفضل وبتتصرف', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final _MemoryStore store = _MemoryStore();
    await Outbox.instance.useUser('u1');
    Outbox.instance.useStoreForTest(store);
    for (final String id in <String>['b1', 'b2', 'b3']) {
      await Outbox.instance.enqueue(OutboxItem(
        clientMsgId: id,
        chatId: 'chat-1',
        text: 'رسالة $id',
        createdAt: DateTime.now(),
      ));
    }
    final String saved = store.raw ?? '';
    expect(saved, contains('رسالة b3'));

    // «إقلاع» جديد: ذاكرة جديدة، نفس التخزين، والقرار = مفيش مسح.
    Outbox.instance.useStoreForTest(store);
    expect(
      shouldWipeAccountData(hadUser: false, signingOutManually: false),
      isFalse,
    );
    final List<OutboxItem> afterBoot = await Outbox.instance.all();
    expect(afterBoot.length, 3, reason: 'التلات صفوف عاشوا الإقلاع');

    // والتصريف بيكمّل من غير أي شاشة.
    final FakeRepository repo = FakeRepository();
    OutboxFlusher.startSweeper(
      repository: repo,
      uid: 'u1',
      interval: const Duration(milliseconds: 100), // design-lint: ok
    );
    await Future<void>.delayed(const Duration(milliseconds: 300));
    OutboxFlusher.stopSweeper();
    expect(await Outbox.instance.all(), isEmpty,
        reason: 'الطابور اللي عاش الإقلاع اتصرف كله');
    expect(
      repo.calls.where((String c) => c.startsWith('sendMessage:')).length,
      3,
    );
  });
}

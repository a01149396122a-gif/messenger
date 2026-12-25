import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/draft_store.dart';
import 'package:messenger/data/local_message_store.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/data/outbox.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// حسابين على نفس الجهاز: ولا واحد يشوف كاش أو مسودة أو رسايل مستنية
/// بتاعة التاني.
///
/// المفاتيح كلها مربوطة بالمستخدم، والتست ده بيثبت إن الربط شغال فعلًا —
/// لو اتكسر، أول حساب يدخل بيلاقي كلام التاني.
ChatMessage _message(String id, int seq) => ChatMessage(
      id: id,
      chatId: 'chat-1',
      seq: seq,
      senderId: 'a',
      content: 'رسالة $seq',
      createdAt: DateTime(2026, 12, 20, 10, 0),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    LocalMessageStore.currentUser = null;
  });

  tearDown(() {
    LocalMessageStore.currentUser = null;
  });

  test('كاش الرسايل: حساب تاني مش بيشوف كاش الأول', () async {
    final store = LocalMessageStore();
    LocalMessageStore.currentUser = 'a';
    await store.save('chat-1', <ChatMessage>[_message('m1', 1)]);

    expect((await store.load('chat-1')).length, 1);

    LocalMessageStore.currentUser = 'b';
    expect(await store.load('chat-1'), isEmpty);

    // رجعنا للحساب الأول: كاشه زي ما هو.
    LocalMessageStore.currentUser = 'a';
    final back = await store.load('chat-1');
    expect(back.length, 1);
    expect(back.single.content, 'رسالة 1');
  });

  test('المسودة: كل حساب ليه مسودته', () async {
    final drafts = DraftStore();
    LocalMessageStore.currentUser = 'a';
    await drafts.save('chat-1', 'مسودة أ');

    LocalMessageStore.currentUser = 'b';
    expect(await drafts.load('chat-1'), isEmpty);
    await drafts.save('chat-1', 'مسودة ب');

    LocalMessageStore.currentUser = 'a';
    expect(await drafts.load('chat-1'), 'مسودة أ');

    LocalMessageStore.currentUser = 'b';
    expect(await drafts.load('chat-1'), 'مسودة ب');
  });

  test('الطابور: رسايل حساب تاني ما بتتبعتش من حسابك', () async {
    // بنحاكي اللي التطبيق بيعمله وقت الدخول: useUser بيفرّغ الذاكرة،
    // والمخزن بيرجع مفتاحه من الـ uid (outbox_v1_<uid>).
    Future<void> login(String uid) async {
      await Outbox.instance.useUser(uid);
      Outbox.instance.useStoreForTest(OutboxPrefsStore('outbox_v1_$uid'));
    }

    await login('a');
    await Outbox.instance.enqueue(OutboxItem(
      clientMsgId: 'c-a',
      chatId: 'chat-1',
      text: 'من الحساب أ',
      createdAt: DateTime(2026, 12, 20, 10, 0),
    ));
    expect((await Outbox.instance.all()).length, 1);

    // حساب تاني على نفس الجهاز: الطابور فاضي.
    await login('b');
    expect(await Outbox.instance.all(), isEmpty);

    // رجعنا للحساب الأول: رسالته المستنية لسه مكانها.
    await login('a');
    final back = await Outbox.instance.all();
    expect(back.length, 1);
    expect(back.single.text, 'من الحساب أ');

    Outbox.instance.useStoreForTest(null);
  });
}

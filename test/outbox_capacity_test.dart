import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/outbox.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

/// الطابور كان بيقف عند ٢٠٠ عنصر وبيرفض أي رسالة بعده. مع حد سرعة السيرفر
/// (٣٠ رسالة/دقيقة) الطابور بيكبر بسرعة في أي دفعة كتابة سريعة، فالرسالة
/// اللي بتترفض لازم (١) تتخزن، أو (٢) تتعلّم فاشلة — عمرها ما تضيع ساكتة.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await Outbox.instance.useUser('u1');
    // بعد useUser: هي اللي بتصفّر المخزن.
    Outbox.instance.useStoreForTest(_MemoryStore());
  });

  OutboxItem item(int i) => OutboxItem(
        clientMsgId: 'c$i',
        chatId: 'chat-1',
        text: 'رسالة $i',
        createdAt: DateTime(2026, 12, 20, 12),
      );

  test('دفعة ٥٠٠ رسالة بتتخزن كلها — مفيش سقف ٢٠٠', () async {
    int accepted = 0;
    for (int i = 0; i < 500; i++) {
      if (await Outbox.instance.enqueue(item(i))) accepted++;
    }
    final stored = await Outbox.instance.forChat('chat-1');
    expect(accepted, 500, reason: 'كل رسالة لازم تتقبل');
    expect(stored.length, 500, reason: 'ولا رسالة تختفي من الطابور');
  });
}

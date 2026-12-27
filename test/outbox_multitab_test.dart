// تابين على نفس الحساب: الطابور مفتاح واحد في التخزين، وكل تاب كان بيكتب
// ليسته كاملة فوق ليستة التاني — صفوف تختفي ورسايل تضيع بلا إشارة.
// القاعدة الجديدة: قراءة-دمج-كتابة بالـclientMsgId.
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/outbox.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SharedStore implements OutboxStore {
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

Future<void> _tab(_SharedStore store, String id) async {
  // «تاب تاني»: ذاكرة جديدة، نفس التخزين.
  Outbox.instance.useStoreForTest(store);
  await Outbox.instance.enqueue(OutboxItem(
    clientMsgId: id,
    chatId: 'chat-1',
    text: 'رسالة $id',
    createdAt: DateTime.now(),
  ));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await Outbox.instance.useUser('u1');
  });

  test('تابين بيضيفوا: الصفين بيفضلوا في التخزين', () async {
    final _SharedStore store = _SharedStore();
    await _tab(store, 'a1');
    await _tab(store, 'b1');

    expect(store.raw ?? '', contains('a1'),
        reason: 'صف التاب الأول اتمسح لما التاني كتب');
    expect(store.raw ?? '', contains('b1'));
    expect((await Outbox.instance.all()).length, 2,
        reason: 'الصفوف المدمجة بترجع للذاكرة كمان');
  });

  test('صف اتشال ما بيرجعش من نسخة تاب تاني', () async {
    final _SharedStore store = _SharedStore();
    Outbox.instance.useStoreForTest(store);
    await Outbox.instance.enqueue(OutboxItem(
      clientMsgId: 'x1',
      chatId: 'chat-1',
      text: 'رسالة x1',
      createdAt: DateTime.now(),
    ));
    await Outbox.instance.enqueue(OutboxItem(
      clientMsgId: 'x2',
      chatId: 'chat-1',
      text: 'رسالة x2',
      createdAt: DateTime.now(),
    ));
    await Outbox.instance.remove('x1');

    expect(store.raw ?? '', isNot(contains('"x1"')),
        reason: 'الدمج مش المفروض يرجّع اللي اتشال');
    expect(store.raw ?? '', contains('x2'));
  });

  test('خروج من الحساب بيفضّي التخزين (مفيش دمج)', () async {
    final _SharedStore store = _SharedStore();
    await _tab(store, 'c1');
    await Outbox.instance.clearAll();
    expect(store.raw, isNull, reason: 'الخروج بيمسح الطابور كله');
  });
}

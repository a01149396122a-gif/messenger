import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/notified_log.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await NotifiedLog.instance.clear();
  });

  test('أول claim بيرجع true والتاني false لنفس الرسالة', () async {
    final key = NotifiedLog.keyFor(chatId: 'chat-1', seq: 7);
    expect(await NotifiedLog.instance.claim(key), isTrue);
    expect(await NotifiedLog.instance.claim(key), isFalse);
  });

  test('رسايل مختلفة في نفس المحادثة مستقلة', () async {
    expect(await NotifiedLog.instance.claim(NotifiedLog.keyFor(chatId: 'c', seq: 1)), isTrue);
    expect(await NotifiedLog.instance.claim(NotifiedLog.keyFor(chatId: 'c', seq: 2)), isTrue);
  });

  test('نفس الـ seq في محادثة تانية مش تكرار', () async {
    expect(await NotifiedLog.instance.claim(NotifiedLog.keyFor(chatId: 'c1', seq: 5)), isTrue);
    expect(await NotifiedLog.instance.claim(NotifiedLog.keyFor(chatId: 'c2', seq: 5)), isTrue);
  });

  test('release بيرجّع المفتاح فمحاولة تانية تقدر تعرض', () async {
    final key = NotifiedLog.keyFor(chatId: 'c', seq: 3);
    expect(await NotifiedLog.instance.claim(key), isTrue);
    await NotifiedLog.instance.release(key);
    expect(await NotifiedLog.instance.claim(key), isTrue);
  });

  test('السجل ما بيكبرش للأبد: أقدم المفاتيح بتتشال', () async {
    for (var i = 0; i < 305; i++) {
      await NotifiedLog.instance.claim(NotifiedLog.keyFor(chatId: 'c', seq: i));
    }
    // أول مفتاح اتشال، فبقى ممكن يتاخد تاني
    expect(await NotifiedLog.instance.claim(NotifiedLog.keyFor(chatId: 'c', seq: 0)), isTrue);
    // وآخر واحد لسه محجوز
    expect(await NotifiedLog.instance.claim(NotifiedLog.keyFor(chatId: 'c', seq: 304)), isFalse);
  });

  test('المفتاح شكله ثابت: محادثة:seq', () {
    expect(NotifiedLog.keyFor(chatId: 'abc', seq: 42), 'abc:42');
  });
}

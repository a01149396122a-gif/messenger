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

  test('مفتاح اتكتب من isolate تاني (معالج الخلفية) بيمنع العرض هنا', () async {
    // المسار الحقيقي: معالج إشعارات الخلفية بيشتغل في isolate لوحده وبيعرض
    // الإشعار ويحجز مفتاحه على الديسك. لما التطبيق يرجع للمقدمة، مسار
    // الريل تايم بيحاول يعرض نفس الرسالة تاني — ولازم يشوف حجز الـisolate
    // التاني، مش الكاش القديم اللي في الذاكرة.
    final key = NotifiedLog.keyFor(chatId: 'chat-x', seq: 9);

    // الـisolate هنا حجز مفتاح تاني الأول، فبقى عنده كاش في الذاكرة.
    expect(await NotifiedLog.instance.claim(NotifiedLog.keyFor(chatId: 'chat-y', seq: 1)), isTrue);

    // الـisolate التاني كتب مفتاح الرسالة دي على الديسك (بدون ما يلمس كاشنا).
    SharedPreferences.setMockInitialValues(<String, Object>{
      'notified_msgs_v1': <String>['chat-y:1', key],
    });

    expect(
      await NotifiedLog.instance.claim(key),
      isFalse,
      reason: 'الرسالة اتعرضت في الخلفية — مش هنعرضها تاني',
    );
    // ومفتاح جديد لسه بيتحجز عادي.
    expect(await NotifiedLog.instance.claim(NotifiedLog.keyFor(chatId: 'chat-z', seq: 2)), isTrue);
  });
}

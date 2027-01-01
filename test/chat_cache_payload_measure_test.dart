import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/local_message_store.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/data/sync_limits.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// قياس حجم اللي بيتكتب على القرص لما الشات بيتقفل.
///
/// السؤال اللي القياس ده بيجاوب عليه: هل قفل المحادثة بيعيد ترميز القايمة
/// كلها في نص JSON واحد؟ وكام بايت بالظبط عند ٢٠٠ رسالة، وكام لو السقف
/// اتشال (٢٠٠٠)؟
///
/// الأرقام اللي بتتطبع هنا هي حجم النص اللي `setString` بيستلمه فعلًا —
/// مش تقدير. البايتات على أندرويد هي UTF-8 (ملف XML)، فبنقيس الاتنين:
/// طول النص في Dart (UTF-16 code units) وطول UTF-8.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// رسالة نصية عربية بطول واقعي.
  const List<String> kTexts = <String>[
    'تمام يا صاحبي، هكلمك بعد الصلاة',
    'إنت فين؟ مستنيك من نص ساعة',
    'هو المشروع خلص ولا لسه؟',
    'ابعتلي اللوكيشن لو سمحت',
    'أنا جاي على الطريق الزراعي، في زحمة',
    'خلاص اتفقنا، بكرة الصبح الساعة ١٠',
    'ممكن تبعتلي الملف تاني؟ مش لاقيه',
    'الحمد لله وصلت بالسلامة',
    'معلش على التأخير، النت كان قاطع',
    'هاتكلم مع أمي وأرد عليك',
    'الاجتماع اتأجل للأسبوع الجاي',
    'شكرًا جزيلًا على المساعدة، ربنا يكرمك',
    'لا مفيش مشكلة خالص',
    'طيب أنا هجهز الأوراق وأبعتها',
    'إيه رأيك في الفكرة دي؟',
    'بص، أحسن حل إننا نستنى لبكرة',
  ];

  /// رسالة بمحتوى ومرفق بحجم قريب من الحقيقي.
  ChatMessage message(int i, {String chatId = 'chat-1'}) {
    final created = DateTime(2026, 12, 20, 9, 0).add(Duration(minutes: i));
    final kind = i % 10;
    if (kind == 3) {
      return ChatMessage(
        id: '11111111-2222-3333-4444-${i.toString().padLeft(12, '0')}',
        chatId: chatId,
        seq: i,
        senderId: i.isEven ? 'me' : 'friend-uuid-0001',
        content: '',
        type: 'image',
        createdAt: created,
        revision: 1000 + i,
        metadata: <String, dynamic>{
          'path': 'chat/$chatId/$i.jpg',
          'thumb': 'chat/$chatId/${i}_thumb.jpg',
          'size': 184320 + i,
          'mime': 'image/jpeg',
          'width': 1080,
          'height': 1440,
        },
      );
    }
    if (kind == 7) {
      return ChatMessage(
        id: '11111111-2222-3333-4444-${i.toString().padLeft(12, '0')}',
        chatId: chatId,
        seq: i,
        senderId: i.isEven ? 'me' : 'friend-uuid-0001',
        content: '',
        type: 'voice',
        createdAt: created,
        revision: 1000 + i,
        metadata: <String, dynamic>{
          'path': 'chat/$chatId/$i.m4a',
          'duration_ms': 7300 + i,
          'size': 48128,
          'mime': 'audio/mp4',
        },
      );
    }
    return ChatMessage(
      id: '11111111-2222-3333-4444-${i.toString().padLeft(12, '0')}',
      chatId: chatId,
      seq: i,
      senderId: i.isEven ? 'me' : 'friend-uuid-0001',
      content: kTexts[i % kTexts.length],
      createdAt: created,
      revision: 1000 + i,
      editedAt: i % 37 == 0 ? created.add(const Duration(minutes: 2)) : null,
      replyTo: i % 23 == 0 ? '11111111-2222-3333-4444-000000000001' : null,
      clientMsgId: i.isEven ? 'c-$i-9f2a1b' : null,
    );
  }

  List<ChatMessage> messages(int count, {String chatId = 'chat-1'}) =>
      <ChatMessage>[for (var i = 1; i <= count; i++) message(i, chatId: chatId)];

  String encodeLikeStore(List<ChatMessage> list) =>
      jsonEncode(list.map((m) => m.toLocalJson()).toList());

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    LocalMessageStore.currentUser = 'u1';
  });

  tearDown(() {
    LocalMessageStore.currentUser = null;
  });

  test('حجم نص JSON لـ٢٠٠ و٢٠٠٠ رسالة', () async {
    final at200 = encodeLikeStore(messages(200));
    final at2000 = encodeLikeStore(messages(2000));

    final bytes200 = utf8.encode(at200).length;
    final bytes2000 = utf8.encode(at2000).length;

    // ignore: avoid_print
    print('MEASURE messages=200 chars=${at200.length} utf8=$bytes200 '
        'perMsgChars=${(at200.length / 200).round()} '
        'perMsgUtf8=${(bytes200 / 200).round()}');
    // ignore: avoid_print
    print('MEASURE messages=2000 chars=${at2000.length} utf8=$bytes2000 '
        'perMsgChars=${(at2000.length / 2000).round()} '
        'perMsgUtf8=${(bytes2000 / 2000).round()}');

    // ٢٠٠ رسالة = نفس الرقم اللي اتقاس في التقرير الأول (٨٠–٩٢ ك.ب).
    expect(bytes200, greaterThan(60 * 1024));
    expect(bytes200, lessThan(140 * 1024));
    // النمو خطي في عدد الرسايل: ١٠× الرسايل = ١٠× الحجم (تقريبًا).
    expect(bytes2000 / bytes200, closeTo(10, 0.4));
  });

  test('اللي بيتكتب فعلًا في SharedPreferences عند الحفظ', () async {
    final store = LocalMessageStore();
    final prefs = await SharedPreferences.getInstance();

    expect(await store.save('chat-1', messages(200)), isTrue);
    final raw200 = prefs.getString('msgs_v2_u1_chat-1') ?? '';
    // ignore: avoid_print
    print('MEASURE stored(200) chars=${raw200.length} '
        'utf8=${utf8.encode(raw200).length}');

    // ٢٠٠٠ رسالة في الذاكرة: اللي بيتكتب لسه ٢٠٠ (السقف).
    expect(await store.save('chat-1', messages(2000)), isTrue);
    final rawAfter = prefs.getString('msgs_v2_u1_chat-1') ?? '';
    // ignore: avoid_print
    print('MEASURE stored(2000->disk) chars=${rawAfter.length} '
        'utf8=${utf8.encode(rawAfter).length} cap=$kMaxHeldMessages');

    // الحجم ثابت تقريبًا: السقف بيمنع النص إنه يكبر مع التاريخ.
    expect(rawAfter.length, closeTo(raw200.length, raw200.length * 0.2));
    final decoded = jsonDecode(rawAfter) as List<dynamic>;
    expect(decoded.length, kMaxHeldMessages);
    // آخر ٢٠٠ (الأحدث) هي اللي بتتحفظ.
    expect((decoded.last as Map<String, dynamic>)['seq'], 2000);
  });

  test('ملف الإعدادات كله: ١٢ محادثة + قايمة المحادثات', () async {
    final store = LocalMessageStore();
    for (var c = 1; c <= 12; c++) {
      await store.save('chat-$c', messages(200, chatId: 'chat-$c'));
    }
    final prefs = await SharedPreferences.getInstance();
    var total = 0;
    for (final key in prefs.getKeys()) {
      final value = prefs.get(key);
      total += key.length + (value is String ? value.length : 8);
    }
    // ignore: avoid_print
    print('MEASURE prefsTotalChars=$total keys=${prefs.getKeys().length} '
        'utf8≈${(total * 1.15).round()}');

    // كتابة محادثة واحدة = إعادة كتابة الملف ده كله (SharedPreferences
    // بيكتب XML واحد لكل التطبيق، مش صف لكل مفتاح).
    expect(prefs.getKeys().length, 12);
    expect(total, greaterThan(500 * 1024));
  });

  test('شات مليان ميديا: نفس الـ٢٠٠ رسالة بتوصل لفين', () async {
    // الرسايل اللي فيها مرفقات هي اللي بتكبر النص: مسار + مصغرة + حجم +
    // أبعاد + mime لكل رسالة.
    final mediaHeavy = <ChatMessage>[
      for (var i = 1; i <= 200; i++)
        ChatMessage(
          id: '11111111-2222-3333-4444-${i.toString().padLeft(12, '0')}',
          chatId: 'chat-1',
          seq: i,
          senderId: i.isEven ? 'me' : 'friend-uuid-0001',
          content: '',
          type: i % 4 == 0 ? 'video' : 'image',
          createdAt: DateTime(2026, 12, 20, 9, 0).add(Duration(minutes: i)),
          revision: 1000 + i,
          metadata: <String, dynamic>{
            'path': 'chat/chat-1/media-$i.jpg',
            'thumb': 'chat/chat-1/media-${i}_thumb.jpg',
            'size': 2457600,
            'mime': 'image/jpeg',
            'width': 3024,
            'height': 4032,
            if (i % 4 == 0) 'duration_ms': 12400,
          },
        ),
    ];
    final raw = encodeLikeStore(mediaHeavy);
    // ignore: avoid_print
    print('MEASURE mediaHeavy(200) chars=${raw.length} '
        'utf8=${utf8.encode(raw).length}');
    expect(utf8.encode(raw).length, greaterThan(70 * 1024));
  });

  test('فتح الشات من الكاش: المسار الحقيقي (compute + نقل النص)', () async {
    final store = LocalMessageStore();
    await store.save('chat-1', messages(200));
    final samples = <int>[];
    for (var i = 0; i < 3; i++) {
      final watch = Stopwatch()..start();
      final loaded = await store.load('chat-1');
      watch.stop();
      samples.add(watch.elapsedMilliseconds);
      expect(loaded.length, 200);
    }
    samples.sort();
    // ignore: avoid_print
    print('MEASURE openFromCache ms=$samples (median ${samples[1]})');
    expect(samples.first, lessThan(2000));
  });

  test('زمن الترميز والفك على الجهاز اللي بيشغّل الاختبار', () async {
    for (final count in <int>[200, 2000]) {
      final list = messages(count);
      final raw = encodeLikeStore(list);
      final watch = Stopwatch()..start();
      encodeLikeStore(list);
      final encodeMs = watch.elapsedMicroseconds / 1000;
      watch
        ..reset()
        ..start();
      final decoded = jsonDecode(raw) as List<dynamic>;
      for (final item in decoded) {
        ChatMessage.fromMap(Map<String, dynamic>.from(item as Map));
      }
      final decodeMs = watch.elapsedMicroseconds / 1000;
      // ignore: avoid_print
      print('MEASURE count=$count encodeMs=${encodeMs.toStringAsFixed(1)} '
          'decodeMs=${decodeMs.toStringAsFixed(1)} '
          'objects=${decoded.length}');
    }
  });
}

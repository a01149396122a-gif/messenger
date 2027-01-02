import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_url_cache.dart';

/// ساعة ثابتة في الاختبار: كل قرار صلاحية بيتقاس عليها.
final DateTime _start = DateTime(2027, 1, 2, 12, 0, 0);

void main() {
  setUp(() {
    MediaUrlCache.debugReset();
  });

  group('MediaUrlCache', () {
    test('اللينك المحفوظ بيرجع تاني من غير توقيع جديد', () {
      final cache = MediaUrlCache();
      cache.store(
        'chat/c1/u1/a.jpg',
        url: 'https://b2/a?sig=1',
        provider: 'b2',
        expiresAt: _start.add(const Duration(minutes: 15)),
        now: _start,
      );

      final hit = cache.lookup('chat/c1/u1/a.jpg', now: _start);
      expect(hit, isNotNull);
      expect(hit!.url, 'https://b2/a?sig=1');
      expect(hit.provider, 'b2');
      expect(cache.length, 1);
      expect(MediaUrlCache.debugHits, 1);
    });

    test('المسار اللي مش محفوظ بيرجع null ومش بيتسجّل حاجة', () {
      final cache = MediaUrlCache();
      expect(cache.lookup('chat/c1/u1/none.jpg', now: _start), isNull);
      expect(cache.length, 0);
      expect(MediaUrlCache.debugMisses, 1);
    });

    test('الصلاحية بتخلص قبل انتهاء اللينك بـ١٠٪ (٨١٠ من ٩٠٠ ثانية)', () {
      final cache = MediaUrlCache();
      cache.store(
        'p',
        url: 'u',
        provider: 'b2',
        expiresAt: _start.add(const Duration(seconds: 900)),
        now: _start,
      );

      expect(
        cache.lookup('p', now: _start.add(const Duration(seconds: 809))),
        isNotNull,
      );
      // ٨١١ ثانية: الكاش بيسيب اللينك، مع إن اللينك نفسه لسه صالح ٨٩ ثانية.
      expect(
        cache.lookup('p', now: _start.add(const Duration(seconds: 811))),
        isNull,
      );
      expect(cache.length, 0);
    });

    test('الهامش الأمان بيغلب النسبة لو العمر قصير', () {
      // عمر ٦٠ ثانية: ٩٠٪ = ٥٤، والهامش ٦٠ بيخلي العمر ناقص الهامش صفر
      // → مفيش فايدة من الحفظ، فمش بيتحفظ خالص.
      final cache = MediaUrlCache();
      cache.store(
        'short',
        url: 'u',
        provider: 'b2',
        expiresAt: _start.add(const Duration(seconds: 60)),
        now: _start,
      );
      expect(cache.length, 0);
    });

    test('السقف بيمسح الأقدم استخدامًا (LRU) مش الأقدم إضافة', () {
      final cache = MediaUrlCache(capacity: 2);
      void put(String path, int second) => cache.store(
            path,
            url: 'u-$path',
            provider: 'b2',
            expiresAt: _start.add(const Duration(minutes: 15)),
            now: _start.add(Duration(seconds: second)),
          );

      put('a', 0);
      put('b', 1);
      // لمسة لـa: بقت الأحدث.
      expect(cache.lookup('a', now: _start.add(const Duration(seconds: 2))),
          isNotNull);
      put('c', 3);

      expect(cache.length, 2);
      expect(cache.lookup('a', now: _start.add(const Duration(seconds: 4))),
          isNotNull);
      expect(cache.lookup('b', now: _start.add(const Duration(seconds: 4))),
          isNull);
      expect(cache.lookup('c', now: _start.add(const Duration(seconds: 4))),
          isNotNull);
    });

    test('remove بيمسح المسار (حالة ٤٠٣) والباقي بيفضل', () {
      final cache = MediaUrlCache();
      for (final path in <String>['a', 'b']) {
        cache.store(
          path,
          url: 'u-$path',
          provider: 'b2',
          expiresAt: _start.add(const Duration(minutes: 15)),
          now: _start,
        );
      }
      cache.remove('a');
      expect(cache.lookup('a', now: _start), isNull);
      expect(cache.lookup('b', now: _start), isNotNull);
    });

    test('لينك فاضي مابيتحفظش أبدًا', () {
      final cache = MediaUrlCache();
      cache.store(
        'a',
        url: '',
        provider: 'b2',
        expiresAt: _start.add(const Duration(minutes: 15)),
        now: _start,
      );
      expect(cache.length, 0);
    });

    test('الباكت جزء من المفتاح: نفس المسار في باكتين مش نفس اللينك', () {
      final cache = MediaUrlCache();
      cache.store(
        'x.jpg',
        url: 'sticker-url',
        provider: 'supabase',
        expiresAt: _start.add(const Duration(minutes: 15)),
        now: _start,
        bucketId: 'stickers',
      );
      expect(cache.lookup('x.jpg', now: _start), isNull);
      expect(cache.lookup('x.jpg', now: _start, bucketId: 'stickers')!.url,
          'sticker-url');
    });
  });

  group('التخزين على القرص', () {
    test('الكاش بيترجع من القرص في جلسة جديدة', () async {
      final store = <String, String>{};
      final first = MediaUrlCache(
        readStore: (String _) async => store['file'],
        writeStore: (String _, String data) async => store['file'] = data,
        clearStore: (String _) async => store.remove('file'),
      );
      first.store(
        'chat/c1/u1/a.jpg',
        url: 'https://b2/a?sig=7',
        provider: 'b2',
        expiresAt: _start.add(const Duration(minutes: 15)),
        now: _start,
      );
      // الكتابة بتحصل في الخلفية.
      await Future<void>.delayed(Duration.zero);
      expect(store['file'], isNotNull);

      final second = MediaUrlCache(
        readStore: (String _) async => store['file'],
        writeStore: (String _, String data) async => store['file'] = data,
        clearStore: (String _) async => store.remove('file'),
      );
      await second.ensureRestored();
      final hit = second.lookup('chat/c1/u1/a.jpg', now: _start);
      expect(hit, isNotNull);
      expect(hit!.url, 'https://b2/a?sig=7');
    });

    test('الملف التالف مابيكسرش التطبيق', () async {
      final cache = MediaUrlCache(
        readStore: (String _) async => '{مش JSON',
        writeStore: (String _, String data) async {},
        clearStore: (String _) async {},
      );
      await cache.ensureRestored();
      expect(cache.length, 0);
      expect(cache.lookup('a', now: _start), isNull);
    });

    test('المنتهي في الملف مابيتستخدمش', () async {
      final expired = jsonEncode(<String, Object?>{
        'version': 1,
        'entries': <String, Object?>{
          'a': <String, Object?>{
            'u': 'dead-url',
            'p': 'b2',
            'e': _start.millisecondsSinceEpoch,
            'v': _start.millisecondsSinceEpoch,
          },
        },
      });
      final cache = MediaUrlCache(
        readStore: (String _) async => expired,
        writeStore: (String _, String data) async {},
        clearStore: (String _) async {},
      );
      await cache.ensureRestored();
      expect(cache.lookup('a', now: _start.add(const Duration(seconds: 1))),
          isNull);
    });

    test('clear بيمسح القرص كمان (تغيير الحساب)', () async {
      final store = <String, String>{'file': 'anything'};
      final cache = MediaUrlCache(
        readStore: (String _) async => store['file'],
        writeStore: (String _, String data) async => store['file'] = data,
        clearStore: (String _) async => store.remove('file'),
      );
      cache.store(
        'a',
        url: 'u',
        provider: 'b2',
        expiresAt: _start.add(const Duration(minutes: 15)),
        now: _start,
      );
      cache.clear();
      await Future<void>.delayed(Duration.zero);
      expect(cache.length, 0);
      expect(store.containsKey('file'), isFalse);
    });
  });

  group('القياس: شات فيه ٥ صور', () {
    test('فتح الشات مرتين = ١٠ نداءات توقيع قبل الكاش و٥ بعده', () async {
      const paths = <String>[
        'chat/c1/u1/1.jpg',
        'chat/c1/u1/2.jpg',
        'chat/c1/u1/3.jpg',
        'chat/c1/u1/4.jpg',
        'chat/c1/u1/5.jpg',
      ];
      var signs = 0;

      Future<String> sign(String path) async {
        signs++;
        return 'https://b2/$path?sig=$signs';
      }

      // قبل: كل عرض لصورة = توقيع، مفيش أي كاش.
      for (var open = 0; open < 2; open++) {
        for (final path in paths) {
          await sign(path);
        }
      }
      expect(signs, 10);

      // بعد: أول فتحة بتوقّع الخمسة، والتانية بتقرا من الكاش.
      final cache = MediaUrlCache();
      signs = 0;
      for (var open = 0; open < 2; open++) {
        final DateTime now = _start.add(Duration(minutes: open));
        for (final path in paths) {
          if (cache.lookup(path, now: now) != null) continue;
          final String url = await sign(path);
          cache.store(
            path,
            url: url,
            provider: 'b2',
            expiresAt: now.add(const Duration(minutes: 15)),
            now: now,
          );
        }
      }
      expect(signs, 5);
      expect(MediaUrlCache.debugHits, 5);
    });

    test('بعد ربع ساعة التوقيع بيرجع من جديد', () async {
      final cache = MediaUrlCache();
      cache.store(
        'a',
        url: 'u',
        provider: 'b2',
        expiresAt: _start.add(const Duration(minutes: 15)),
        now: _start,
      );
      // الهامش مقصود: اللينك بيتساب قبل ما يموت (٩٠٪ من عمره أو العمر ناقص
      // دقيقة، الأقل). عمر ١٥ دقيقة → آخر استخدام عند ١٣.٥ دقيقة، مش ١٤.
      expect(
        cache.lookup('a', now: _start.add(const Duration(minutes: 13))),
        isNotNull,
      );
      expect(
        cache.lookup('a', now: _start.add(const Duration(minutes: 14))),
        isNull,
        reason: 'جوّه الهامش — اللينك مايتسلمش وهو قرب يموت',
      );
      expect(
        cache.lookup('a', now: _start.add(const Duration(minutes: 15))),
        isNull,
      );
    });
  });
}

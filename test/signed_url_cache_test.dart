import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/signed_url_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// كاش لينكات الصور الموقّعة لازم يعيش بعد reload، وما يرجّعش لينك منتهي.
///
/// قبل الإصلاح: الكاش كان في الذاكرة بس، فأول صورة في كل جلسة على الويب
/// كانت بتستنى نداء شبكة (`signedUrl`) من الأول.
///
/// flutter test test/signed_url_cache_test.dart

const String _path = 'avatar/u1/a.jpg';
const String _storageKey = 'signed_url_cache_v1';

String _jwt(DateTime exp) {
  final String header =
      base64Url.encode(utf8.encode(jsonEncode(<String, String>{'alg': 'HS256'})));
  final String payload = base64Url.encode(utf8.encode(jsonEncode(
    <String, int>{'exp': exp.millisecondsSinceEpoch ~/ 1000},
  )));
  return '$header.$payload.sig';
}

String _urlExpiringAt(DateTime exp) =>
    'https://x.supabase.co/storage/v1/object/sign/$_path?token=${_jwt(exp)}';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  test('لينك صالح بيتحفظ ويرجع من الذاكرة', () async {
    final SignedUrlCache cache = SignedUrlCache.forTest();
    final String url = _urlExpiringAt(DateTime.now().add(const Duration(hours: 1)));

    await cache.put(_path, url);

    expect(cache.peek(_path), url);
    expect(await cache.get(_path), url);
  });

  test('لينك التوكن بتاعه منتهي ما بيتحفظش أصلاً', () async {
    final SignedUrlCache cache = SignedUrlCache.forTest();
    await cache.put(
      _path,
      _urlExpiringAt(DateTime.now().subtract(const Duration(minutes: 5))),
    );

    expect(cache.peek(_path), isNull);
    expect(await cache.get(_path), isNull);
  });

  test('لينك منتهي محفوظ على الجهاز ما بيرجعش', () async {
    final String expiredUrl =
        _urlExpiringAt(DateTime.now().subtract(const Duration(hours: 2)));
    SharedPreferences.setMockInitialValues(<String, Object>{
      _storageKey: jsonEncode(<String, Object>{
        _path: <String, Object>{
          'url': expiredUrl,
          'exp': DateTime.now()
              .subtract(const Duration(hours: 2))
              .millisecondsSinceEpoch,
        },
      }),
    });

    final SignedUrlCache cache = SignedUrlCache.forTest();
    expect(await cache.get(_path), isNull,
        reason: 'المنتهي لازم يتجاب من جديد، مش يتعرض مكسور');
    expect(cache.peek(_path), isNull);
  });

  test('المحفوظ بيرجع بعد إقلاع جديد (reload) من غير شبكة', () async {
    final String url = _urlExpiringAt(DateTime.now().add(const Duration(hours: 1)));
    final SignedUrlCache first = SignedUrlCache.forTest();
    await first.put(_path, url);
    await first.writesDone;

    final SignedUrlCache second = SignedUrlCache.forTest();
    expect(await second.get(_path), url);
  });

  test('لينك من غير توكن JWT بياخد صلاحية افتراضية', () async {
    final SignedUrlCache cache = SignedUrlCache.forTest();
    const String url = 'https://cdn.example.invalid/a.jpg?sig=abc';
    await cache.put(_path, url);
    expect(await cache.get(_path), url);
  });

  test('clear بيمسح الذاكرة والتخزين (خروج من الحساب)', () async {
    final SignedUrlCache cache = SignedUrlCache.forTest();
    await cache.put(
      _path,
      _urlExpiringAt(DateTime.now().add(const Duration(hours: 1))),
    );
    await cache.writesDone;

    await cache.clear();
    await cache.writesDone;

    expect(cache.peek(_path), isNull);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(_storageKey), isNull);

    final SignedUrlCache fresh = SignedUrlCache.forTest();
    expect(await fresh.get(_path), isNull);
  });
}

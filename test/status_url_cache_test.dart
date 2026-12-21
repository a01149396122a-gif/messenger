import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/status_media.dart';

/// كاش لينكات الحالات: لازم يتفضّى وإلا بيكبر مع كل حالة بتتفتح.
void main() {
  const ttl = Duration(minutes: 5);
  DateTime at(int minute) => DateTime(2026, 12, 21, 12, minute);

  test('بيشيل اللينكات اللي عدّت الـTTL', () {
    final cache = <String, ({String url, DateTime at})>{
      'a': (url: 'u1', at: at(0)),
      'b': (url: 'u2', at: at(4)),
    };
    pruneUrlCache(cache, at(6), ttl, 200);
    expect(cache.keys, <String>['b']);
  });

  test('لو فوق السقف بيشيل الأقدم الأول', () {
    final cache = <String, ({String url, DateTime at})>{};
    for (var i = 0; i < 5; i++) {
      cache['k$i'] = (url: 'u', at: at(i));
    }
    pruneUrlCache(cache, at(4), ttl, 3);
    expect(cache.length, 3);
    expect(cache.containsKey('k0'), isFalse);
    expect(cache.containsKey('k1'), isFalse);
    expect(cache.containsKey('k4'), isTrue);
  });

  test('تحت السقف ومفيش منتهي = مفيش حذف', () {
    final cache = <String, ({String url, DateTime at})>{
      'a': (url: 'u', at: at(0)),
    };
    pruneUrlCache(cache, at(1), ttl, 200);
    expect(cache.length, 1);
  });
}

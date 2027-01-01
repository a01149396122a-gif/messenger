// تسجيلات الـservice worker: واحد بس، والقديم بيتشال.
//
// العيب اللي كان: `index.html` كان بيسجّل `sw.js` بس لو مفيش تسجيل على
// نفس الـscope — والتسجيلات القديمة (`preview/b279`, `b283`, `b285`)
// كانت بتفضل مسجّلة للأبد، فالتسجيلات بتتراكم.
//
// بيتشغل بـ: flutter test test/web_sw_registration_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('التسجيل بيمسح التسجيلات اللي مش بتاعة البناء الحالي', () {
    final html = File('web/index.html').readAsStringSync();
    final at = html.indexOf("if ('serviceWorker' in navigator)");
    expect(at, greaterThan(0));
    final block = html.substring(at, html.indexOf('</script>', at));
    expect(block.contains('unregister()'), isTrue,
        reason: 'التسجيلات القديمة لازم تتشال مش تفضل');
    expect(block.contains("var current = new URL('sw.js', location.href).href"),
        isTrue, reason: 'المقارنة على مسار الـSW الحالي نفسه');
  });

  test('مفيش تفعيل تلقائي للـwaiting — قرار sw.js موثّق', () {
    final html = File('web/index.html').readAsStringSync();
    expect(html.contains("postMessage({type: 'SKIP_WAITING'})"), isFalse,
        reason: 'التبديل في نص الجلسة بيعرض شاشة البوت (الجرد: 105540)');
    final sw = File('web/sw.js').readAsStringSync();
    expect(sw.contains('ممنوع ترجّع `skipWaiting()`'), isTrue,
        reason: 'القرار لازم يفضل موثّق في الـSW نفسه');
  });
}

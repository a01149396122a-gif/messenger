import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// الـservice worker ما بياخدش تحكم في تاب شغال.
///
/// كان فيه `skipWaiting()` في `install` و`clients.claim()` في `activate`،
/// فأي بناء جديد كان بيتفعّل في نص الجلسة والمستخدم بيشوف شاشة البوت
/// («بنجهّز التطبيق») وهو بيعمل حاجة تانية (الجرد: 105540). التحديث
/// المفروض يستنى لحد الفتح الجاي.
///
/// flutter test test/web_service_worker_no_hijack_test.dart
void main() {
  late String sw;

  setUpAll(() {
    sw = File('web/sw.js').readAsStringSync();
  });

  /// بيشيل الكومنتات عشان التست ما يقراش شرح القاعدة نفسها.
  String codeOnly(String source) {
    final StringBuffer out = StringBuffer();
    for (final String line in source.split('\n')) {
      final String trimmed = line.trimLeft();
      if (trimmed.startsWith('//')) continue;
      out.writeln(line);
    }
    return out.toString();
  }

  test('مفيش skipWaiting تلقائي في install', () {
    expect(codeOnly(sw).contains('skipWaiting'), isFalse,
        reason: 'skipWaiting بيبدّل النسخة في نص استخدام المستخدم');
  });

  test('مفيش clients.claim في activate', () {
    expect(codeOnly(sw).contains('clients.claim'), isFalse,
        reason: 'claim بيخلي SW جديد ياخد تحكم في تاب شغال');
  });

  test('الـSW لسه بيخدم الملفات (fetch موجود)', () {
    expect(sw.contains("addEventListener('fetch'"), isTrue);
    expect(sw.contains("addEventListener('install'"), isTrue);
    expect(sw.contains("addEventListener('activate'"), isTrue);
  });
}

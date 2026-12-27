// شاشة الإقلاع في غلاف الويب (`web/index.html`): مفيش حالة بلا مخرج.
//
// العيب اللي كان: عند ١٢ ثانية النص بيقول «التحميل بياخد وقت أطول من
// المعتاد، النت بطيء شوية» — ومفيش أي زرار. الزرار كان بيظهر عند ٦٠
// ثانية بس، فبين الاتنين المستخدم قاعد على رسالة بتقول فيه مشكلة من غير
// أي إجراء.
//
// التست بيقرا الملف نفسه (مفيش متصفح في بيئة الاختبار) وبيتحقق إن كل
// موضع بيغيّر نص الحالة لرسالة «فيه مشكلة» بيظهر معاه زرار «جرّب تاني».
//
// بيتشغل بـ: flutter test test/web_boot_screen_action_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final String html = File('web/index.html').readAsStringSync();

  /// كل `setTimeout` جوّه سكربت الإقلاع، بجسمه.
  List<String> bootTimers() {
    final int start = html.indexOf("var done = false;");
    final int end = html.indexOf('flutter_bootstrap.js');
    final String script = html.substring(start, end);
    final List<String> bodies = <String>[];
    var index = 0;
    while (true) {
      final int at = script.indexOf('setTimeout(function', index);
      if (at < 0) break;
      final int close = script.indexOf('}, ', at);
      if (close < 0) break;
      bodies.add(script.substring(at, close));
      index = close + 1;
    }
    return bodies;
  }

  test('زرار «جرّب تاني» موجود في الغلاف', () {
    expect(html.contains('id="boot-retry"'), isTrue);
    expect(html.contains('>جرّب تاني<'), isTrue);
  });

  test('كل رسالة «فيه مشكلة» بيظهر معاها زرار', () {
    final List<String> problem = bootTimers()
        .where((String body) =>
            body.contains('hint.textContent') &&
            (body.contains('وقت أطول') || body.contains('بطيء')))
        .toList();
    expect(problem, isNotEmpty, reason: 'مفيش رسالة «بطيء» في السكربت؟');
    for (final String body in problem) {
      expect(body.contains("retry.style.display = 'inline-block'"), isTrue,
          reason: 'رسالة بتقول فيه مشكلة من غير زرار: $body');
    }
  });

  test('زرار الإقلاع مخفي في البداية وبيظهر بمؤقت', () {
    // مخفي بـCSS في البداية: الإقلاع السريع ما يشوفش زرار مالوش لازمة.
    expect(RegExp(r'#boot\s+\.retry|\.retry\s*\{[^}]*display:\s*none')
            .hasMatch(html),
        isTrue,
        reason: 'الزرار لازم يبقى مخفي في البداية');
  });
}

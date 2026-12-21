import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// حارس: خطوط التطبيق المشحونة بتتحمّل فعلًا في الاختبارات.
///
/// `test/flutter_test_config.dart` بيحمّل Cairo وNotoNaskhArabic من
/// `assets/fonts/...`. لو مسار غلط، الـFontLoader مابيرميش استثناء — بيسيب
/// النص على خط الاختبار الافتراضي (مربعات)، والـgoldens تطلع مربعات وتنجح
/// كأنها اتعملت صح. الاختبار ده بيمنع الرجوع للسكوت ده.
void main() {
  const cairoFiles = <String>[
    'assets/fonts/cairo/Cairo-Regular.ttf',
    'assets/fonts/cairo/Cairo-Medium.ttf',
    'assets/fonts/cairo/Cairo-SemiBold.ttf',
    'assets/fonts/cairo/Cairo-Bold.ttf',
  ];
  const naskhFile = 'assets/fonts/noto_naskh/NotoNaskhArabic-Regular.ttf';

  test('ملفات الخطوط موجودة في مكانها اللي في الريبو', () {
    for (final path in <String>[...cairoFiles, naskhFile]) {
      expect(
        File(path).existsSync(),
        isTrue,
        reason: 'ناقص: $path — مسار الخط في flutter_test_config.dart لازم '
            'يبقى نسبة للريبو مش مسار مطلق.',
      );
    }
  });

  test('Cairo وNotoNaskhArabic اتحمّلوا فعلًا (مقاساتهم مختلفة)', () {
    double widthOf(String family) {
      final painter = TextPainter(
        text: TextSpan(
          text: 'إزيك يا عبدالله، الرسالة وصلت',
          style: TextStyle(fontFamily: family, fontSize: 20),
        ),
        textDirection: TextDirection.rtl,
      )..layout();
      return painter.width;
    }

    final cairo = widthOf('Cairo');
    final naskh = widthOf('NotoNaskhArabic');

    expect(cairo, greaterThan(0));
    // لو أي واحد منهم ما اتحمّلش، الاتنين بيرجعوا لنفس الخط الافتراضي
    // وبيبقى ليهم نفس العرض بالظبط.
    expect(
      cairo,
      isNot(equals(naskh)),
      reason: 'العرضين متساويين: واحد من الخطين بيرجع للخط الافتراضي '
          '(مربعات) — راجع flutter_test_config.dart.',
    );
  });
}

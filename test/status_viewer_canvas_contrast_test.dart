// test-quality: يقيس نسبة تباين ألوان كانفاس العارض — حساب ألوان، مفيش تفاعل.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/theme/app_palette.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/status_tokens.dart';

/// كانفاس عارض الحالة لازم يفضل داكن في كل الباليتات وفي الوضعين.
///
/// العارض بيحط فوق الكانفاس تحكّم أبيض ثابت (`statusMatWhite`): شرايط
/// التقدم، اسم صاحب الحالة ووقته، زرار الإغلاق، زرار «المزيد»، وشريط الرد.
/// قبل كده الوضع الفاتح كان بياخد `textPrimary` كانفاس — والباليتة
/// الافتراضية بتعرّف textPrimary فاتح مهما كان الـbrightness — فالعناصر
/// البيضا كانت بتقع على كانفاس شبه أبيض (تباين ١.٠٥:١) وتختفي.
double _contrast(Color a, Color b) {
  double channel(double c) =>
      c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  double lum(Color c) =>
      0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
  final l1 = lum(a);
  final l2 = lum(b);
  final hi = math.max(l1, l2);
  final lo = math.min(l1, l2);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  for (final palette in AppPalette.presets) {
    for (final brightness in <Brightness>[Brightness.light, Brightness.dark]) {
      final mode = '${palette.name}/${brightness.name}';
      test('كانفاس العارض داكن والتحكم الأبيض مقروء عليه — $mode', () {
        final colors =
            AppTheme.colors(brightness: brightness, palette: palette);
        final tokens = StatusTokens.from(colors, brightness: brightness);

        // 3:1 هو حد WCAG للعناصر غير النصية (1.4.11)، و4.5:1 للنص.
        expect(_contrast(statusMatWhite, tokens.viewerCanvas),
            greaterThanOrEqualTo(4.5),
            reason: 'كانفاس العارض لازم يفضل داكن في $mode');
      });
    }
  }
}

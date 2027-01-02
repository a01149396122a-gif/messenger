import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/design_tokens.dart';

/// نسبة تباين WCAG بين لونين.
double contrast(Color a, Color b) {
  double channel(double c) =>
      c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  final la = 0.2126 * channel(a.r) + 0.7152 * channel(a.g) + 0.0722 * channel(a.b);
  final lb = 0.2126 * channel(b.r) + 0.7152 * channel(b.g) + 0.0722 * channel(b.b);
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  test('design tokens keep the agreed palette', () {
    final dark = AppTheme.emeraldDark;
    final light = AppTheme.emeraldLight;

    // الليلي
    expect(dark.surface, const Color(0xFF0A1715));
    expect(dark.card, const Color(0xFF10201D));
    expect(dark.textPrimary, const Color(0xFFEDF3F1));
    // أخضر فقاعة الصادر في واتساب الداكن `#005C4B` صريح. القيمة القديمة
    // (`#144D37` بشفافية ٠.٨٥) كانت تقريب قبل مطابقة الباليتة، والتوكن
    // اتحدّث بعدها — التست هو اللي كان قاعد.
    expect(dark.bubbleOutgoingBg, const Color(0xFF005C4B));

    // النهاري
    expect(light.surface, const Color(0xFFF4F7F6));
    expect(light.card, const Color(0xFFFFFFFF));
    expect(light.textPrimary, const Color(0xFF111B21));

    // لون العلامة في الاتجاهين
    expect(AppTheme.lightColorScheme.primary, const Color(0xFF006B58));
    expect(AppTheme.darkColorScheme.primary, const Color(0xFF25D3B0));

    // الثيم نفسه: الامتدادات موجودة، والاتجاهين صح.
    final lightTheme = AppTheme.light();
    final darkTheme = AppTheme.dark();

    expect(lightTheme.extension<AppColors>(), isNotNull);
    expect(darkTheme.extension<AppColors>(), isNotNull);
    expect(lightTheme.extension<AppSpacing>(), isNotNull);
    expect(lightTheme.extension<AppTypography>(), isNotNull);
    expect(darkTheme.brightness, Brightness.dark);
    expect(lightTheme.brightness, Brightness.light);

    // مفيش عائلة خط مخصصة: التطبيق بياخد خط النظام زي واتساب، والاختبار
    // الحارس في test/no_custom_fonts_test.dart بيمنع رجوعها.
    expect(
      lightTheme.textTheme.titleMedium?.fontFamily,
      isNot('IBMPlexSansArabic'),
    );

    // متطلبات التباين (WCAG): الحدود 3:1 للمكوّن غير النصي، والنص الباهت
    // لازم يفضل مقروء (4.5:1).
    expect(contrast(dark.textDisabled, dark.surface), greaterThanOrEqualTo(4.5));
    expect(contrast(dark.textSecondary, dark.card), greaterThanOrEqualTo(4.5));
    expect(
      contrast(light.textDisabled, light.surface),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      lightTheme.textTheme.bodyLarge?.leadingDistribution ??
          TextLeadingDistribution.even,
      TextLeadingDistribution.even,
    );
  });
}

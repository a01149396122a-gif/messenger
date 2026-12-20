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
    // الليلي
    expect(AppTokens.dark.bg, const Color(0xFF0B1012));
    expect(AppTokens.dark.surface, const Color(0xFF12191C));
    expect(AppTokens.dark.textPrimary, const Color(0xFFE9EEF0));
    expect(AppTokens.dark.bubbleOutgoing, Tokens.accentCyanSurface);

    // النهاري
    expect(AppTokens.light.bg, const Color(0xFFF4F5F3));
    expect(AppTokens.light.surface, const Color(0xFFFFFFFF));
    expect(AppTokens.light.textPrimary, const Color(0xFF111618));

    // لون العلامة في الاتجاهين
    expect(AppTheme.lightColorScheme.primary, const Color(0xFF006B58));
    expect(AppTheme.darkColorScheme.primary, const Color(0xFF25D3B0));

    // الثيم نفسه: الامتداد موجود، والاتجاهين صح، والخط مطابق لـ pubspec.
    final light = AppTheme.light();
    final dark = AppTheme.dark();

    expect(light.extension<AppTokens>(), isNotNull);
    expect(dark.extension<AppTokens>(), isNotNull);
    expect(dark.brightness, Brightness.dark);
    expect(light.brightness, Brightness.light);

    // مفيش عائلة خط مخصصة: التطبيق بياخد خط النظام زي واتساب، والاختبار
    // الحارس في test/no_custom_fonts_test.dart بيمنع رجوعها.
    expect(
      light.textTheme.titleMedium?.fontFamily,
      isNot('IBMPlexSansArabic'),
    );
    expect(light.textTheme.bodyLarge?.letterSpacing ?? 0.0, 0.0);

    // متطلبات التباين اللي اتفقنا عليها (WCAG): الحد هو اللي بيحمّل 3:1
    // للمكوّن غير النصي، والنص الباهت لازم يفضل مقروء.
    expect(contrast(Tokens.borderSubtle, Tokens.canvas), greaterThanOrEqualTo(3.0));
    expect(contrast(Tokens.textMuted, Tokens.canvas), greaterThanOrEqualTo(4.5));
    expect(contrast(Tokens.textMuted, Tokens.surface1), greaterThanOrEqualTo(4.5));
    expect(contrast(Tokens.textSecondary, Tokens.surface2), greaterThanOrEqualTo(4.5));
    expect(contrast(AppTokens.light.textMuted, AppTokens.light.bg), greaterThanOrEqualTo(4.5));
    expect(
      light.textTheme.bodyLarge?.leadingDistribution ??
          TextLeadingDistribution.even,
      TextLeadingDistribution.even,
    );
  });
}

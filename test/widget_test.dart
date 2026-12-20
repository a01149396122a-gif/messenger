import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:messenger/theme/app_theme.dart';

void main() {
  test('design tokens keep the agreed palette', () {
    // الليلي
    expect(AppTokens.dark.bg, const Color(0xFF0B1012));
    expect(AppTokens.dark.surface, const Color(0xFF12191C));
    expect(AppTokens.dark.textPrimary, const Color(0xFFE9EEF0));
    expect(AppTokens.dark.bubbleOutgoing, const Color(0xFF134232));

    // النهاري
    expect(AppTokens.light.bg, const Color(0xFFF4F5F3));
    expect(AppTokens.light.surface, const Color(0xFFFFFFFF));
    expect(AppTokens.light.textPrimary, const Color(0xFF111618));

    // لون العلامة في الاتجاهين
    expect(AppTheme.lightColorScheme.primary, const Color(0xFF0F7A52));
    expect(AppTheme.darkColorScheme.primary, const Color(0xFF25B87B));

    // الثيم نفسه: الامتداد موجود، والاتجاهين صح، والخط مطابق لـ pubspec.
    final light = AppTheme.light();
    final dark = AppTheme.dark();

    expect(light.extension<AppTokens>(), isNotNull);
    expect(dark.extension<AppTokens>(), isNotNull);
    expect(dark.brightness, Brightness.dark);
    expect(light.brightness, Brightness.light);

    // الخط لازم يطابق اللي في pubspec.yaml وإلا فلاتر بيستخدم الخط الافتراضي.
    expect(AppTheme.fontFamily, 'IBMPlexSansArabic');
    expect(light.textTheme.titleMedium?.fontFamily, 'IBMPlexSansArabic');
    expect(light.textTheme.bodyLarge?.letterSpacing, 0.0);
    expect(
      light.textTheme.bodyLarge?.leadingDistribution,
      TextLeadingDistribution.even,
    );
  });
}

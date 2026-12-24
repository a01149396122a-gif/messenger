import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/app_design.dart';
import 'package:messenger/theme/app_palette.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/chat_colors.dart';
import 'package:messenger/theme/design_tokens.dart';

/// تغيير قيمة واحدة في الإعداد لازم يبان في الشكل، من غير أي خطأ.
void main() {
  test('ألوان الثيم بتيجي من الباليتة، مش من التصميم', () {
    // القرار: `AppDesign` بقى تخطيط وحركة بس — مفيش ألوان فيه. المصدر
    // الوحيد لألوان الواجهة هو `AppPalette` عن طريق `PaletteStore`.
    final ThemeData waDark =
        AppTheme.build(brightness: Brightness.dark, palette: AppPalette.waDark);
    final ThemeData oceanish =
        AppTheme.build(brightness: Brightness.dark, palette: AppPalette.imperialOled);

    expect(waDark.colorScheme.primary, AppPalette.waDark.accent);
    expect(waDark.extension<AppColors>()!.primary, AppPalette.waDark.accent);
    expect(waDark.scaffoldBackgroundColor, AppPalette.waDark.surface);
    expect(oceanish.colorScheme.primary, AppPalette.imperialOled.accent,
        reason: 'تغيير الباليتة لازم يغيّر الثيم فعلًا');
    expect(oceanish.scaffoldBackgroundColor, AppPalette.imperialOled.surface);
  });

  test('تقفيل الحركة من الإعداد بيخلي كل المدد صفر', () {
    final theme = AppTheme.build(
      brightness: Brightness.dark,
      design: defaultDesign.copyWith(motionEnabled: false),
    );
    final motion = theme.extension<AppMotion>()!;
    expect(motion.fast, Duration.zero);
    expect(motion.normal, Duration.zero);
    expect(motion.slow, Duration.zero);
    expect(motion.skeleton, Duration.zero);
  });

  test('اسم التطبيق واللوجو من الإعداد', () {
    expect(appBranding.appName, isNotEmpty);
    const custom = AppBranding(
      appName: 'تجربة',
      tagline: 'سطر',
      logoAsset: null,
      logoIcon: Icons.star,
    );
    expect(custom.appName, 'تجربة');
    expect(custom.logoIcon, Icons.star);
    expect(custom.logoAsset, isNull);
  });

  testWidgets('AppLogo بترسم الأيقونة البديلة لما مفيش صورة', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AppLogo(
            size: 40,
            branding: const AppBranding(
              appName: 'تجربة',
              tagline: 'سطر',
              logoAsset: null,
              logoIcon: Icons.star,
            ),
          ),
        ),
      ),
    );
    expect(find.byType(Icon), findsOneWidget);
    expect(find.byIcon(Icons.star), findsOneWidget);
  });
}

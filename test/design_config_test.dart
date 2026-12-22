import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/app_design.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/chat_colors.dart';
import 'package:messenger/theme/design_tokens.dart';

/// تغيير قيمة واحدة في الإعداد لازم يبان في الشكل، من غير أي خطأ.
void main() {
  test('تغيير لون واحد في الإعداد بيغيّر الثيم والفقاعات', () {
    final base = appDesigns['emerald']!;
    const tweak = Color(0xFF112233);
    final tweaked = base.copyWith(
      light: base.light.copyWith(primary: tweak),
    );

    final theme = AppTheme.build(
      preset: ThemePreset.emerald,
      brightness: Brightness.light,
      design: tweaked,
    );

    expect(theme.colorScheme.primary, tweak);
    expect(theme.extension<AppColors>()!.primary, tweak);
    expect(theme.extension<AppChatColors>()!.sendBtnBg, tweak);
    // والبريست الأصلي ما اتغيرش (الإعداد قيمة مش حالة عامة).
    expect(base.light.primary, AppTheme.emeraldLight.primary);
  });

  test('تقفيل الحركة من الإعداد بيخلي كل المدد صفر', () {
    final base = appDesigns['emerald']!;
    final theme = AppTheme.build(
      preset: ThemePreset.emerald,
      brightness: Brightness.dark,
      design: base.copyWith(motionEnabled: false),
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

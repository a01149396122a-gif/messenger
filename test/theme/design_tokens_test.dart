import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// Replace `messaging_app` with your pubspec.yaml package name.
import 'package:messenger/theme/app_palette.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/design_tokens.dart';

double _contrastRatio(Color foreground, Color background) {
  final l1 = foreground.computeLuminance();
  final l2 = background.computeLuminance();
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

void _verifyPaletteContrast(AppColors c, String label) {
  final pairs = <(String, Color, Color)>[
    ('textPrimary on surface', c.textPrimary, c.surface),
    ('textPrimary on card', c.textPrimary, c.card),
    ('textPrimary on chatCanvas', c.textPrimary, c.chatCanvas),
    ('textSecondary on surface', c.textSecondary, c.surface),
    ('textSecondary on card', c.textSecondary, c.card),
    ('textSecondary on chatCanvas', c.textSecondary, c.chatCanvas),
    // النص المعطّل مستثنى من WCAG 1.4.3 (disabled controls)، فمش بنفرض
    // عليه 4.5:1 — بس لازم يفضل مقروء بشكل معقول، وده اللي بيتقاس تحت.
    ('onPrimary on primary', c.onPrimary, c.primary),
    ('accentGold on surface', c.accentGold, c.surface),
    ('accentGold on card', c.accentGold, c.card),
    ('onAccentGold on accentGold', c.onAccentGold, c.accentGold),
    ('accentGoldOnBubbleOut on bubbleOutgoingBg', c.accentGoldOnBubbleOut,
        c.bubbleOutgoingBg),
    ('primary on card', c.primary, c.card),
    ('primary on surface', c.primary, c.surface),
    ('onSuccess on success', c.onSuccess, c.success),
    ('success on card', c.success, c.card),
    ('onDanger on danger', c.onDanger, c.danger),
    ('danger on card', c.danger, c.card),
    ('onWarning on warning', c.onWarning, c.warning),
    ('warning on card', c.warning, c.card),
    ('bubbleIncomingText on bubbleIncomingBg', c.bubbleIncomingText, c.bubbleIncomingBg),
    ('bubbleIncomingMeta on bubbleIncomingBg', c.bubbleIncomingMeta, c.bubbleIncomingBg),
    ('bubbleIncomingLink on bubbleIncomingBg', c.bubbleIncomingLink, c.bubbleIncomingBg),
    ('bubbleOutgoingText on bubbleOutgoingBg', c.bubbleOutgoingText, c.bubbleOutgoingBg),
    ('bubbleOutgoingMeta on bubbleOutgoingBg', c.bubbleOutgoingMeta, c.bubbleOutgoingBg),
    ('bubbleOutgoingLink on bubbleOutgoingBg', c.bubbleOutgoingLink, c.bubbleOutgoingBg),
    ('tickSent on bubbleOutgoingBg', c.tickSent, c.bubbleOutgoingBg),
    ('tickDelivered on bubbleOutgoingBg', c.tickDelivered, c.bubbleOutgoingBg),
    ('tickRead on bubbleOutgoingBg', c.tickRead, c.bubbleOutgoingBg),
    ('storyLiveText on storyLiveBadge', c.storyLiveText, c.storyLiveBadge),
    ('unreadBadgeText on unreadBadgeBg', c.unreadBadgeText, c.unreadBadgeBg),
    ('unreadBadgeMutedText on unreadBadgeMutedBg', c.unreadBadgeMutedText, c.unreadBadgeMutedBg),
  ];

  for (final (name, fg, bg) in pairs) {
    final ratio = _contrastRatio(fg, bg);
    expect(
      ratio,
      greaterThanOrEqualTo(4.5),
      reason: '[$label] $name contrast is ${ratio.toStringAsFixed(2)}:1 (< 4.5:1)',
    );
  }
  // المعطّل: حد أخف (3:1) — كفاية للتمييز من غير ما ندّعي مطابقة WCAG.
  for (final (String name, Color bg) in <(String, Color)>[
    ('surface', c.surface),
    ('card', c.card),
    ('chatCanvas', c.chatCanvas),
  ]) {
    final double ratio = _contrastRatio(c.textDisabled, bg);
    expect(ratio, greaterThanOrEqualTo(3.0),
        reason: '[$label] textDisabled on $name contrast is '
            '${ratio.toStringAsFixed(2)}:1 (< 3.0:1)');
  }
}

void main() {
  group('Design tokens parity', () {
    {
      test('light and dark expose identical non-null keys', () {
        final lightTheme = AppTheme.build(brightness: Brightness.light);
        final darkTheme = AppTheme.build(brightness: Brightness.dark);

        final lightColors = lightTheme.extension<AppColors>();
        final darkColors = darkTheme.extension<AppColors>();
        expect(lightColors, isNotNull);
        expect(darkColors, isNotNull);
        expect(
          lightColors!.toMap().keys.toSet(),
          equals(darkColors!.toMap().keys.toSet()),
        );

        // الستائر (scrim/mediaScrim) شفافة بطبيعتها، والباقي لازم يكون معتم.
        const translucent = <String>{
          'scrim',
          'mediaScrim',
          'mediaScrimSoft',
          'mediaScrimStrong',
          'onMediaSoft',
          'onMediaBorder',
          'onMediaDim',
          // أدوار الباليت اللي بتتصمم شفافة عن قصد (تظليل خفيف):
          'selectedRowBg',
          'pressedOverlay',
          'border',
          'accentGoldSubtle',
          'accentGoldBorder',
        };
        for (final entry in lightColors.toMap().entries) {
          if (translucent.contains(entry.key)) continue;
          expect(entry.value.a, equals(1.0), reason: 'Light ${entry.key} must be opaque');
        }
        for (final entry in darkColors.toMap().entries) {
          if (translucent.contains(entry.key)) continue;
          expect(entry.value.a, equals(1.0), reason: 'Dark ${entry.key} must be opaque');
        }

        expect(lightTheme.extension<AppTypography>(), isNotNull);
        expect(darkTheme.extension<AppTypography>(), isNotNull);
        expect(lightTheme.extension<AppSpacing>(), isNotNull);
        expect(darkTheme.extension<AppSpacing>(), isNotNull);
        expect(lightTheme.extension<AppRadii>(), isNotNull);
        expect(darkTheme.extension<AppRadii>(), isNotNull);
        expect(lightTheme.extension<AppShadows>(), isNotNull);
        expect(darkTheme.extension<AppShadows>(), isNotNull);
        expect(lightTheme.extension<AppSizes>(), isNotNull);
        expect(darkTheme.extension<AppSizes>(), isNotNull);
        expect(lightTheme.extension<AppMotion>(), isNotNull);
        expect(darkTheme.extension<AppMotion>(), isNotNull);

        expect(
          lightTheme.extension<AppSizes>()!.touchTargetMin,
          greaterThanOrEqualTo(48.0),
        );
      });
    }
  });

  group('WCAG contrast >= 4.5:1', () {
    for (final palette in AppPalette.presets) {
      // الوضع الفاتح مقفول في الواجهة، ودمج باليتة داكنة مع وضع فاتح مش
      // تركيبة حقيقية.
      for (final brightness in <Brightness>[Brightness.dark]) {
        test('${palette.name} ($brightness) passes all foreground/background pairs',
            () {
          final colors = AppTheme.colors(
            brightness: brightness,
            palette: palette,
          );
          _verifyPaletteContrast(colors, '${palette.name}/$brightness');
        });
      }
    }
  });

  group('lerp and copyWith correctness', () {
    test('AppColors.lerp interpolates endpoints, midpoint, and null', () {
      final a = AppTheme.emeraldLight;
      final b = AppTheme.emeraldDark;

      expect(a.lerp(null, 0.5).toMap(), equals(a.toMap()));
      expect(a.lerp(b, 0.0).toMap(), equals(a.toMap()));
      expect(a.lerp(b, 1.0).toMap(), equals(b.toMap()));

      final mid = a.lerp(b, 0.5);
      final aMap = a.toMap();
      final bMap = b.toMap();
      final midMap = mid.toMap();
      for (final key in aMap.keys) {
        expect(
          midMap[key],
          equals(Color.lerp(aMap[key]!, bMap[key]!, 0.5)),
          reason: 'AppColors.lerp mismatch on key "$key"',
        );
      }

      final patched = a.copyWith(primary: const Color(0xFF123456));
      expect(patched.primary, equals(const Color(0xFF123456)));
      expect(patched.surface, equals(a.surface));
    });

    test('AppTypography.lerp interpolates sizes and heights', () {
      final a = AppTypography.standard();
      final b = a.copyWith(
        body: a.body.copyWith(fontSize: 25, height: 1.9),
      );
      expect(a.lerp(b, 0.0).body.fontSize, equals(a.body.fontSize));
      expect(a.lerp(b, 1.0).body.fontSize, equals(25));
      expect(
        a.lerp(b, 0.5).body.fontSize,
        closeTo((a.body.fontSize! + 25) / 2, 0.001),
      );
      expect(
        a.lerp(b, 0.5).body.height,
        closeTo((a.body.height! + 1.9) / 2, 0.001),
      );
    });

    test('AppSpacing, AppRadii, AppSizes lerp linearly', () {
      const sA = AppSpacing.base;
      final sB = sA.copyWith(xs: 8, xxl: 40);
      expect(sA.lerp(sB, 0.0).toMap(), equals(sA.toMap()));
      expect(sA.lerp(sB, 1.0).toMap(), equals(sB.toMap()));
      expect(sA.lerp(sB, 0.5).xs, closeTo(6.0, 0.001));
      expect(sA.lerp(sB, 0.5).xxl, closeTo(36.0, 0.001));

      const rA = AppRadii.base;
      final rB = rA.copyWith(bubble: 24, bubbleTail: 8);
      expect(rA.lerp(rB, 0.5).bubble, closeTo((rA.bubble + 24) / 2, 0.001));
      expect(rA.lerp(rB, 0.5).bubbleTail, closeTo(6.0, 0.001));

      const zA = AppSizes.base;
      // 0.80 هو الأساس بعد مطابقة واتساب، و0.86 هو الهدف، فنص الطريق
      // 0.83. كان 0.82 لأن الأساس كان 0.78.
      final zB = zA.copyWith(avatarMd: 60, messageMaxWidthFraction: 0.86);
      expect(zA.lerp(zB, 0.5).avatarMd, closeTo(56.0, 0.001));
      expect(
        zA.lerp(zB, 0.5).messageMaxWidthFraction,
        closeTo(0.83, 0.001),
      );
    });

    test('AppShadows.lerp interpolates blurRadius and offset', () {
      final a = AppShadows.fromColor(
        const Color(0xFF000000),
        isDark: false,
        accentGold: const Color(0xFFD4AF37),
      );
      final b = a.copyWith(
        card: const <BoxShadow>[
          BoxShadow(color: Color(0x66000000), blurRadius: 14, offset: Offset(0, 6)),
        ],
      );
      expect(a.lerp(b, 0.0).card.first.blurRadius, equals(6));
      expect(a.lerp(b, 1.0).card.first.blurRadius, equals(14));
      expect(a.lerp(b, 0.5).card.first.blurRadius, closeTo(10.0, 0.001));
      expect(a.lerp(b, 0.5).card.first.offset.dy, closeTo(4.0, 0.001));
    });

    test('AppMotion.lerp interpolates durations and switches curves at 0.5', () {
      const a = AppMotion.base;
      final b = a.copyWith(
        normal: const Duration(milliseconds: 400),
        standardCurve: Curves.linear,
      );
      expect(a.lerp(b, 0.0).normal, equals(const Duration(milliseconds: 200)));
      expect(a.lerp(b, 1.0).normal, equals(const Duration(milliseconds: 400)));
      expect(a.lerp(b, 0.5).normal, equals(const Duration(milliseconds: 300)));
      expect(a.lerp(b, 0.4).standardCurve, equals(Curves.fastOutSlowIn));
      expect(a.lerp(b, 0.5).standardCurve, equals(Curves.linear));
    });
  });
}
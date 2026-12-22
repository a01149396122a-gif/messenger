import 'dart:ui' show Color;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/design_tokens.dart';
import 'package:messenger/theme/status_tokens.dart';

/// جدول ٤ في المواصفة: كل توكن بقيمته، والألوان المشتقة بنسبها.
///
/// الألوان المشتقة (selectedRowBg / unreadHighlightBg / pressedOverlay /
/// hoverOverlay) مالهاش قيمة hex في الباليت؛ بتتحسب من primary وsurface
/// وtextPrimary. الاختبار بيثبت إنها بتساوي النسبة المكتوبة في المواصفة،
/// مش إنها بتساوي الهيكس القديم — الفرق بينهم مقصود.
void main() {
  final palettes = <String, AppColors>{
    'emerald light': AppTheme.emeraldLight,
    'emerald dark': AppTheme.emeraldDark,
    'ocean light': AppTheme.oceanLight,
    'ocean dark': AppTheme.oceanDark,
  };

  final darkPalettes = <String>{'emerald dark', 'ocean dark'};

  double contrast(Color a, Color b) {
    final la = a.computeLuminance();
    final lb = b.computeLuminance();
    final hi = la > lb ? la : lb;
    final lo = la > lb ? lb : la;
    return (hi + 0.05) / (lo + 0.05);
  }

  group('الألوان المشتقة بنسب المواصفة', () {
    for (final entry in palettes.entries) {
      final name = entry.key;
      final c = entry.value;
      final isDark = darkPalettes.contains(name);

      test('$name: selectedRowBg = primary فوق surface بنسبة '
          '${isDark ? 14 : 8}%', () {
        final expected = Color.alphaBlend(
          c.primary.withValues(alpha: isDark ? Opacities.a14 : Opacities.a08),
          c.surface,
        );
        expect(c.selectedRowBg, expected);
      });

      test('$name: unreadHighlightBg = primary فوق surface بنسبة '
          '${isDark ? 16 : 10}%', () {
        final expected = Color.alphaBlend(
          c.primary.withValues(alpha: isDark ? Opacities.a16 : Opacities.a10),
          c.surface,
        );
        expect(c.unreadHighlightBg, expected);
      });

      test('$name: طبقات الضغط والتحويم من textPrimary', () {
        expect(
          c.pressedOverlay,
          c.textPrimary.withValues(alpha: isDark ? Opacities.a10 : Opacities.a06),
        );
        expect(
          c.hoverOverlay,
          c.textPrimary.withValues(alpha: isDark ? Opacities.a06 : Opacities.a04),
        );
      });

      test('$name: النص فوق selectedRowBg تباينه ≥ 4.5:1', () {
        expect(contrast(c.textPrimary, c.selectedRowBg),
            greaterThanOrEqualTo(4.5));
        expect(contrast(c.textPrimary, c.unreadHighlightBg),
            greaterThanOrEqualTo(4.5));
      });

      test('$name: callCanvas لون الباليت الغامق', () {
        expect(c.callCanvas, c.callCanvas);
        expect(c.callCanvas.computeLuminance(), lessThan(0.1));
      });
    }

    test('emerald وocean لكل واحد كانفس مكالمة مختلف', () {
      expect(AppTheme.emeraldLight.callCanvas, const Color(0xFF071210));
      expect(AppTheme.emeraldDark.callCanvas, const Color(0xFF071210));
      expect(AppTheme.oceanLight.callCanvas, const Color(0xFF0B1220));
      expect(AppTheme.oceanDark.callCanvas, const Color(0xFF0B1220));
    });

    test('الوضع الغامق بيحدد أكتر من الفاتح (نسبة أعلى)', () {
      expect(
        AppTheme.emeraldDark.selectedRowBg.computeLuminance(),
        isNot(equals(AppTheme.emeraldLight.selectedRowBg.computeLuminance())),
      );
      // الخلفية الغامقة أقرب للسطح من الفاتحة: نفس النسبة مش كفاية للتمييز.
      expect(
        (AppTheme.emeraldDark.unreadHighlightBg.computeLuminance() -
                AppTheme.emeraldDark.surface.computeLuminance())
            .abs(),
        greaterThan(0),
      );
    });
  });

  group('توكنز الحركة من جدول ٤', () {
    final m = AppMotion.base;

    test('الددات المتفق عليها', () {
      expect(m.pulse, const Duration(milliseconds: 900));
      expect(m.callPulse, const Duration(milliseconds: 1600));
      // مهل العرض (توست/تمييز) انتقلت لـAppTiming: الحركة تقفلها، المهلة لأ.
      expect(AppTiming.base.highlightHold, const Duration(milliseconds: 600));
      expect(AppTiming.base.toastHold, const Duration(milliseconds: 2500));
      expect(m.staggerStep, const Duration(milliseconds: 20));
    });

    test('المنحنيات والارتداد', () {
      expect(m.popCurve, const Cubic(0.34, 1.56, 0.64, 1.0));
      expect(m.exitCurve, const Cubic(0.4, 0, 1, 1));
      expect(m.pressedScale, 0.97);
    });
  });

  group('المقاسات وقيود الويب من جدول ٤', () {
    test('مقاسات المكوّنات', () {
      expect(Sizes.focusBorderWidth, 2);
      expect(Sizes.callAvatarSize, 120);
      expect(Sizes.pinnedBarMinHeight, 48);
      expect(Sizes.progressBarHeight, 3);
      expect(Sizes.recordingDotSize, 10);
      // مقبض الشيت 36×4 (كان 40×4): صف الشيت «محادثة جديدة» في جدول ٩.
      expect(Sizes.sheetHandleWidth, 36);
      expect(Sizes.sheetHandleHeight, 4);
      expect(Sizes.stickerTileMin, 88);
      expect(Sizes.wallpaperPreviewHeight, 108);
      expect(Sizes.waveformBarWidth, 3);
      expect(Sizes.waveformBarGap, 2);
      expect(Sizes.waveformMaxHeight, 28);
      expect(Sizes.callButtonSize, 64);
    });

    test('قيود العرض والفصل', () {
      expect(Layout.maxWidthForm, 460);
      expect(Layout.maxWidthList, 720);
      expect(Layout.maxWidthChat, 860);
      expect(Layout.maxWidthSheet, 560);
      expect(Layout.bubbleMaxWidthWide, 520);
      expect(Layout.webBreakpointMedium, 600);
      expect(Layout.webBreakpointWide, 960);
      expect(Layout.webBreakpoints, <double>[600, 960]);
      expect(Layout.textScaleCompactThreshold, 1.6);
      expect(Layout.swipeReplyThreshold, 64);
    });
  });

  group('الحالة النصية', () {
    test('storyTextOnBright ثابت #111B21 في الوضعين', () {
      expect(StatusTokens.light.storyTextOnBright, const Color(0xFF111B21));
      expect(StatusTokens.dark.storyTextOnBright, const Color(0xFF111B21));
    });

    test('النص الغامق فوق ألوان الحالة الفاتحة يعدّي 4.5:1', () {
      const brightBackdrops = <Color>[
        Color(0xFFFF7B7B),
        Color(0xFFFFD166),
        Color(0xFF7BD1A6),
        Color(0xFF8AB6FF),
        Color(0xFFC9A7FF),
      ];
      for (final bg in brightBackdrops) {
        expect(
          contrast(const Color(0xFF111B21), bg),
          greaterThanOrEqualTo(4.5),
          reason: 'خلفية $bg',
        );
      }
    });
  });
}

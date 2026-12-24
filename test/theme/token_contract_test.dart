import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:messenger/design/app_design.dart';
import 'package:messenger/theme/app_palette.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/status_tokens.dart';

/// عقد التوكنز: القيم اللي الشاشات والمكوّنات بتعتمد عليها، مقفولة بتست.
///
/// لو حد غيّر قيمة في `design_tokens.dart` من غير ما يقصد، التست ده بيوقع
/// قبل الشاشات، وأي حد بيبني على التوكنز بيعرف القيمة اللي هيقراها.
double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  test('Layout: سقوف العرض والفواصل', () {
    expect(Layout.maxWidthForm, 460);
    expect(Layout.maxWidthList, 720);
    expect(Layout.maxWidthChat, 860);
    expect(Layout.maxWidthSheet, 560);
    expect(Layout.bubbleMaxWidthWide, 520);
    expect(Layout.webBreakpointMedium, 600);
    expect(Layout.webBreakpointWide, 960);
    expect(Layout.webBreakpoints, const <double>[600, 960]);
    expect(Layout.swipeReplyThreshold, 64);
    expect(Layout.textScaleCompactThreshold, 1.6);
  });

  test('Sizes: مقاسات المكوّنات المستخدمة في الشاشات', () {
    expect(Sizes.touchTargetMin, 48);
    expect(Sizes.listTileMinHeight, 76);
    expect(Sizes.storyRingWidth, 2.5);
    expect(Sizes.storyRingGap, 2);
    expect(Sizes.sendButton, 48);
    expect(Sizes.callAvatarSize, 120);
    expect(Sizes.callButtonSize, 64);
    expect(Sizes.bubbleTailWidth, 8);
    // ٨×١٣ هو ذيل البريف: عرض ٨ وارتفاع ١٣ (كان ١٠).
    expect(Sizes.bubbleTailHeight, 13);
    expect(Sizes.messageGapSameSender, 2);
    expect(Sizes.messageGapDifferentSender, 12);
    expect(Sizes.avatarSm, 40);
    expect(Sizes.borderWidth, 1);
  });

  test('AppMotion.base: المدد والمنحنيات ونسبة الضغط', () {
    const AppMotion m = AppMotion.base;
    // المدد الغالبة في الـAPK: 150 / 200 / 300 (animations.md).
    expect(m.fast, const Duration(milliseconds: 150));
    expect(m.normal, const Duration(milliseconds: 200));
    expect(m.slow, const Duration(milliseconds: 300));
    expect(m.skeleton, const Duration(milliseconds: 1200));
    // مهل العرض بقت في AppTiming ومش بتتأثر بمفتاح الحركة.
    expect(AppTiming.base.storyText, const Duration(seconds: 5));
    expect(AppTiming.base.storyImage, const Duration(seconds: 7));
    expect(m.pulse, const Duration(milliseconds: 900));
    expect(m.callPulse, const Duration(milliseconds: 1600));
    expect(AppTiming.base.highlightHold, const Duration(milliseconds: 600));
    expect(AppTiming.base.toastHold, const Duration(milliseconds: 2500));
    expect(AppTiming.base.stripHold, const Duration(milliseconds: 2500));
    expect(m.staggerStep, const Duration(milliseconds: 20));
    expect(m.pressedScale, 0.97);
    expect(m.locked, isFalse);
  });

  test('AppMotion.disabled: كل مدة صفر وكل منحنى linear ومقياس 1', () {
    const AppMotion m = AppMotion.disabled;
    expect(m.locked, isTrue);
    expect(m.pressedScale, 1);
    for (final Duration d in m.durations) {
      expect(d, Duration.zero);
    }
    expect(m.standardCurve, Curves.linear);
    expect(m.emphasizedCurve, Curves.linear);
    expect(m.decelerateCurve, Curves.linear);
    expect(m.popCurve, Curves.linear);
    expect(m.exitCurve, Curves.linear);
    expect(m.enterCurve, Curves.linear);
  });

  test('باليتات emerald وocean: طبقات التفاعل محسوبة مش شفافة', () {
    final Map<String, AppColors> palettes = <String, AppColors>{
      'emeraldLight': AppTheme.emeraldLight,
      'emeraldDark': AppTheme.emeraldDark,
      'oceanLight': AppTheme.oceanLight,
      'oceanDark': AppTheme.oceanDark,
    };
    palettes.forEach((String name, AppColors c) {
      expect(c.selectedRowBg.a, greaterThan(0), reason: '$name selectedRowBg');
      expect(c.unreadHighlightBg.a, greaterThan(0),
          reason: '$name unreadHighlightBg');
      expect(c.pressedOverlay.a, greaterThan(0), reason: '$name pressedOverlay');
      expect(c.hoverOverlay.a, greaterThan(0), reason: '$name hoverOverlay');
      expect(c.callCanvas.a, 1, reason: '$name callCanvas لازم معتم');
    });
  });

  test('خلفيات الحالة الثمانية: النص الأبيض عليها مقروء', () {
    expect(statusBackgroundColors.length, 8);
    for (final int hex in statusBackgroundColors) {
      final double ratio = _contrast(const Color(0xFFFFFFFF), Color(hex));
      expect(
        ratio,
        greaterThanOrEqualTo(6.3),
        reason: 'خلفية ${hex.toRadixString(16)} مع النص الأبيض = '
            '${ratio.toStringAsFixed(2)}:1',
      );
    }
  });

  test('appStatusBackgrounds: فاتحة، فالنص الغامق هو الصح عليها', () {
    expect(appStatusBackgrounds.length, 5);
    final Color dark = StatusTokens.light.storyTextOnBright;
    for (final Color bg in appStatusBackgrounds) {
      final double white = _contrast(const Color(0xFFFFFFFF), bg);
      final double onDark = _contrast(dark, bg);
      expect(
        white,
        lessThan(4.5),
        reason: 'خلفية ${bg.toARGB32().toRadixString(16)} المفروض فاتحة',
      );
      expect(
        onDark,
        greaterThanOrEqualTo(4.5),
        reason: 'storyTextOnBright على ${bg.toARGB32().toRadixString(16)} = '
            '${onDark.toStringAsFixed(2)}:1',
      );
    }
  });

  test('خلفيات الحالة: أفتح نقطة في التدرّج لسه ≥ 4.5:1 مع الأبيض', () {
    for (final int hex in statusBackgroundColors) {
      final Color lightest =
          statusBackgroundGradient(Color(hex)).colors.first;
      final double ratio = _contrast(const Color(0xFFFFFFFF), lightest);
      expect(
        ratio,
        greaterThanOrEqualTo(4.5),
        reason: 'أفتح نقطة في ${hex.toRadixString(16)} = '
            '${ratio.toStringAsFixed(2)}:1',
      );
    }
  });

  test('الظلال: goldGlow توهج هادي مبني على accentGold', () {
    for (final MapEntry<String, AppColors> e in <String, AppColors>{
      'emeraldLight': AppTheme.emeraldLight,
      'emeraldDark': AppTheme.emeraldDark,
      'oceanLight': AppTheme.oceanLight,
      'oceanDark': AppTheme.oceanDark,
    }.entries) {
      final AppShadows shadows = AppShadows.fromColor(
        e.value.shadowColor,
        isDark: e.key.endsWith('Dark'),
        accentGold: e.value.accentGold,
      );
      expect(shadows.goldGlow, hasLength(1), reason: e.key);
      final BoxShadow glow = shadows.goldGlow.first;
      expect(glow.color.a, lessThanOrEqualTo(0.2), reason: e.key);
      expect(glow.color.r, closeTo(e.value.accentGold.r, 0.001), reason: e.key);
      expect(glow.color.g, closeTo(e.value.accentGold.g, 0.001), reason: e.key);
      expect(glow.blurRadius, greaterThan(0), reason: e.key);
    }
  });

  test('الثيمات: كل بريست ليه التسعة سلوتم كاملة (themes.md)', () {
    const List<String> expected = <String>[
      'accent',
      'badge',
      'link',
      'bubbleIn',
      'bubbleOut',
      'wallpaper',
      'doodleTint',
      'surface',
      'extra',
    ];
    for (final AppPalette p in AppPalette.presets) {
      final Map<String, Color> slots = p.slots.asMap;
      expect(slots.keys.toList(), expected,
          reason: '${p.name}: ترتيب/أسماء السلوتم');
      for (final MapEntry<String, Color> e in slots.entries) {
        // doodleTint بس هو المسموح يكون شفاف: البريستات اللي النقش فيها
        // مقفول بتقولها بشفافية صفر بدل ما تسيب اللون غلط.
        if (e.key == 'doodleTint' && !p.doodle) continue;
        expect(e.value.a, greaterThan(0),
            reason: '${p.name}: السلوت ${e.key} مش شفاف');
      }
      // الفقاعتين والخلفية لازم يكونوا مختلفين، وإلا الثيم مش متمايز.
      expect(p.slots.bubbleIn, isNot(p.slots.bubbleOut), reason: p.name);
      expect(p.slots.wallpaper, isNot(p.slots.bubbleIn), reason: p.name);
    }
  });

  test('الحركة: المدد والمنحنيات على أرقام الـAPK', () {
    expect(AppMotion.base.fast.inMilliseconds, 150);
    expect(AppMotion.base.normal.inMilliseconds, 200);
    expect(AppMotion.base.slow.inMilliseconds, 300);
    // الترتيب لازم يفضل تصاعدي بعد المطابقة.
    expect(AppMotion.base.fast.inMilliseconds,
        lessThan(AppMotion.base.normal.inMilliseconds));
    expect(AppMotion.base.normal.inMilliseconds,
        lessThan(AppMotion.base.slow.inMilliseconds));
    expect(AppMotion.base.standardCurve, Curves.fastOutSlowIn);
    expect(AppMotion.base.emphasizedCurve, const Cubic(0.2, 0.0, 0.0, 1.0));
    expect(AppMotion.base.decelerateCurve, Curves.decelerate);
  });
}

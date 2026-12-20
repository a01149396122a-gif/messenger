// ignore_for_file: deprecated_member_use
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'chat_colors.dart';
import 'design_tokens.dart';
/// Immutable spacing scale adhering strictly to the 4/8/12/16/20/24/32/40 grid.
@immutable
class LegacySpacing {
  const LegacySpacing({
    required this.xs,
    required this.sm,
    required this.md,
    required this.lg,
    required this.xl,
    required this.xxl,
    required this.xxxl,
    required this.huge,
  });

  final double xs; // 4
  final double sm; // 8
  final double md; // 12
  final double lg; // 16
  final double xl; // 20
  final double xxl; // 24
  final double xxxl; // 32
  final double huge; // 40

  static const LegacySpacing standard = LegacySpacing(
    xs: 4,
    sm: 8,
    md: 12,
    lg: 16,
    xl: 20,
    xxl: 24,
    xxxl: 32,
    huge: 40,
  );

  LegacySpacing lerp(LegacySpacing other, double t) => LegacySpacing(
        xs: lerpDouble(xs, other.xs, t)!,
        sm: lerpDouble(sm, other.sm, t)!,
        md: lerpDouble(md, other.md, t)!,
        lg: lerpDouble(lg, other.lg, t)!,
        xl: lerpDouble(xl, other.xl, t)!,
        xxl: lerpDouble(xxl, other.xxl, t)!,
        xxxl: lerpDouble(xxxl, other.xxxl, t)!,
        huge: lerpDouble(huge, other.huge, t)!,
      );
}

/// Immutable corner radius tokens.
@immutable
class LegacyRadii {
  const LegacyRadii({
    required this.none,
    required this.xs,
    required this.sm,
    required this.md,
    required this.lg,
    required this.xl,
    required this.pill,
  });

  final double none; // 0
  final double xs; // 4 (bubble tail corner)
  final double sm; // 8 (thumbnails, tags)
  final double md; // 12 (inputs, icon containers, previews)
  final double lg; // 16 (bubbles, grouped cards, FAB, dialogs)
  final double xl; // 24 (bottom sheets, composer pill)
  final double pill; // 999 (avatars, badges, buttons, search pill)

  static const LegacyRadii standard = LegacyRadii(
    none: 0,
    xs: 4,
    sm: 8,
    md: 12,
    lg: 16,
    xl: 24,
    pill: 999,
  );

  BorderRadius directionalBubble({
    required bool isOutgoing,
    required bool hasTail,
  }) =>
      hasTail
          ? BorderRadiusDirectional.only(
              topStart: Radius.circular(lg),
              topEnd: Radius.circular(lg),
              bottomStart: Radius.circular(isOutgoing ? lg : xs),
              bottomEnd: Radius.circular(isOutgoing ? xs : lg),
            ).resolve(TextDirection.rtl)
          : BorderRadius.circular(lg);

  LegacyRadii lerp(LegacyRadii other, double t) => LegacyRadii(
        none: lerpDouble(none, other.none, t)!,
        xs: lerpDouble(xs, other.xs, t)!,
        sm: lerpDouble(sm, other.sm, t)!,
        md: lerpDouble(md, other.md, t)!,
        lg: lerpDouble(lg, other.lg, t)!,
        xl: lerpDouble(xl, other.xl, t)!,
        pill: lerpDouble(pill, other.pill, t)!,
      );
}

/// Elevation shadow stacks tuned separately for light and dark themes.
@immutable
class LegacyShadows {
  const LegacyShadows({
    required this.level1,
    required this.level2,
    required this.level3,
  });

  final List<BoxShadow> level1; // Bubbles & date chip
  final List<BoxShadow> level2; // Composer bar & floating scroll button
  final List<BoxShadow> level3; // Bottom sheets, dialogs, menus

  static const LegacyShadows light = LegacyShadows(
    level1: <BoxShadow>[
      BoxShadow(color: Color(0x14000000), offset: Offset(0, 1), blurRadius: 2),
    ],
    level2: <BoxShadow>[
      BoxShadow(color: Color(0x1A000000), offset: Offset(0, 2), blurRadius: 8),
    ],
    level3: <BoxShadow>[
      BoxShadow(color: Color(0x24000000), offset: Offset(0, 8), blurRadius: 24),
    ],
  );

  static const LegacyShadows dark = LegacyShadows(
    level1: <BoxShadow>[],
    level2: <BoxShadow>[
      BoxShadow(color: Color(0x59000000), offset: Offset(0, 2), blurRadius: 8),
    ],
    level3: <BoxShadow>[
      BoxShadow(color: Color(0x80000000), offset: Offset(0, 8), blurRadius: 24),
    ],
  );

  LegacyShadows lerp(LegacyShadows other, double t) => LegacyShadows(
        level1: BoxShadow.lerpList(level1, other.level1, t) ?? const <BoxShadow>[],
        level2: BoxShadow.lerpList(level2, other.level2, t) ?? const <BoxShadow>[],
        level3: BoxShadow.lerpList(level3, other.level3, t) ?? const <BoxShadow>[],
      );
}

/// Custom ThemeExtension containing all messaging app tokens.
@immutable
class AppTokens extends ThemeExtension<AppTokens> {
  const AppTokens({
    required this.bg,
    required this.surface,
    required this.surfaceElevated,
    required this.surfaceSubtle,
    required this.border,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.primaryPressed,
    required this.chatBackground,
    required this.chatDateChipBg,
    required this.bubbleOutgoing,
    required this.bubbleOutgoingMeta,
    required this.bubbleIncoming,
    required this.bubbleIncomingMeta,
    required this.tickRead,
    required this.tickDefault,
    required this.unreadBadge,
    required this.onUnreadBadge,
    required this.online,
    required this.warning,
    required this.scrim,
    required this.skeletonBase,
    required this.skeletonHighlight,
    required this.spacing,
    required this.radii,
    required this.shadows,
  });

  final Color bg;
  final Color surface;
  final Color surfaceElevated;
  final Color surfaceSubtle;
  final Color border;
  final Color borderStrong;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color primaryPressed;
  final Color chatBackground;
  final Color chatDateChipBg;
  final Color bubbleOutgoing;
  final Color bubbleOutgoingMeta;
  final Color bubbleIncoming;
  final Color bubbleIncomingMeta;
  final Color tickRead;
  final Color tickDefault;
  final Color unreadBadge;
  final Color onUnreadBadge;
  final Color online;
  final Color warning;
  final Color scrim;
  final Color skeletonBase;
  final Color skeletonHighlight;
  final LegacySpacing spacing;
  final LegacyRadii radii;
  final LegacyShadows shadows;

  static const AppTokens light = AppTokens(
    bg: Color(0xFFF4F5F3),
    surface: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFFCFDFC),
    surfaceSubtle: Color(0xFFEDF0EC),
    border: Color(0xFFE2E6E1),
    borderStrong: Color(0xFFC5CCC4),
    textPrimary: Color(0xFF111618),
    textSecondary: Color(0xFF566166),
    textMuted: Color(0xFF666F73),
    primaryPressed: Color(0xFF0B5E3F),
    chatBackground: Color(0xFFEAE6DF),
    chatDateChipBg: Color(0xFFDDE2DE),
    bubbleOutgoing: Color(0xFFD4F3DF),
    bubbleOutgoingMeta: Color(0xFF3D5B4B),
    bubbleIncoming: Color(0xFFFFFFFF),
    bubbleIncomingMeta: Color(0xFF566166),
    tickRead: Color(0xFF1B85D6),
    tickDefault: Color(0xFF4F6A5B),
    unreadBadge: Color(0xFF0F7A52),
    onUnreadBadge: Color(0xFFFFFFFF),
    online: Color(0xFF16A34A),
    warning: Color(0xFFB45309),
    scrim: Color(0x6B000000),
    skeletonBase: Color(0xFFE7EBE6),
    skeletonHighlight: Color(0xFFF4F6F3),
    spacing: LegacySpacing.standard,
    radii: LegacyRadii.standard,
    shadows: LegacyShadows.light,
  );

  static const AppTokens dark = AppTokens(
    bg: Color(0xFF0B1012),
    surface: Color(0xFF12191C),
    surfaceElevated: Color(0xFF303C43),
    surfaceSubtle: Color(0xFF222D33),
    border: Color(0xFF3A4A53),
    borderStrong: Color(0xFF384952),
    textPrimary: Color(0xFFE9EEF0),
    textSecondary: Color(0xFF9AA6AC),
    textMuted: Color(0xFF88939A),
    primaryPressed: Color(0xFF1E9B67),
    chatBackground: Color(0xFF0D1418),
    chatDateChipBg: Color(0xFF182227),
    bubbleOutgoing: Color(0xFF164634),
    bubbleOutgoingMeta: Color(0xFF8FC2AE),
    bubbleIncoming: Color(0xFF1D272C),
    bubbleIncomingMeta: Color(0xFF9AA6AC),
    tickRead: Color(0xFF4FB6FF),
    tickDefault: Color(0xFF93C4B0),
    unreadBadge: Color(0xFF25B87B),
    onUnreadBadge: Color(0xFF062116),
    online: Color(0xFF22C55E),
    warning: Color(0xFFF59E0B),
    scrim: Color(0x99000000),
    skeletonBase: Color(0xFF1C252A),
    skeletonHighlight: Color(0xFF27343B),
    spacing: LegacySpacing.standard,
    radii: LegacyRadii.standard,
    shadows: LegacyShadows.dark,
  );

  @override
  AppTokens copyWith({
    Color? bg,
    Color? surface,
    Color? surfaceElevated,
    Color? surfaceSubtle,
    Color? border,
    Color? borderStrong,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? primaryPressed,
    Color? chatBackground,
    Color? chatDateChipBg,
    Color? bubbleOutgoing,
    Color? bubbleOutgoingMeta,
    Color? bubbleIncoming,
    Color? bubbleIncomingMeta,
    Color? tickRead,
    Color? tickDefault,
    Color? unreadBadge,
    Color? onUnreadBadge,
    Color? online,
    Color? warning,
    Color? scrim,
    Color? skeletonBase,
    Color? skeletonHighlight,
    LegacySpacing? spacing,
    LegacyRadii? radii,
    LegacyShadows? shadows,
  }) =>
      AppTokens(
        bg: bg ?? this.bg,
        surface: surface ?? this.surface,
        surfaceElevated: surfaceElevated ?? this.surfaceElevated,
        surfaceSubtle: surfaceSubtle ?? this.surfaceSubtle,
        border: border ?? this.border,
        borderStrong: borderStrong ?? this.borderStrong,
        textPrimary: textPrimary ?? this.textPrimary,
        textSecondary: textSecondary ?? this.textSecondary,
        textMuted: textMuted ?? this.textMuted,
        primaryPressed: primaryPressed ?? this.primaryPressed,
        chatBackground: chatBackground ?? this.chatBackground,
        chatDateChipBg: chatDateChipBg ?? this.chatDateChipBg,
        bubbleOutgoing: bubbleOutgoing ?? this.bubbleOutgoing,
        bubbleOutgoingMeta: bubbleOutgoingMeta ?? this.bubbleOutgoingMeta,
        bubbleIncoming: bubbleIncoming ?? this.bubbleIncoming,
        bubbleIncomingMeta: bubbleIncomingMeta ?? this.bubbleIncomingMeta,
        tickRead: tickRead ?? this.tickRead,
        tickDefault: tickDefault ?? this.tickDefault,
        unreadBadge: unreadBadge ?? this.unreadBadge,
        onUnreadBadge: onUnreadBadge ?? this.onUnreadBadge,
        online: online ?? this.online,
        warning: warning ?? this.warning,
        scrim: scrim ?? this.scrim,
        skeletonBase: skeletonBase ?? this.skeletonBase,
        skeletonHighlight: skeletonHighlight ?? this.skeletonHighlight,
        spacing: spacing ?? this.spacing,
        radii: radii ?? this.radii,
        shadows: shadows ?? this.shadows,
      );

  @override
  AppTokens lerp(ThemeExtension<AppTokens>? other, double t) {
    if (other is! AppTokens) return this;
    return AppTokens(
      bg: Color.lerp(bg, other.bg, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t)!,
      surfaceSubtle: Color.lerp(surfaceSubtle, other.surfaceSubtle, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      primaryPressed: Color.lerp(primaryPressed, other.primaryPressed, t)!,
      chatBackground: Color.lerp(chatBackground, other.chatBackground, t)!,
      chatDateChipBg: Color.lerp(chatDateChipBg, other.chatDateChipBg, t)!,
      bubbleOutgoing: Color.lerp(bubbleOutgoing, other.bubbleOutgoing, t)!,
      bubbleOutgoingMeta:
          Color.lerp(bubbleOutgoingMeta, other.bubbleOutgoingMeta, t)!,
      bubbleIncoming: Color.lerp(bubbleIncoming, other.bubbleIncoming, t)!,
      bubbleIncomingMeta:
          Color.lerp(bubbleIncomingMeta, other.bubbleIncomingMeta, t)!,
      tickRead: Color.lerp(tickRead, other.tickRead, t)!,
      tickDefault: Color.lerp(tickDefault, other.tickDefault, t)!,
      unreadBadge: Color.lerp(unreadBadge, other.unreadBadge, t)!,
      onUnreadBadge: Color.lerp(onUnreadBadge, other.onUnreadBadge, t)!,
      online: Color.lerp(online, other.online, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      scrim: Color.lerp(scrim, other.scrim, t)!,
      skeletonBase: Color.lerp(skeletonBase, other.skeletonBase, t)!,
      skeletonHighlight:
          Color.lerp(skeletonHighlight, other.skeletonHighlight, t)!,
      spacing: spacing.lerp(other.spacing, t),
      radii: radii.lerp(other.radii, t),
      shadows: shadows.lerp(other.shadows, t),
    );
  }
}

/// Legacy accessors: [tokens] keeps the pre-token-system surface alive while
/// screens migrate; [texts] is the Material TextTheme.
extension LegacyTokensContext on BuildContext {
  AppTokens get tokens {
    final theme = Theme.of(this);
    return theme.extension<AppTokens>() ??
        (theme.brightness == Brightness.dark
            ? AppTokens.dark
            : AppTokens.light);
  }

  TextTheme get texts => Theme.of(this).textTheme;
}

/// توافق مع أسماء ColorScheme القديمة اللي الشاشات لسه بتستخدمها.
extension AppColorsCompat on AppColors {
  Color get error => danger;
  Color get errorContainer => danger.withValues(alpha: 0.16);
  Color get primaryContainer => primary.withValues(alpha: 0.14);
  Color get onPrimaryContainer => primary;
}

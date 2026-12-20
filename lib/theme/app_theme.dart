import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'chat_colors.dart';

/// Immutable spacing scale adhering strictly to the 4/8/12/16/20/24/32/40 grid.
@immutable
class AppSpacing {
  const AppSpacing({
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

  static const AppSpacing standard = AppSpacing(
    xs: 4,
    sm: 8,
    md: 12,
    lg: 16,
    xl: 20,
    xxl: 24,
    xxxl: 32,
    huge: 40,
  );

  AppSpacing lerp(AppSpacing other, double t) => AppSpacing(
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
class AppRadii {
  const AppRadii({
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

  static const AppRadii standard = AppRadii(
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

  AppRadii lerp(AppRadii other, double t) => AppRadii(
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
class AppShadows {
  const AppShadows({
    required this.level1,
    required this.level2,
    required this.level3,
  });

  final List<BoxShadow> level1; // Bubbles & date chip
  final List<BoxShadow> level2; // Composer bar & floating scroll button
  final List<BoxShadow> level3; // Bottom sheets, dialogs, menus

  static const AppShadows light = AppShadows(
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

  static const AppShadows dark = AppShadows(
    level1: <BoxShadow>[],
    level2: <BoxShadow>[
      BoxShadow(color: Color(0x59000000), offset: Offset(0, 2), blurRadius: 8),
    ],
    level3: <BoxShadow>[
      BoxShadow(color: Color(0x80000000), offset: Offset(0, 8), blurRadius: 24),
    ],
  );

  AppShadows lerp(AppShadows other, double t) => AppShadows(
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
  final AppSpacing spacing;
  final AppRadii radii;
  final AppShadows shadows;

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
    spacing: AppSpacing.standard,
    radii: AppRadii.standard,
    shadows: AppShadows.light,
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
    spacing: AppSpacing.standard,
    radii: AppRadii.standard,
    shadows: AppShadows.dark,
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
    AppSpacing? spacing,
    AppRadii? radii,
    AppShadows? shadows,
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

/// Convenience BuildContext accessors for tokens, scheme, and text styles.
extension AppTokensContext on BuildContext {
  /// بترجع توكنز الثيم، ولو الودجت اترسمت بره ثيم التطبيق (حوار مخصص،
  /// أو شجرة اختبار) بترجع المجموعة المطابقة للاتجاه الحالي بدل ما تقع.
  AppTokens get tokens {
    final theme = Theme.of(this);
    return theme.extension<AppTokens>() ??
        (theme.brightness == Brightness.dark
            ? AppTokens.dark
            : AppTokens.light);
  }
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get texts => Theme.of(this).textTheme;
}

/// Unified theme factory for the Arabic-first RTL messaging application.
abstract final class AppTheme {
  /// بنسيب العيلة فاضية عن قصد: التطبيق بياخد خط النظام زي واتساب
  /// (Roboto + خط النظام العربي)، فمفيش ملفات خط في الـAPK ولا مقاسات
  /// مختلفة بين الأجهزة.
  static const String? fontFamily = null;

  static const ColorScheme lightColorScheme = ColorScheme(
    brightness: Brightness.light,
    primary: Color(0xFF0F7A52),
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFFD9F0E6),
    onPrimaryContainer: Color(0xFF073B27),
    secondary: Color(0xFF3E6354),
    onSecondary: Color(0xFFFFFFFF),
    secondaryContainer: Color(0xFFEDF0EC),
    onSecondaryContainer: Color(0xFF111618),
    tertiary: Color(0xFF1B85D6),
    onTertiary: Color(0xFFFFFFFF),
    tertiaryContainer: Color(0xFFDCEEFF),
    onTertiaryContainer: Color(0xFF0A3A63),
    error: Color(0xFFC93636),
    onError: Color(0xFFFFFFFF),
    errorContainer: Color(0xFFFBE9E9),
    onErrorContainer: Color(0xFF7A1B1B),
    surface: Color(0xFFFFFFFF),
    onSurface: Color(0xFF111618),
    onSurfaceVariant: Color(0xFF566166),
    outline: Color(0xFFC5CCC4),
    outlineVariant: Color(0xFFE2E6E1),
    shadow: Color(0xFF000000),
    scrim: Color(0x6B000000),
    inverseSurface: Color(0xFF1C252A),
    onInverseSurface: Color(0xFFE9EEF0),
    inversePrimary: Color(0xFF25B87B),
    surfaceContainerLowest: Color(0xFFFFFFFF),
    surfaceContainerLow: Color(0xFFFCFDFC),
    surfaceContainer: Color(0xFFF4F5F3),
    surfaceContainerHigh: Color(0xFFEDF0EC),
    surfaceContainerHighest: Color(0xFFE2E6E1),
  );

  static const ColorScheme darkColorScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: Color(0xFF25B87B),
    onPrimary: Color(0xFF062116),
    primaryContainer: Color(0xFF123326),
    onPrimaryContainer: Color(0xFFA7E8CC),
    secondary: Color(0xFF8FC2AE),
    onSecondary: Color(0xFF0B241A),
    secondaryContainer: Color(0xFF222D33),
    onSecondaryContainer: Color(0xFFE9EEF0),
    tertiary: Color(0xFF4FB6FF),
    onTertiary: Color(0xFF042742),
    tertiaryContainer: Color(0xFF0F3552),
    onTertiaryContainer: Color(0xFFCBE8FF),
    error: Color(0xFFF06464),
    onError: Color(0xFF2C0707),
    errorContainer: Color(0xFF3D1A1A),
    onErrorContainer: Color(0xFFFFD6D6),
    surface: Color(0xFF12191C),
    onSurface: Color(0xFFE9EEF0),
    onSurfaceVariant: Color(0xFF9AA6AC),
    outline: Color(0xFF384952),
    outlineVariant: Color(0xFF26333A),
    shadow: Color(0xFF000000),
    scrim: Color(0x99000000),
    inverseSurface: Color(0xFFE9EEF0),
    onInverseSurface: Color(0xFF111618),
    inversePrimary: Color(0xFF0F7A52),
    surfaceContainerLowest: Color(0xFF0B1012),
    surfaceContainerLow: Color(0xFF12191C),
    surfaceContainer: Color(0xFF172024),
    surfaceContainerHigh: Color(0xFF1C252A),
    surfaceContainerHighest: Color(0xFF222D33),
  );

  static ThemeData light() => _build(lightColorScheme, AppTokens.light);
  static ThemeData dark() => _build(darkColorScheme, AppTokens.dark);

  // ===== أسماء قديمة لسه شاشات قديمة بتستخدمها =====
  // بتتحول لثوابت الثيم الجديدة واحدة واحدة مع كل شاشة، وبعدها بتتشال.
  static const Color seed = Color(0xFF0F7A52);
  static const Color canvas = Color(0xFF0B1012);
  static const Color textMain = Color(0xFFE9EEF0);
  static const Color textMuted = Color(0xFF9AA6AC);
  static const Color bubbleMine = Color(0xFF134232);
  static const Color bubbleOther = Color(0xFF1D272C);
  static const Color crimson = Color(0xFFF06464);
  static const double radius = 16;

  static TextTheme _buildTextTheme(AppTokens tokens) {
    const leading = TextLeadingDistribution.even;
    TextStyle style({
      required double size,
      required FontWeight weight,
      required double height,
      required Color color,
      List<FontFeature>? fontFeatures,
    }) =>
        TextStyle(
          fontFamily: fontFamily,
          fontSize: size,
          fontWeight: weight,
          height: height,
          letterSpacing: 0.0, // Critical: preserve Arabic ligatures
          leadingDistribution: leading,
          color: color,
          fontFeatures: fontFeatures,
        );

    return TextTheme(
      displayLarge: style(
        size: 28,
        weight: FontWeight.w700,
        height: 1.43,
        color: tokens.textPrimary,
      ),
      headlineSmall: style(
        size: 22,
        weight: FontWeight.w700,
        height: 1.45,
        color: tokens.textPrimary,
      ),
      titleLarge: style(
        size: 18,
        weight: FontWeight.w600,
        height: 1.44,
        color: tokens.textPrimary,
      ),
      titleMedium: style(
        size: 16,
        weight: FontWeight.w600,
        height: 1.50,
        color: tokens.textPrimary,
      ),
      bodyLarge: style(
        size: 15,
        weight: FontWeight.w400,
        height: 1.53,
        color: tokens.textPrimary,
      ),
      bodyMedium: style(
        size: 14,
        weight: FontWeight.w400,
        height: 1.50,
        color: tokens.textSecondary,
      ),
      bodySmall: style(
        size: 12,
        weight: FontWeight.w400,
        height: 1.42,
        color: tokens.textSecondary,
      ),
      labelLarge: style(
        size: 14,
        weight: FontWeight.w600,
        height: 1.43,
        color: tokens.textPrimary,
      ),
      labelMedium: style(
        size: 12,
        weight: FontWeight.w500,
        height: 1.50,
        color: tokens.textSecondary,
      ),
      labelSmall: style(
        size: 11,
        weight: FontWeight.w500,
        height: 1.36,
        color: tokens.textSecondary,
        fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
      ),
    );
  }

  static ThemeData _build(ColorScheme scheme, AppTokens tokens) {
    final textTheme = _buildTextTheme(tokens);
    final isDark = scheme.brightness == Brightness.dark;
    final radii = tokens.radii;
    final spacing = tokens.spacing;

    final overlayStyle = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: tokens.surface,
      systemNavigationBarIconBrightness:
          isDark ? Brightness.light : Brightness.dark,
      systemNavigationBarDividerColor: Colors.transparent,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: scheme.brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: tokens.bg,
      textTheme: textTheme,
      splashFactory: InkRipple.splashFactory,
      extensions: <ThemeExtension<dynamic>>[
        tokens,
        // ألوان شاشة المحادثة بتتسجّل مع الثيم نفسه، فأي شاشة شات بتاخد
        // الباليت الصح من غير شرط على وضع الإضاءة.
        isDark ? AppChatColors.dark : AppChatColors.light,
      ],
      appBarTheme: AppBarTheme(
        backgroundColor: tokens.surface,
        foregroundColor: tokens.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleSpacing: spacing.xs,
        toolbarHeight: 56,
        systemOverlayStyle: overlayStyle,
        titleTextStyle: textTheme.titleLarge,
        iconTheme: IconThemeData(color: tokens.textPrimary, size: 24),
        actionsIconTheme: IconThemeData(color: tokens.textPrimary, size: 24),
      ),
      dividerTheme: DividerThemeData(
        color: tokens.border,
        thickness: 0.75,
        space: 0.75,
      ),
      cardTheme: CardThemeData(
        color: tokens.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        surfaceTintColor: Colors.transparent,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radii.lg),
          side: BorderSide(color: tokens.border, width: 0.75),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: tokens.surfaceElevated,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radii.lg),
          side: BorderSide(color: tokens.border, width: 0.75),
        ),
        titleTextStyle: textTheme.titleLarge,
        contentTextStyle: textTheme.bodyMedium,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: tokens.surface,
        modalBackgroundColor: tokens.surface,
        surfaceTintColor: Colors.transparent,
        modalBarrierColor: tokens.scrim,
        elevation: 0,
        showDragHandle: false,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(radii.xl)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: tokens.surfaceElevated,
        surfaceTintColor: Colors.transparent,
        elevation: isDark ? 0 : 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radii.md),
          side: BorderSide(color: tokens.border, width: 0.75),
        ),
        textStyle: textTheme.bodyLarge,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll<Size>(Size(96, 48)),
          padding: WidgetStatePropertyAll<EdgeInsets>(
            EdgeInsets.symmetric(horizontal: spacing.xxl),
          ),
          shape: WidgetStatePropertyAll<OutlinedBorder>(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radii.pill),
            ),
          ),
          elevation: const WidgetStatePropertyAll<double>(0),
          textStyle: WidgetStatePropertyAll<TextStyle?>(textTheme.labelLarge),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return tokens.surfaceSubtle;
            }
            if (states.contains(WidgetState.pressed)) {
              return tokens.primaryPressed;
            }
            return scheme.primary;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return tokens.textMuted;
            }
            return scheme.onPrimary;
          }),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll<Size>(Size(96, 48)),
          padding: WidgetStatePropertyAll<EdgeInsets>(
            EdgeInsets.symmetric(horizontal: spacing.xl),
          ),
          shape: WidgetStatePropertyAll<OutlinedBorder>(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radii.pill),
            ),
          ),
          textStyle: WidgetStatePropertyAll<TextStyle?>(textTheme.labelLarge),
          side: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return BorderSide(color: tokens.border, width: 1);
            }
            if (states.contains(WidgetState.pressed)) {
              return BorderSide(color: scheme.primary, width: 1);
            }
            return BorderSide(color: tokens.borderStrong, width: 1);
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return tokens.textMuted;
            }
            return tokens.textPrimary;
          }),
          overlayColor: WidgetStatePropertyAll<Color>(
            scheme.primaryContainer.withValues(alpha: 0.40),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll<Size>(Size(64, 40)),
          tapTargetSize: MaterialTapTargetSize.padded,
          padding: WidgetStatePropertyAll<EdgeInsets>(
            EdgeInsets.symmetric(horizontal: spacing.md),
          ),
          shape: WidgetStatePropertyAll<OutlinedBorder>(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radii.sm),
            ),
          ),
          textStyle: WidgetStatePropertyAll<TextStyle?>(textTheme.labelLarge),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return tokens.textMuted;
            }
            return scheme.primary;
          }),
          overlayColor: WidgetStatePropertyAll<Color>(
            scheme.primaryContainer.withValues(alpha: 0.45),
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll<Size>(Size(44, 44)),
          tapTargetSize: MaterialTapTargetSize.padded,
          padding: WidgetStatePropertyAll<EdgeInsets>(EdgeInsets.all(spacing.sm)),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return tokens.textMuted;
            }
            return tokens.textPrimary;
          }),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        elevation: isDark ? 0 : 2,
        highlightElevation: isDark ? 0 : 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radii.lg),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: tokens.surfaceSubtle,
        isDense: true,
        // حشوة علوية أكبر من السفلية عشان الـ label العائم يقعد جوه الحقل
        // بدل ما يتقصّ على حرفه (كان بيبان نصه برّه الحقل عند الكتابة).
        contentPadding: EdgeInsets.only(
          top: spacing.xl,
          bottom: spacing.md,
          left: spacing.lg,
          right: spacing.lg,
        ),
        floatingLabelBehavior: FloatingLabelBehavior.auto,
        hintStyle: textTheme.bodyMedium?.copyWith(color: tokens.textMuted),
        labelStyle: textTheme.bodyMedium?.copyWith(color: tokens.textSecondary),
        errorStyle: textTheme.bodySmall?.copyWith(color: scheme.error),
        // حد شعري خفيف في الحالة العادية: الـ label العائم بيقعد على الحد،
        // فلو الحد مش موجود الـ label بيبان عايم في نص الصفحة.
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radii.md),
          borderSide: BorderSide(color: tokens.border, width: 0.75),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radii.md),
          borderSide: BorderSide(color: tokens.border, width: 0.75),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radii.md),
          borderSide: BorderSide(color: scheme.primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radii.md),
          borderSide: BorderSide(color: scheme.error, width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radii.md),
          borderSide: BorderSide(color: scheme.error, width: 1.5),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radii.md),
          borderSide: BorderSide(color: tokens.border, width: 1),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: tokens.surfaceSubtle,
        selectedColor: scheme.primaryContainer,
        disabledColor: tokens.surfaceSubtle.withValues(alpha: 0.55),
        side: BorderSide.none,
        showCheckmark: false,
        padding: EdgeInsets.symmetric(horizontal: spacing.md, vertical: 0),
        labelPadding: EdgeInsets.zero,
        labelStyle: textTheme.labelMedium!,
        secondaryLabelStyle: textTheme.labelMedium!.copyWith(
          color: scheme.onPrimaryContainer,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radii.pill),
        ),
      ),
      listTileTheme: ListTileThemeData(
        minVerticalPadding: spacing.md,
        contentPadding: EdgeInsets.symmetric(horizontal: spacing.lg),
        horizontalTitleGap: spacing.md,
        iconColor: tokens.textSecondary,
        titleTextStyle: textTheme.bodyLarge?.copyWith(
          fontWeight: FontWeight.w500,
        ),
        subtitleTextStyle: textTheme.bodySmall,
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 68,
        backgroundColor: tokens.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        indicatorColor: scheme.primaryContainer,
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radii.pill),
        ),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 24,
            color: selected ? scheme.onPrimaryContainer : tokens.textSecondary,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return textTheme.labelSmall?.copyWith(
            color: selected ? tokens.textPrimary : tokens.textSecondary,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          );
        }),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return scheme.onPrimary;
          return tokens.surface;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return scheme.primary;
          return tokens.borderStrong;
        }),
        trackOutlineColor:
            const WidgetStatePropertyAll<Color>(Colors.transparent),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: scheme.onInverseSurface,
        ),
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radii.md),
        ),
      ),
    );
  }
}

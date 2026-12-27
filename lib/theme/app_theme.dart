import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'design_tokens.dart';
import '../design/app_design.dart';
import 'status_tokens.dart';
import 'app_palette.dart';
import 'chat_colors.dart';
import 'palette_store.dart';

export 'design_tokens.dart';

/// ألوان السمة بتتغيّر من `PaletteStore.current` (شوف `AppPalette`)،
/// والتخطيط/الحركة من `activeDesign`. مفيش محور تالت للثيم.

/// ثيم شاشة المحادثة: نفس الثيم بس بخط Noto Naskh للعربي.
///
/// عيلة الخط بتتحدد في طبقة الثيم بس (قاعدة `no_custom_fonts_test`)،
/// فالشاشة بتنادي الدالة دي بدل ما تكتب `fontFamily` بنفسها.
ThemeData chatTheme(BuildContext context) {
  final base = Theme.of(context);
  return base.copyWith(
    textTheme: base.textTheme.apply(
      fontFamily: AppFonts.chatFamily,
      // نفس سبب withChatFont: Naskh مفيهوش لاتيني، والبديل بيمنع
      // سقوط النص الإنجليزي لخط سيريف على الويب.
      fontFamilyFallback: AppFonts.chatFallback,
    ),
  );
}

class AppTheme {
  const AppTheme._();

  static const AppColors _emeraldLightBase = AppColors(
    surface: Color(0xFFF4F7F6),
    chatCanvas: Color(0xFFECEAE2),
    card: Color(0xFFFFFFFF),
    border: Color(0xFF7B8C87),
    textPrimary: Color(0xFF111B21),
    textSecondary: Color(0xFF37444C),
    textDisabled: Color(0xFF57636B),
    primary: Color(0xFF006B58),
    onPrimary: Color(0xFFFFFFFF),
    accentGold: Color(0xFF7A5900),
    onAccentGold: Color(0xFFFFFFFF),
    accentGoldBorder: Color(0xFF99781D),
    accentGoldSubtle: Color(0xFFFBF6E8),
    accentGoldOnBubbleOut: Color(0xFF7A5900),
    success: Color(0xFF166534),
    onSuccess: Color(0xFFFFFFFF),
    danger: Color(0xFFB42318),
    onDanger: Color(0xFFFFFFFF),
    warning: Color(0xFF92400E),
    onWarning: Color(0xFFFFFFFF),
    bubbleIncomingBg: Color(0xFFFFFFFF),
    bubbleIncomingText: Color(0xFF111B21),
    bubbleIncomingMeta: Color(0xFF33424A),
    bubbleIncomingLink: Color(0xFF006B58),
    bubbleOutgoingBg: Color(0xFFD9FDD3),
    bubbleOutgoingText: Color(0xFF111B21),
    bubbleOutgoingMeta: Color(0xFF1F2B24),
    bubbleOutgoingLink: Color(0xFF004D40),
    tickSent: Color(0xFF5F6F68),
    tickDelivered: Color(0xFF3C5348),
    tickRead: Color(0xFF0169A6),
    storyRingUnseen: Color(0xFF006B58),
    storyRingSeen: Color(0xFF6E7B82),
    storyRingCloseFriends: Color(0xFF6D28D9),
    storyLiveBadge: Color(0xFFB42318),
    storyLiveText: Color(0xFFFFFFFF),
    unreadBadgeBg: Color(0xFF006B58),
    unreadBadgeText: Color(0xFFFFFFFF),
    unreadBadgeMutedBg: Color(0xFF5A676F),
    unreadBadgeMutedText: Color(0xFFFFFFFF),
    skeletonBase: Color(0xFFC8D1CB),
    skeletonHighlight: Color(0xFFE4E9E6),
    shadowColor: Color(0xFF0B141A),
    onMedia: Color(0xFFFFFFFF),
    mediaScrim: Color(0x66000000),
    scrim: Color(0x66000000),
    mediaScrimSoft: Color(0x33000000),
    mediaScrimStrong: Color(0xA6000000),
    onMediaSoft: Color(0x29FFFFFF),
    onMediaBorder: Color(0x4DFFFFFF),
    onMediaDim: Color(0xB3FFFFFF),
    dangerOnMedia: Color(0xFFFFB3B3),
    mediaCanvas: Color(0xFF111815),
    callCanvas: Color(0xFF071210),
    storyTextOnBright: Color(0xFF111B21),

    // الأربعة دول مش قيم ثابتة: بيتحسبوا من primary/surface/textPrimary
    // في _withTints تحت، عشان يفضلوا صح لو الباليت اتغيّر.
    // طبقة الضغط: أسود ٨٪. كانت شفافة تمامًا، فـPressable ماكانش
    // بيرسم أي رد، والوحيد اللي كان بيبان هو highlight الـMaterial الرمادي.
    pressedOverlay: Color(0x14000000),
    hoverOverlay: Color(0x00000000),
    selectedRowBg: Color(0x00000000),
    unreadHighlightBg: Color(0x00000000),
  );

  static final AppColors emeraldLight =
      _withTints(_emeraldLightBase, isDark: false);

  static const AppColors _emeraldDarkBase = AppColors(
    surface: Color(0xFF0A1715),
    chatCanvas: Color(0xFF081311),
    card: Color(0xFF10201D),
    border: Color(0xFF56706A),
    textPrimary: Color(0xFFEDF3F1),
    textSecondary: Color(0xFFB2C2BE),
    textDisabled: Color(0xFF849994),
    primary: Color(0xFF25D3B0),
    onPrimary: Color(0xFF06201B),
    accentGold: Color(0xFFD4AF37),
    onAccentGold: Color(0xFF0B141A),
    accentGoldBorder: Color(0xFF9E8230),
    accentGoldSubtle: Color(0xFF191810),
    accentGoldOnBubbleOut: Color(0xFFF2D272),
    success: Color(0xFF4ADE80),
    onSuccess: Color(0xFF052E16),
    danger: Color(0xFFF87171),
    onDanger: Color(0xFF2B0808),
    warning: Color(0xFFFBBF24),
    onWarning: Color(0xFF291A02),
    // نفس ألوان واتساب الداكن بالحرف: الواردة رمادي-أزرق والصادرة أخضر.
    // قبل كده الاتنين كانوا أخضر غامق قريب جدًا، فالمستخدم (والفحص) مكانش
    // بيفرّق بين الصادرة والواردة غير بالمحاذاة. والصادرة كانت بـalpha 0.85
    // فبتتلوّن حسب النقش اللي وراها — بقيت معتمة وثابتة.
    bubbleIncomingBg: Color(0xFF202C33),
    bubbleIncomingText: Color(0xFFE9EDEF),
    bubbleIncomingMeta: Color(0xFF8696A0),
    bubbleIncomingLink: Color(0xFF53BDEB),
    bubbleOutgoingBg: Color(0xFF005C4B),
    bubbleOutgoingText: Color(0xFFF2FAF7),
    bubbleOutgoingMeta: Color(0xFFCBE3DC),
    bubbleOutgoingLink: Color(0xFF99F6E4),
    tickSent: Color(0xFF9FD3C4),
    tickDelivered: Color(0xFFE6FBF3),
    tickRead: Color(0xFF7FD8FF),
    storyRingUnseen: Color(0xFF25D3B0),
    storyRingSeen: Color(0xFF5C6C75),
    storyRingCloseFriends: Color(0xFFC4B5FD),
    storyLiveBadge: Color(0xFFF87171),
    storyLiveText: Color(0xFF2B0808),
    unreadBadgeBg: Color(0xFF25D3B0),
    unreadBadgeText: Color(0xFF06201B),
    unreadBadgeMutedBg: Color(0xFF8696A0),
    unreadBadgeMutedText: Color(0xFF0B141A),
    skeletonBase: Color(0xFF26333B),
    skeletonHighlight: Color(0xFF35454F),
    shadowColor: Color(0xFF000000),
    onMedia: Color(0xFFFFFFFF),
    mediaScrim: Color(0x8C000000),
    scrim: Color(0x8C000000),
    mediaScrimSoft: Color(0x33000000),
    mediaScrimStrong: Color(0xB3000000),
    onMediaSoft: Color(0x29FFFFFF),
    onMediaBorder: Color(0x4DFFFFFF),
    onMediaDim: Color(0xB3FFFFFF),
    dangerOnMedia: Color(0xFFFFB3B3),
    mediaCanvas: Color(0xFF111815),
    callCanvas: Color(0xFF071210),
    storyTextOnBright: Color(0xFF111B21),

    // الأربعة دول مش قيم ثابتة: بيتحسبوا من primary/surface/textPrimary
    // في _withTints تحت، عشان يفضلوا صح لو الباليت اتغيّر.
    // طبقة الضغط: أسود ٨٪. كانت شفافة تمامًا، فـPressable ماكانش
    // بيرسم أي رد، والوحيد اللي كان بيبان هو highlight الـMaterial الرمادي.
    pressedOverlay: Color(0x14000000),
    hoverOverlay: Color(0x00000000),
    selectedRowBg: Color(0x00000000),
    unreadHighlightBg: Color(0x00000000),
  );

  static final AppColors emeraldDark =
      _withTints(_emeraldDarkBase, isDark: true);

  static const AppColors _oceanLightBase = AppColors(
    surface: Color(0xFFF4F7FB),
    chatCanvas: Color(0xFFE6EDF5),
    card: Color(0xFFFFFFFF),
    border: Color(0xFF7F8C9D),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF334155),
    textDisabled: Color(0xFF556270),
    primary: Color(0xFF1D4ED8),
    onPrimary: Color(0xFFFFFFFF),
    accentGold: Color(0xFF7A5900),
    onAccentGold: Color(0xFFFFFFFF),
    accentGoldBorder: Color(0xFF99781D),
    accentGoldSubtle: Color(0xFFFBF6E8),
    accentGoldOnBubbleOut: Color(0xFF7A5900),
    success: Color(0xFF166534),
    onSuccess: Color(0xFFFFFFFF),
    danger: Color(0xFFB42318),
    onDanger: Color(0xFFFFFFFF),
    warning: Color(0xFF92400E),
    onWarning: Color(0xFFFFFFFF),
    bubbleIncomingBg: Color(0xFFFFFFFF),
    bubbleIncomingText: Color(0xFF0F172A),
    bubbleIncomingMeta: Color(0xFF334155),
    bubbleIncomingLink: Color(0xFF1D4ED8),
    bubbleOutgoingBg: Color(0xFFDBEAFE),
    bubbleOutgoingText: Color(0xFF0F172A),
    bubbleOutgoingMeta: Color(0xFF334155),
    bubbleOutgoingLink: Color(0xFF1E40AF),
    tickSent: Color(0xFF334155),
    tickDelivered: Color(0xFF334155),
    tickRead: Color(0xFF1D4ED8),
    storyRingUnseen: Color(0xFF1D4ED8),
    storyRingSeen: Color(0xFF64748B),
    storyRingCloseFriends: Color(0xFF6D28D9),
    storyLiveBadge: Color(0xFFB42318),
    storyLiveText: Color(0xFFFFFFFF),
    unreadBadgeBg: Color(0xFF1D4ED8),
    unreadBadgeText: Color(0xFFFFFFFF),
    unreadBadgeMutedBg: Color(0xFF475569),
    unreadBadgeMutedText: Color(0xFFFFFFFF),
    skeletonBase: Color(0xFFC3CDDA),
    skeletonHighlight: Color(0xFFE2E9F1),
    shadowColor: Color(0xFF0F172A),
    onMedia: Color(0xFFFFFFFF),
    mediaScrim: Color(0x66000000),
    scrim: Color(0x66000000),
    mediaScrimSoft: Color(0x33000000),
    mediaScrimStrong: Color(0xA6000000),
    onMediaSoft: Color(0x29FFFFFF),
    onMediaBorder: Color(0x4DFFFFFF),
    onMediaDim: Color(0xB3FFFFFF),
    dangerOnMedia: Color(0xFFFFB3B3),
    mediaCanvas: Color(0xFF111815),
    callCanvas: Color(0xFF0B1220),
    storyTextOnBright: Color(0xFF0F172A),

    // الأربعة دول مش قيم ثابتة: بيتحسبوا من primary/surface/textPrimary
    // في _withTints تحت، عشان يفضلوا صح لو الباليت اتغيّر.
    // طبقة الضغط: أسود ٨٪. كانت شفافة تمامًا، فـPressable ماكانش
    // بيرسم أي رد، والوحيد اللي كان بيبان هو highlight الـMaterial الرمادي.
    pressedOverlay: Color(0x14000000),
    hoverOverlay: Color(0x00000000),
    selectedRowBg: Color(0x00000000),
    unreadHighlightBg: Color(0x00000000),
  );

  static final AppColors oceanLight =
      _withTints(_oceanLightBase, isDark: false);

  static const AppColors _oceanDarkBase = AppColors(
    surface: Color(0xFF0B1220),
    chatCanvas: Color(0xFF0E172A),
    card: Color(0xFF111C30),
    border: Color(0xFF5A6B80),
    textPrimary: Color(0xFFEBF1F8),
    textSecondary: Color(0xFFB3C2D6),
    textDisabled: Color(0xFF8496AE),
    primary: Color(0xFF60A5FA),
    onPrimary: Color(0xFF081B33),
    accentGold: Color(0xFFD4AF37),
    onAccentGold: Color(0xFF0B141A),
    accentGoldBorder: Color(0xFF9E8230),
    accentGoldSubtle: Color(0xFF191810),
    accentGoldOnBubbleOut: Color(0xFFF2D272),
    success: Color(0xFF4ADE80),
    onSuccess: Color(0xFF052E16),
    danger: Color(0xFFF87171),
    onDanger: Color(0xFF2B0808),
    warning: Color(0xFFFBBF24),
    onWarning: Color(0xFF291A02),
    bubbleIncomingBg: Color(0xFF1A2740),
    bubbleIncomingText: Color(0xFFEBF1F8),
    bubbleIncomingMeta: Color(0xFF9FB1CA),
    bubbleIncomingLink: Color(0xFF93C5FD),
    bubbleOutgoingBg: Color(0xFF1E3A5F),
    bubbleOutgoingText: Color(0xFFF0F6FC),
    bubbleOutgoingMeta: Color(0xFFBFD3EC),
    bubbleOutgoingLink: Color(0xFF93C5FD),
    tickSent: Color(0xFFBFD3EC),
    tickDelivered: Color(0xFFBFD3EC),
    tickRead: Color(0xFF7DD3FC),
    storyRingUnseen: Color(0xFF60A5FA),
    storyRingSeen: Color(0xFF5C6F8A),
    storyRingCloseFriends: Color(0xFFC4B5FD),
    storyLiveBadge: Color(0xFFF87171),
    storyLiveText: Color(0xFF2B0808),
    unreadBadgeBg: Color(0xFF60A5FA),
    unreadBadgeText: Color(0xFF081B33),
    unreadBadgeMutedBg: Color(0xFF8496AE),
    unreadBadgeMutedText: Color(0xFF0B1220),
    skeletonBase: Color(0xFF243250),
    skeletonHighlight: Color(0xFF32425F),
    shadowColor: Color(0xFF000000),
    onMedia: Color(0xFFFFFFFF),
    mediaScrim: Color(0x8C000000),
    scrim: Color(0x8C000000),
    mediaScrimSoft: Color(0x33000000),
    mediaScrimStrong: Color(0xB3000000),
    onMediaSoft: Color(0x29FFFFFF),
    onMediaBorder: Color(0x4DFFFFFF),
    onMediaDim: Color(0xB3FFFFFF),
    dangerOnMedia: Color(0xFFFFB3B3),
    mediaCanvas: Color(0xFF111815),
    callCanvas: Color(0xFF0B1220),
    storyTextOnBright: Color(0xFF0F172A),

    // الأربعة دول مش قيم ثابتة: بيتحسبوا من primary/surface/textPrimary
    // في _withTints تحت، عشان يفضلوا صح لو الباليت اتغيّر.
    // طبقة الضغط: أسود ٨٪. كانت شفافة تمامًا، فـPressable ماكانش
    // بيرسم أي رد، والوحيد اللي كان بيبان هو highlight الـMaterial الرمادي.
    pressedOverlay: Color(0x14000000),
    hoverOverlay: Color(0x00000000),
    selectedRowBg: Color(0x00000000),
    unreadHighlightBg: Color(0x00000000),
  );

  static final AppColors oceanDark =
      _withTints(_oceanDarkBase, isDark: true);

  /// الألوان المشتقة: مش قيم hex مكتوبة، لكن نسب شفافية من التوكنز نفسها
  /// (جدول ٤ في المواصفة): selectedRowBg من primary فوق surface، وطبقات
  /// الضغط/التحويم من textPrimary. لو الباليت اتغيّر لونها بيتغيّروا معاها.
  static AppColors _withTints(AppColors base, {required bool isDark}) {
    return base.copyWith(
      // الصف المحدد: 8% فاتح / 14% غامق.
      selectedRowBg: Color.alphaBlend(
        base.primary.withValues(alpha: isDark ? Opacities.a14 : Opacities.a08),
        base.surface,
      ),
      // ومضة غير المقروء: 10% فاتح / 16% غامق (أهدى من المحدد).
      unreadHighlightBg: Color.alphaBlend(
        base.primary.withValues(alpha: isDark ? Opacities.a16 : Opacities.a10),
        base.surface,
      ),
      // طبقة الضغط: 6% فاتح / 10% غامق.
      pressedOverlay: base.textPrimary.withValues(
        alpha: isDark ? Opacities.a10 : Opacities.a06,
      ),
      // طبقة التحويم: 4% فاتح / 6% غامق.
      hoverOverlay: base.textPrimary.withValues(
        alpha: isDark ? Opacities.a06 : Opacities.a04,
      ),
    );
  }

  static AppColors colorsFor({required Brightness brightness}) =>
      brightness == Brightness.dark ? emeraldDark : emeraldLight;

  /// أنسب لون للنص فوق لون معيّن: الأغمق المعطى أو الأبيض، أيهما أعلى تباينًا.
  static Color _onColor(Color background, {required Color dark}) {
    final double withDark = _contrastRatio(dark, background);
    final double withWhite = _contrastRatio(const Color(0xFFFFFFFF), background);
    return withWhite > withDark ? const Color(0xFFFFFFFF) : dark;
  }

  /// نسبة التباين (WCAG) بين لونين.
  static double _contrastRatio(Color a, Color b) {
    final double la = _relativeLuminance(a);
    final double lb = _relativeLuminance(b);
    final double hi = la > lb ? la : lb;
    final double lo = la > lb ? lb : la;
    return (hi + 0.05) / (lo + 0.05);
  }

  static double _relativeLuminance(Color c) {
    double channel(double v) =>
        v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * channel(c.r) +
        0.7152 * channel(c.g) +
        0.0722 * channel(c.b);
  }

  /// ألوان التطبيق الفعلية: أساس التصميم + الأدوار اللي الباليت المختارة
  /// بتعيد تعريفها. دي الحقيقة الواحدة اللي `build()` والشاشات بتقراها.
  ///
  /// `palette` اختياري للاختبارات: تقدر تقيس باليتة معيّنة من غير ما تغيّر
  /// اختيار المستخدم.
  static AppColors colors({
    required Brightness brightness,
    AppDesign? design,
    AppPalette? palette,
  }) {
    // أساس الأدوار الدلالية (نجاح/تحذير/ميديا) اللي الباليتة مش بتعرّفها.
    // ألوان الواجهة كلها بتيجي من الباليتة بعد كده.
    final baseColors = brightness == Brightness.dark ? emeraldDark : emeraldLight;
    final p = palette ?? PaletteStore.current.value;
    return baseColors.copyWith(
      surface: p.surface,
      chatCanvas: p.bg,
      card: p.elevated,
      border: p.divider,
      textPrimary: p.textPrimary,
      textSecondary: p.textSecondary,
      textDisabled: p.textMuted,
      primary: p.accent,
      // النص/الأيقونة فوق اللون الأساسي: بنختار الأغمق اللي يعدّي 4.5:1.
      // الأبيض على #00A884 كان ٣.٠٣:١.
      onPrimary: _onColor(p.accent, dark: p.bg),
      accentGold: p.accent,
      onAccentGold: _onColor(p.accent, dark: p.bg),
      accentGoldBorder: p.divider,
      accentGoldSubtle: p.accentSoft,
      // اللون ده بيتحط فوق الفقاعة الصادرة نفسها، فلازم يقرا عليها.
      accentGoldOnBubbleOut: p.bubbleOutText ?? p.textPrimary,
      danger: p.danger,
      bubbleIncomingBg: p.bubbleIn,
      bubbleIncomingText: p.textPrimary,
      // نفس اختيار الجسر في `AppPalette.toChatColors`: وقت الرسالة على
      // الفقاعة ليه لون مخصّص لو الباليتة محدّداه، وإلا البديل.
      bubbleIncomingMeta: p.metaIn ?? p.textMuted,
      bubbleOutgoingBg: p.bubbleOut,
      // الفقاعة الصادرة ممكن تكون فاتحة (الباليتة الذهبية)، والنص لازم
      // ييجي من الباليتة نفسها مش من نص الواجهة.
      bubbleOutgoingText: p.bubbleOutText ?? p.textPrimary,
      bubbleOutgoingMeta: p.metaOut ?? p.textSecondary,
      // اللينك على الفقاعة الصادرة لازم يقرا عليها (فقاعة الباليتة الذهبية
      // كريمي، واللينك الفاتح كان ١.١٢:١).
      bubbleOutgoingLink: p.bubbleOutText ?? p.textPrimary,
      tickSent: p.tickSent,
      tickDelivered: p.tickSent,
      tickRead: p.tickRead,
      scrim: p.scrim,
      pressedOverlay: p.accentSoft,
      selectedRowBg: p.accentSoft,
    );
  }

  static ThemeData build({
    required Brightness brightness,
    AppDesign? design,
    AppPalette? palette,
  }) {
    final isDark = brightness == Brightness.dark;
    final AppPalette p = palette ?? PaletteStore.current.value;
    final colors =
        AppTheme.colors(brightness: brightness, design: design, palette: p);
    final typography = design?.typography ?? AppTypography.standard();
    final spacing = design?.spacing ?? AppSpacing.base;
    final radii = design?.radii ?? AppRadii.base;
    final shadows =
        design?.shadows ??
            AppShadows.fromColor(
              colors.shadowColor,
              isDark: isDark,
              accentGold: colors.accentGold,
            );
    final sizes = design?.sizes ?? AppSizes.base;
    final motion = design?.effectiveMotion ?? AppMotion.base;

    final colorScheme = _scheme(colors, brightness);

    // خط التطبيق: Cairo المشحون مع البايندل (assets/fonts/cairo). مفيش
    // أي تحميل من النت وقت التشغيل، والخط البديل بيتفعّل بس لو الحرف
    // مش موجود في Cairo (رموز نادرة أو حروف مش عربية ولا لاتينية).
    const appFont = AppFonts.family;
    const fallbackFamilies = AppFonts.fallback;
    final textTheme = TextTheme(
      headlineSmall: typography.displayTitle.copyWith(color: colors.textPrimary),
      titleLarge: typography.pageTitle.copyWith(color: colors.textPrimary),
      titleMedium: typography.chatTitle.copyWith(color: colors.textPrimary),
      titleSmall: typography.sectionHeader.copyWith(color: colors.primary),
      bodyLarge: typography.body.copyWith(color: colors.textPrimary),
      bodyMedium: typography.subtitle.copyWith(color: colors.textSecondary),
      bodySmall: typography.meta.copyWith(color: colors.textSecondary),
      labelLarge: typography.button.copyWith(color: colors.onPrimary),
      labelMedium: typography.caption.copyWith(color: colors.textSecondary),
      labelSmall: typography.badge.copyWith(color: colors.unreadBadgeText),
    ).apply(fontFamily: appFont, fontFamilyFallback: fallbackFamilies);

    // حواف وأزرار وشيتات: نفس الاستدارة ونفس مساحة اللمس في كل الشاشات.
    final buttonStyle = ButtonStyle(
      minimumSize: WidgetStatePropertyAll<Size>(
        Size(0, sizes.touchTargetMin),
      ),
      padding: WidgetStatePropertyAll<EdgeInsetsGeometry>(
        EdgeInsetsDirectional.symmetric(
          horizontal: spacing.lg,
          vertical: spacing.md,
        ),
      ),
      shape: WidgetStatePropertyAll<OutlinedBorder>(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(radii.md)),
      ),
      textStyle: WidgetStatePropertyAll<TextStyle>(
        typography.button.copyWith(fontFamily: appFont),
      ),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: appFont,
      fontFamilyFallback: fallbackFamilies,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: colors.surface,
      textTheme: textTheme,
      primaryTextTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: colors.card,
        foregroundColor: colors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: typography.pageTitle.copyWith(
          color: colors.textPrimary,
          fontFamily: appFont,
        ),
        iconTheme: IconThemeData(color: colors.textPrimary, size: sizes.iconLg),
      ),
      // صفوف القوايم: نفس المسافة والخط واللون في كل الشاشات. الصفوف
      // اللي بتحتاج حاجة تانية (زي صف المحادثة) بتعدّلها بنفسها.
      listTileTheme: ListTileThemeData(
        contentPadding: EdgeInsetsDirectional.symmetric(
          horizontal: spacing.lg,
          vertical: spacing.sm,
        ),
        minVerticalPadding: spacing.sm,
        minLeadingWidth: sizes.iconMd,
        iconColor: colors.textSecondary,
        textColor: colors.textPrimary,
        titleTextStyle: typography.listTitle.copyWith(
          color: colors.textPrimary,
          fontFamily: appFont,
        ),
        subtitleTextStyle: typography.subtitle.copyWith(
          color: colors.textSecondary,
          fontFamily: appFont,
        ),
      ),
      // الشيتات (المرفقات، الملصقات، الحالات): نفس الاستدارة ونفس المقبض
      // في كل مكان بدل ما كل شاشة ترسم شكلها.
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.card,
        modalBackgroundColor: colors.card,
        surfaceTintColor: const Color(0x00000000),
        modalBarrierColor: colors.scrim,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(radii.xl)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.card,
        surfaceTintColor: const Color(0x00000000),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radii.lg),
        ),
        titleTextStyle: typography.dialogTitle.copyWith(
          color: colors.textPrimary,
          fontFamily: appFont,
        ),
        contentTextStyle: typography.body.copyWith(
          color: colors.textSecondary,
          fontFamily: appFont,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(style: buttonStyle),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: buttonStyle.merge(
          OutlinedButton.styleFrom(
            foregroundColor: colors.textPrimary,
            side: BorderSide(color: colors.border, width: sizes.borderWidth),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: buttonStyle.merge(
          TextButton.styleFrom(foregroundColor: colors.primary),
        ),
      ),
      // كل هدف لمس 48 على الأقل: زر الأيقونة بياخد نفس الحجم على كل
      // المنصات (مش 40 على الديسكتوب)، ومهما كان شكل الأيقونة صغير
      // المساحة اللي بتتضغط بتفضل 48.
      materialTapTargetSize: MaterialTapTargetSize.padded,
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          minimumSize: WidgetStatePropertyAll<Size>(
            Size(sizes.touchTargetMin, sizes.touchTargetMin),
          ),
          tapTargetSize: MaterialTapTargetSize.padded,
          visualDensity: VisualDensity.standard,
        ),
      ),
      // شيبس البحث والفلاتر: حد رفيع واستدارة كاملة.
      chipTheme: ChipThemeData(
        backgroundColor: colors.card,
        selectedColor: colors.primary,
        disabledColor: colors.card,
        side: BorderSide(color: colors.border, width: sizes.borderWidth),
        labelStyle: typography.caption.copyWith(
          color: colors.textPrimary,
          fontFamily: appFont,
        ),
        secondaryLabelStyle: typography.caption.copyWith(
          color: colors.onPrimary,
          fontFamily: appFont,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radii.pill),
        ),
        padding: EdgeInsetsDirectional.symmetric(
          horizontal: spacing.sm,
          vertical: spacing.xs,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: colors.card,
        contentTextStyle: typography.body.copyWith(
          color: colors.textPrimary,
          fontFamily: appFont,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radii.md),
        ),
      ),
      cardTheme: CardThemeData(
        color: colors.card,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radii.lg),
          side: BorderSide(color: colors.border, width: sizes.borderWidth),
        ),
      ),
      dividerTheme: DividerThemeData(
        // فاصل أهدى من الحد الكامل: الحد الغامق كان بيقسّم القايمة لصناديق.
        color: colors.border.withValues(alpha: isDark ? 0.45 : 0.40),
        thickness: sizes.dividerThickness,
        space: sizes.dividerThickness,
      ),
      iconTheme: IconThemeData(
        color: colors.textSecondary,
        size: sizes.iconLg,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.bg,
        surfaceTintColor: const Color(0x00000000),
        elevation: 0,
        indicatorColor: p.accent.withValues(alpha: isDark ? 0.20 : 0.14),
        indicatorShape: const StadiumBorder(),
        iconTheme: WidgetStateProperty.resolveWith<IconThemeData>((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? p.accent : colors.textSecondary,
            size: sizes.iconLg,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith<TextStyle>((states) {
          final selected = states.contains(WidgetState.selected);
          return typography.caption.copyWith(
            fontFamily: appFont,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? colors.textPrimary : colors.textSecondary,
          );
        }),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: colors.card,
        surfaceTintColor: const Color(0x00000000),
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radii.lg),
          side: BorderSide(
            color: colors.border.withValues(alpha: isDark ? 0.35 : 0.25),
            width: sizes.borderWidth,
          ),
        ),
        textStyle: typography.body.copyWith(
          color: colors.textPrimary,
          fontFamily: appFont,
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith<Color>((states) {
          return states.contains(WidgetState.selected)
              ? colors.onPrimary
              : colors.textSecondary;
        }),
        trackColor: WidgetStateProperty.resolveWith<Color>((states) {
          return states.contains(WidgetState.selected)
              ? colors.primary
              : colors.card;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith<Color>((states) {
          return states.contains(WidgetState.selected)
              ? colors.primary
              : colors.border.withValues(alpha: 0.6);
        }),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colors.primary,
        linearTrackColor: colors.border.withValues(alpha: 0.25),
      ),
      badgeTheme: BadgeThemeData(
        backgroundColor: colors.unreadBadgeBg,
        textColor: colors.unreadBadgeText,
        textStyle: typography.badge.copyWith(
          fontFamily: appFont,
          fontWeight: FontWeight.w700,
        ),
      ),
      // حقول الكتابة: تسمية عائمة بتقعد فوق الحد وفيها خلفية بتقطع الخط،
      // ومسافات متساوية فوق وتحت عشان التسمية ما تتقصش عند الفوكس.
      inputDecorationTheme: InputDecorationTheme(
        isDense: false,
        // من غير تعبئة: التسمية العائمة بتقعد على الحد نفسه وخلفيتها هي خلفية
        // الصفحة، فالخط بيبان مقطوع ورا التسمية.
        filled: false,
        floatingLabelBehavior: FloatingLabelBehavior.auto,
        contentPadding: EdgeInsets.symmetric(
          horizontal: spacing.md,
          vertical: spacing.md,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radii.md),
          borderSide: BorderSide(color: colors.border, width: sizes.borderWidth),
          gapPadding: spacing.xs,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radii.md),
          borderSide: BorderSide(color: colors.border, width: sizes.borderWidth),
          gapPadding: spacing.xs,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radii.md),
          borderSide: BorderSide(color: colors.primary, width: sizes.borderWidth * 2),
          gapPadding: spacing.xs,
        ),
        labelStyle: typography.subtitle.copyWith(color: colors.textSecondary),
        floatingLabelStyle: typography.caption.copyWith(
          color: colors.primary,
          backgroundColor: colors.surface,
        ),
        // الكلمة الإرشادية جوه الحقل نص بيقرأه المستخدم (اسم مستخدم أو
        // قاعدة كلمة السر)، مش عنصر معطّل: بتاخد textSecondary. textDisabled
        // بقى للعناصر اللي مش قابلة للضغط وبس (كان ٣.٠٧:١ على الكارت قبل كده).
        hintStyle: typography.subtitle.copyWith(color: colors.textSecondary),
      ),
      extensions: <ThemeExtension<dynamic>>[
        // ألوان الشات بتيجي من الباليت المختارة، والباقي من AppColors.
        // الجسر في AppPalette.toChatColors هو المكان الوحيد اللي بيعمل
        // التحويل، فأي شاشة بتقرا AppChatColors بتتغير مع الباليت.
        p.toChatColors(),
        StatusTokens.from(colors, brightness: brightness),
        colors,
        typography,
        spacing,
        radii,
        shadows,
        sizes,
        motion,
        p,
      ],
    );
  }

  // ================= توافق مؤقت مع الشاشات القديمة =================

  static const Color seed = Color(0xFF0F7A52);

  static ColorScheme schemeFor({required Brightness brightness}) =>
      _scheme(colorsFor(brightness: brightness), brightness);

  static ColorScheme _scheme(AppColors c, Brightness brightness) {
    return ColorScheme(
      brightness: brightness,
      primary: c.primary,
      onPrimary: c.onPrimary,
      secondary: c.primary,
      onSecondary: c.onPrimary,
      error: c.danger,
      onError: c.onDanger,
      surface: c.surface,
      onSurface: c.textPrimary,
      onSurfaceVariant: c.textSecondary,
      outline: c.border,
      surfaceContainerHighest: c.card,
    );
  }

  static ColorScheme get lightColorScheme =>
      schemeFor(brightness: Brightness.light);
  static ColorScheme get darkColorScheme =>
      schemeFor(brightness: Brightness.dark);

  static ThemeData light() => build(
        brightness: Brightness.light,
        design: activeDesign.value,
      );
  static ThemeData dark() => build(
        brightness: Brightness.dark,
        design: activeDesign.value,
      );
}


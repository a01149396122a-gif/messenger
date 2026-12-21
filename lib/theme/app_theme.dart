import 'package:flutter/material.dart';

import 'design_tokens.dart';
import '../design/app_design.dart';
import 'status_tokens.dart';
import 'chat_colors.dart';

export 'design_tokens.dart';

/// السمة النشطة للتطبيق كله — التبديل من هنا بس.
final ValueNotifier<ThemePreset> activePreset =
    ValueNotifier<ThemePreset>(ThemePreset.emerald);

/// Switch the whole app appearance by adding/selecting a preset here.
enum ThemePreset {
  emerald,
  ocean,
}

/// ثيم شاشة المحادثة: نفس الثيم بس بخط Noto Naskh للعربي.
///
/// عيلة الخط بتتحدد في طبقة الثيم بس (قاعدة `no_custom_fonts_test`)،
/// فالشاشة بتنادي الدالة دي بدل ما تكتب `fontFamily` بنفسها.
ThemeData chatTheme(BuildContext context) {
  final base = Theme.of(context);
  return base.copyWith(
    textTheme: base.textTheme.apply(fontFamily: AppFonts.chatNaskh),
  );
}

class AppTheme {
  const AppTheme._();

  static const AppColors emeraldLight = AppColors(
    surface: Color(0xFFF5F7F6),
    chatCanvas: Color(0xFFEFEAE2),
    card: Color(0xFFFFFFFF),
    border: Color(0xFF849089),
    textPrimary: Color(0xFF111B21),
    textSecondary: Color(0xFF37444C),
    textDisabled: Color(0xFF57636B),
    primary: Color(0xFF007F5F),
    onPrimary: Color(0xFFFFFFFF),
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
    // تلات حالات بتتفرّق باللون مش بالشكل بس: رمادي فاتح = اتبعتت،
    // رمادي غامق = وصلت، أزرق = اتقرت (نفس منطق واتساب).
    tickSent: Color(0xFF5F6F68),
    tickDelivered: Color(0xFF3C5348),
    // تيك القراءة من فرع الدمج (عدّلوا تباينه)، وحلقة الحالة على الأكسنت.
    tickRead: Color(0xFF0169A6),
    storyRingUnseen: Color(0xFF007F5F),
    storyRingSeen: Color(0xFF6E7B82),
    storyRingCloseFriends: Color(0xFF6D28D9),
    storyLiveBadge: Color(0xFFB42318),
    storyLiveText: Color(0xFFFFFFFF),
    unreadBadgeBg: Color(0xFF007F5F),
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
    selectedRowBg: Color(0xFFD8E6E3),
    unreadHighlightBg: Color(0xFFE1ECE9),

  );

  static const AppColors emeraldDark = AppColors(
    surface: Color(0xFF111B21),
    chatCanvas: Color(0xFF0B141A),
    card: Color(0xFF202C33),
    border: Color(0xFF5F6B72),
    textPrimary: Color(0xFFE9EDEF),
    textSecondary: Color(0xFF8696A0),
    textDisabled: Color(0xFF667781),
    primary: Color(0xFF00A884),
    onPrimary: Color(0xFF0B141A),
    success: Color(0xFF4ADE80),
    onSuccess: Color(0xFF052E16),
    danger: Color(0xFFF87171),
    onDanger: Color(0xFF2B0808),
    warning: Color(0xFFFBBF24),
    onWarning: Color(0xFF291A02),
    bubbleIncomingBg: Color(0xFF202C33),
    bubbleIncomingText: Color(0xFFE9EDEF),
    bubbleIncomingMeta: Color(0xFF8696A0),
    bubbleIncomingLink: Color(0xFF00A884),
    bubbleOutgoingBg: Color(0xFF005C4B),
    // نفس حبر الوارد: الفقاعتين بيتقروا بنفس الدرجة.
    bubbleOutgoingText: Color(0xFFE9EDEF),
    bubbleOutgoingMeta: Color(0xFFB3D1C9),
    bubbleOutgoingLink: Color(0xFF99F6E4),
    tickSent: Color(0xFF9FD3C4),
    tickDelivered: Color(0xFFE6FBF3),
    tickRead: Color(0xFF7FD8FF),
    storyRingUnseen: Color(0xFF00A884),
    storyRingSeen: Color(0xFF5C6C75),
    storyRingCloseFriends: Color(0xFFC4B5FD),
    storyLiveBadge: Color(0xFFF87171),
    storyLiveText: Color(0xFF2B0808),
    unreadBadgeBg: Color(0xFF00A884),
    unreadBadgeText: Color(0xFF0B141A),
    unreadBadgeMutedBg: Color(0xFF667781),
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
    selectedRowBg: Color(0xFF0E2B2C),
    unreadHighlightBg: Color(0xFF0D2326),

  );

  static const AppColors oceanLight = AppColors(
    surface: Color(0xFFF4F7FB),
    chatCanvas: Color(0xFFE6EDF5),
    card: Color(0xFFFFFFFF),
    border: Color(0xFF7F8C9D),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF334155),
    textDisabled: Color(0xFF556270),
    primary: Color(0xFF1D4ED8),
    onPrimary: Color(0xFFFFFFFF),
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
    selectedRowBg: Color(0xFFDAE3F7),
    unreadHighlightBg: Color(0xFFE3E9F8),
  );

  static const AppColors oceanDark = AppColors(
    surface: Color(0xFF0B1220),
    chatCanvas: Color(0xFF0E172A),
    card: Color(0xFF111C30),
    border: Color(0xFF5A6B80),
    textPrimary: Color(0xFFEBF1F8),
    textSecondary: Color(0xFFB3C2D6),
    textDisabled: Color(0xFF8496AE),
    primary: Color(0xFF60A5FA),
    onPrimary: Color(0xFF081B33),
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
    selectedRowBg: Color(0xFF15243A),
    unreadHighlightBg: Color(0xFF121E31),
  );

  static AppColors colorsFor({
    required ThemePreset preset,
    required Brightness brightness,
  }) {
    final isDark = brightness == Brightness.dark;
    return switch (preset) {
      ThemePreset.emerald => isDark ? emeraldDark : emeraldLight,
      ThemePreset.ocean => isDark ? oceanDark : oceanLight,
    };
  }

  static ThemeData build({
    required ThemePreset preset,
    required Brightness brightness,
    AppDesign? design,
  }) {
    final isDark = brightness == Brightness.dark;
    final colors =
        design?.colorsFor(brightness) ?? colorsFor(preset: preset, brightness: brightness);
    final typography = design?.typography ?? AppTypography.standard();
    final spacing = design?.spacing ?? AppSpacing.base;
    final radii = design?.radii ?? AppRadii.base;
    final shadows =
        design?.shadows ?? AppShadows.fromColor(colors.shadowColor, isDark: isDark);
    final sizes = design?.sizes ?? AppSizes.base;
    final motion = design?.effectiveMotion ?? AppMotion.base;

    final colorScheme = _scheme(colors, brightness);

    // الأكسنت بيمشي مع البريست: نفس الأربع خانات، درجة لون مختلفة.
    final accents = switch (preset) {
      ThemePreset.emerald => AppAccents.forBrightness(brightness),
      ThemePreset.ocean => isDark ? AppAccents.oceanDark : AppAccents.oceanLight,
    };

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
        side: BorderSide(color: accents.divider, width: sizes.borderWidth),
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
          side: BorderSide(color: accents.divider, width: sizes.borderWidth),
        ),
      ),
      dividerTheme: DividerThemeData(
        // الفاصل الشعري الوحيد: لون واحد من التوكنز، مش حد مخفّف بالشفافية.
        color: accents.divider,
        thickness: sizes.dividerThickness,
        space: sizes.dividerThickness,
      ),
      iconTheme: IconThemeData(
        color: colors.textSecondary,
        size: sizes.iconLg,
      ),
      // الزر العائم: أكسنت صلب، ومن غير أي ظل غامق. الظل الغامق كان بيرسم
      // حلقة سودا حواليه (الشاشة كلها مفيهاش أسود تاني). الفاتح: خط شعري
      // واحد. الغامق: مفيش ظل خالص.
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: accents.accentSolid,
        foregroundColor: accents.onAccentSolid,
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radii.lg),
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
        hintStyle: typography.subtitle.copyWith(color: colors.textDisabled),
      ),
      extensions: <ThemeExtension<dynamic>>[
        accents,
        AppChatColors.from(colors, brightness: brightness, accents: accents),
        StatusTokens.from(colors, brightness: brightness),
        colors,
        typography,
        spacing,
        radii,
        shadows,
        sizes,
        motion,
      ],
    );
  }

  // ================= توافق مؤقت مع الشاشات القديمة =================

  static const Color seed = Color(0xFF0F7A52);

  static ColorScheme schemeFor({
    required ThemePreset preset,
    required Brightness brightness,
  }) =>
      _scheme(colorsFor(preset: preset, brightness: brightness), brightness);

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
      schemeFor(preset: activePreset.value, brightness: Brightness.light);
  static ColorScheme get darkColorScheme =>
      schemeFor(preset: activePreset.value, brightness: Brightness.dark);

  static ThemeData light() => build(
        preset: activePreset.value,
        brightness: Brightness.light,
        design: activeDesign.value,
      );
  static ThemeData dark() => build(
        preset: activePreset.value,
        brightness: Brightness.dark,
        design: activeDesign.value,
      );
}


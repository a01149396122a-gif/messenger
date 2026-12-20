import 'package:flutter/material.dart';

import 'design_tokens.dart';

/// بناء ثيم التطبيق من القيم الموجودة في design_tokens.dart.
///
/// القاعدة: مفيش لون أو مقاس مكتوب هنا برضه — كله جاي من [Tokens].
/// عشان تغيّر شكل التطبيق، عدّل design_tokens.dart بس.
class AppTheme {
  AppTheme._();

  // ===== أسماء قديمة لسه الشاشات بتستخدمها =====
  // القيم كلها من Tokens، فالتغيير بيحصل في مكان واحد.

  static const Color seed = Tokens.accentCyan;
  static const Color canvas = Tokens.canvas;
  static const Color bubbleMine = Tokens.accentCyanSurface;
  static const Color bubbleOther = Tokens.surface2;
  static const Color textMain = Tokens.textPrimary;
  static const Color textMuted = Tokens.textSecondary;
  static const Color crimson = Tokens.accentCrimson;
  static const double radius = Tokens.rBubble;

  /// الوضع الغامق — هو الافتراضي.
  static ThemeData dark() => _build(brightness: Brightness.dark);

  /// الوضع الفاتح — بديل بسيط ومقروء.
  static ThemeData light() => _build(brightness: Brightness.light);

  static ThemeData _build({required Brightness brightness}) {
    final dark = brightness == Brightness.dark;

    final bg = dark ? Tokens.canvas : Tokens.lightCanvas;
    final surface = dark ? Tokens.surface2 : Tokens.lightSurface;
    final border = dark ? Tokens.borderSubtle : Tokens.lightBorder;
    final onSurface = dark ? Tokens.textPrimary : Tokens.lightText;
    final onSurfaceMuted = dark ? Tokens.textSecondary : Tokens.lightTextMuted;
    final accent = dark ? Tokens.accentCyan : Tokens.coreTeal;
    final onAccent = dark ? Tokens.canvas : Colors.white;

    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: Tokens.fontFamily,
      scaffoldBackgroundColor: bg,
      colorScheme: ColorScheme.fromSeed(
        seedColor: accent,
        brightness: brightness,
      ).copyWith(
        surface: surface,
        onSurface: onSurface,
        primary: accent,
        onPrimary: onAccent,
        error: Tokens.accentCrimson,
      ),
    );

    final text = base.textTheme.apply(
      fontFamily: Tokens.fontFamily,
      bodyColor: onSurface,
      displayColor: onSurface,
    );

    return base.copyWith(
      textTheme: text,
      dividerColor: border,
      appBarTheme: AppBarTheme(
        backgroundColor: dark ? Tokens.surface1 : accent,
        foregroundColor: dark ? Tokens.textPrimary : Colors.white,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: Tokens.screenTitle.copyWith(
          color: dark ? Tokens.textPrimary : Colors.white,
        ),
      ),
      listTileTheme: ListTileThemeData(
        titleTextStyle: Tokens.bodyStrong.copyWith(color: onSurface),
        subtitleTextStyle: Tokens.label.copyWith(color: onSurfaceMuted),
        iconColor: onSurfaceMuted,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: dark ? Tokens.surface2 : Tokens.lightSurface,
        hintStyle: Tokens.body.copyWith(color: onSurfaceMuted),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: Tokens.s16,
          vertical: Tokens.s12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Tokens.rField),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Tokens.rField),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Tokens.rField),
          borderSide: BorderSide(color: accent, width: 1.4),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: onAccent,
          minimumSize: const Size.fromHeight(50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Tokens.rField),
          ),
          textStyle: Tokens.onAccent.copyWith(color: onAccent),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: accent),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: dark ? Tokens.surface3 : Tokens.lightText,
        contentTextStyle: Tokens.body.copyWith(
          color: dark ? Tokens.textPrimary : Colors.white,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: dark ? Tokens.surface1 : Tokens.lightSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Tokens.rDialog),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: dark ? Tokens.surface1 : Tokens.lightSurface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(Tokens.rSheet),
          ),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: accent),
    );
  }
}

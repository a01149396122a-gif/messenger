import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// كل شكل التطبيق من هنا: الألوان، الخط العربي، الحواف.
/// عايز تغيّر شكل التطبيق؟ عدّل الملف ده بس.
class AppTheme {
  // أخضر هادي مستوحى من تطبيقات الشات، مش نسخة من حد
  static const Color seed = Color(0xFF128C7E);
  static const Color canvas = Color(0xFFF1F3F5);
  static const Color bubbleMine = Color(0xFFD9FDD3);
  static const Color bubbleOther = Color(0xFFFFFFFF);
  static const Color textMain = Color(0xFF111B21);
  static const Color textMuted = Color(0xFF667781);

  static const double radius = 16;

  static ThemeData light() {
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: seed),
      scaffoldBackgroundColor: canvas,
    );

    // خط عربي نظيف. أول مرة يحتاج نت عشان ينزّل الخط، وبعدها يتكاش.
    // (cairoTextTheme مابقتش تنفع: بترجّع TextTheme من material_ui
    // و ThemeData هنا عايز واحد من flutter/material)
    final family = GoogleFonts.cairo().fontFamily;
    final text = base.textTheme.apply(fontFamily: family);

    return base.copyWith(
      textTheme: text,
      appBarTheme: AppBarTheme(
        backgroundColor: seed,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge?.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w600,
          fontSize: 18,
        ),
      ),
      listTileTheme: ListTileThemeData(
        titleTextStyle: text.bodyLarge?.copyWith(
          fontWeight: FontWeight.w600,
          color: textMain,
        ),
        subtitleTextStyle: text.bodyMedium?.copyWith(color: textMuted),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: seed, width: 1.5),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: seed,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(50),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        contentTextStyle: text.bodyMedium?.copyWith(color: Colors.white),
      ),
    );
  }
}
